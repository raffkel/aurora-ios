import Combine
import Foundation
import os
import WebKit

/// Скачивает списки рекламы и компилирует их в правила WebKit. Готовые правила хранит сама система.
@MainActor
final class Blocker: ObservableObject {
    enum State: Equatable { case loading, ready, failed }

    static let lists: [(name: String, url: String)] = [
        ("easylist", "https://easylist.to/easylist/easylist.txt"),
        ("easyprivacy", "https://easylist.to/easylist/easyprivacy.txt"),
        ("ruadlist", "https://easylist-downloads.adblockplus.org/advblock.txt"),
        // AdGuard: русские сайты и реклама, которую показывают только телефонам.
        ("adguard-russian", "https://filters.adtidy.org/extension/safari/filters/1.txt"),
        ("adguard-mobile", "https://filters.adtidy.org/extension/safari/filters/11.txt"),
    ]
    private static let maxAge: TimeInterval = 4 * 24 * 3600
    private static let updatedKey = "filtersUpdated"
    /// Меняется вместе с правилами перевода: старые скомпилированные списки тогда не годятся.
    private static let version = 2

    @Published private(set) var state: State = .loading
    private(set) var rules: [WKContentRuleList] = []
    var onReady: (() -> Void)?

    func start() async {
        rules = await stored()
        if !rules.isEmpty {
            state = .ready
            onReady?()
        }
        let updated = UserDefaults.standard.object(forKey: Self.updatedKey) as? Date ?? .distantPast
        guard rules.count < Self.lists.count || Date().timeIntervalSince(updated) > Self.maxAge else { return }
        await update()
    }

    private static func identifier(_ name: String) -> String { "\(name)-v\(version)" }

    private func stored() async -> [WKContentRuleList] {
        var found: [WKContentRuleList] = []
        for list in Self.lists {
            // Ошибка означает лишь, что этот список ещё не компилировали.
            if let rules = try? await WKContentRuleListStore.default().contentRuleList(forIdentifier: Self.identifier(list.name)) {
                found.append(rules)
            }
        }
        return found
    }

    private func update() async {
        var complete = true
        for list in Self.lists {
            do {
                let json = try await Self.download(list.url)
                _ = try await WKContentRuleListStore.default().compileContentRuleList(
                    forIdentifier: Self.identifier(list.name), encodedContentRuleList: json)
            } catch {
                complete = false
                log.error("список \(list.name, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        rules = await stored()
        state = rules.isEmpty ? .failed : .ready
        if complete { UserDefaults.standard.set(Date(), forKey: Self.updatedKey) }
        onReady?()
    }

    /// Списки по несколько мегабайт: разбор идёт не в главном потоке.
    nonisolated private static func download(_ address: String) async throws -> String {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let text = String(decoding: data, as: UTF8.self)
        guard text.hasPrefix("[") || text.hasPrefix("!") else { throw URLError(.cannotParseResponse) }
        var converter = FilterConverter()
        converter.add(text)
        return try converter.json()
    }
}
