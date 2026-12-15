import Foundation
import os
import UIKit
import WebKit

/// Что показывает карточка загрузки.
struct DownloadCard: Equatable, Identifiable {
    enum State: Equatable { case active, done, failed }

    let id = UUID()
    var name: String
    var fraction = 0.0
    var state = State.active
    /// Где файл лежит после скачивания.
    var file: URL?

    /// Строка под именем файла.
    var status: String {
        switch state {
        case .active: return fraction > 0 ? "\(Int((fraction * 100).rounded())) %" : "Начинаю загрузку"
        case .done: return "Скачано"
        case .failed: return "Не загрузилось"
        }
    }
}

/// Файл для просмотра: `sheet` открывается по такому значению.
struct PreviewFile: Identifiable, Equatable {
    let url: URL
    var id: URL { url }
}

/// Загрузка, которая ещё идёт.
struct PendingDownload {
    let target: URL
    let card: UUID
    let download: WKDownload
    let watch: NSKeyValueObservation
}

extension Browser {
    /// Карточка не прыгает на каждом пакете: обновляется шагами по проценту.
    static let progressStep = 0.01
    /// Галочку успевают заметить до того, как откроется просмотр.
    static let openDelay: UInt64 = 700_000_000
    /// Готовая карточка уходит сама, если её не тронули.
    static let cardTime: UInt64 = 6_000_000_000

    func cancelDownload() {
        guard let card = download else { return }
        pending.values.first { $0.card == card.id }?.download.cancel { _ in }
    }

    func openDownload() {
        guard let file = download?.file else { return }
        preview = PreviewFile(url: file)
    }

    func hideDownload() { download = nil }

    fileprivate func update(_ id: UUID, _ change: (inout DownloadCard) -> Void) {
        guard var card = download, card.id == id else { return }
        change(&card)
        if card != download { download = card }
    }

    fileprivate func finish(_ id: UUID, file: URL?) {
        update(id) { card in
            card.state = file == nil ? .failed : .done
            if file != nil { card.fraction = 1 }
            card.file = file
        }
        Task { [weak self] in
            if file != nil, self?.settings.openDownloads == true {
                try? await Task.sleep(nanoseconds: Self.openDelay)
                if self?.download?.id == id { self?.openDownload() }
            }
            try? await Task.sleep(nanoseconds: Self.cardTime)
            if self?.download?.id == id { self?.download = nil }
        }
    }

    fileprivate func watch(_ download: WKDownload, card: UUID) -> NSKeyValueObservation {
        download.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            let fraction = progress.fractionCompleted
            Task { @MainActor in
                self?.update(card) { item in
                    if fraction - item.fraction >= Self.progressStep { item.fraction = fraction }
                }
            }
        }
    }
}

// MARK: - Делегат загрузок

extension Browser: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let name = safeFileName(suggestedFilename)
        // Движок пишет во временную папку: в «Загрузки» на Mac пускают только саму программу, да и недокачанное там ни к чему.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            downloadFailed(error, card: nil)
            return nil
        }
        let target = folder.appendingPathComponent(name)
        let card = DownloadCard(name: name)
        self.download = card
        pending[ObjectIdentifier(download)] = PendingDownload(
            target: target, card: card.id, download: download, watch: watch(download, card: card.id))
        UIAccessibility.post(notification: .announcement, argument: "Загружается «\(name)»")
        return target
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let item = pending.removeValue(forKey: ObjectIdentifier(download)) else { return }
        do {
            let place = try Self.keep(item.target, in: FileManager.default.urls(for: Self.downloadsPlace, in: .userDomainMask)[0])
            finish(item.card, file: place)
            UIAccessibility.post(notification: .announcement, argument: "«\(place.lastPathComponent)» скачан \(Self.downloadsName)")
        } catch {
            downloadFailed(error, card: item.card)
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let item = pending.removeValue(forKey: ObjectIdentifier(download))
        if let item { try? FileManager.default.removeItem(at: item.target.deletingLastPathComponent()) }
        downloadFailed(error, card: item?.card)
    }

    private func downloadFailed(_ error: Error, card: UUID?) {
        if let card { finish(card, file: nil) } else { show("Файл не загрузился") }
        log.error("загрузка: \(error.localizedDescription, privacy: .public)")
    }

    /// Переносит скачанное в папку человека и убирает за собой временную.
    static func keep(_ file: URL, in folder: URL) throws -> URL {
        let place = freePath(in: folder, name: file.lastPathComponent)
        try FileManager.default.moveItem(at: file, to: place)
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        return place
    }

    #if targetEnvironment(macCatalyst)
    private static let downloadsPlace = FileManager.SearchPathDirectory.downloadsDirectory
    static let downloadsName = "в папку «Загрузки»"
    #else
    private static let downloadsPlace = FileManager.SearchPathDirectory.documentDirectory
    static let downloadsName = "в «Файлы», папка Aurora"
    #endif

    /// WebKit откажется писать поверх существующего файла.
    static func freePath(in folder: URL, name: String) -> URL {
        let base = (name as NSString).deletingPathExtension
        let type = (name as NSString).pathExtension
        var candidate = folder.appendingPathComponent(name)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base) \(number)" + (type.isEmpty ? "" : "." + type))
            number += 1
        }
        return candidate
    }
}
