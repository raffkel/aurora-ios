import Combine
import os
import SwiftUI
import WebKit

struct Toast: Equatable, Identifiable {
    let id = UUID()
    var text: String
    var undo: (() -> Void)?

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

/// Состояние браузера: вкладки, закладки, история, настройки.
@MainActor
final class Browser: NSObject, ObservableObject {
    static let privateData = WKWebsiteDataStore.nonPersistent()
    private static let closedLimit = 20
    private static let toastTime: UInt64 = 4_000_000_000

    @Published private(set) var tabs: [Tab] = []
    @Published private(set) var activeID = UUID()
    @Published private(set) var bookmarks: [Bookmark]
    @Published private(set) var history: History
    @Published private(set) var closed: [SavedTab] = []
    @Published private(set) var toast: Toast?
    @Published var settings: Settings { didSet { settingsChanged(from: oldValue) } }

    let blocker = Blocker()
    let side = SideSearch()
    /// Страница поиска просит открыть адресную строку.
    let editRequests = PassthroughSubject<Void, Never>()
    private let storage: Storage
    private var downloads: [ObjectIdentifier: URL] = [:]
    private var historySave: Task<Void, Never>?

    init(storage: Storage = .standard) {
        self.storage = storage
        settings = storage.load("settings", default: Settings())
        bookmarks = storage.load("bookmarks", default: [])
        history = storage.load("history", default: History())
        super.init()
        side.browser = self
        restore()
        blocker.onReady = { [weak self] in self?.refreshRules() }
        Task { await blocker.start() }
    }

    var active: Tab? { tabs.first { $0.id == activeID } }

    // MARK: Вкладки

    @discardableResult
    func newTab(_ url: URL? = nil, isPrivate: Bool = false, after opener: Tab? = nil) -> Tab {
        let tab = Tab(url: url, isPrivate: isPrivate)
        tab.browser = self
        let index = opener.flatMap { opener in tabs.firstIndex { $0.id == opener.id } }.map { $0 + 1 } ?? tabs.count
        tabs.insert(tab, at: index)
        select(tab)
        return tab
    }

    func select(_ tab: Tab) {
        if active?.id != tab.id { active?.takeSnapshot() }
        activeID = tab.id
        tab.wake()
        saveSession()
    }

    func close(_ tab: Tab) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        if let url = tab.url, !tab.isPrivate {
            closed.append(SavedTab(url: url, title: tab.title))
            if closed.count > Self.closedLimit { closed.removeFirst() }
        }
        tab.close()
        tabs.remove(at: index)
        if tabs.isEmpty {
            newTab()
        } else if activeID == tab.id {
            select(tabs[min(index, tabs.count - 1)])
        }
        if tab.isPrivate, !tabs.contains(where: \.isPrivate) { forgetPrivateData() }
        saveSession()
    }

    func closeAll() {
        let old = tabs
        tabs = []
        for tab in old {
            if let url = tab.url, !tab.isPrivate { closed.append(SavedTab(url: url, title: tab.title)) }
            tab.close()
        }
        closed = Array(closed.suffix(Self.closedLimit))
        if old.contains(where: \.isPrivate) { forgetPrivateData() }
        newTab()
    }

    func reopenClosed() {
        guard let saved = closed.popLast() else { return }
        newTab(saved.url).title = saved.title
    }

    /// Соседняя вкладка: жест по адресной строке.
    func step(_ offset: Int) {
        if let tab = neighbour(offset) { select(tab) }
    }

    func neighbour(_ offset: Int) -> Tab? {
        guard let index = tabs.firstIndex(where: { $0.id == activeID }), tabs.indices.contains(index + offset) else { return nil }
        return tabs[index + offset]
    }

    func openPopup(from opener: Tab, configuration: WKWebViewConfiguration, url: URL?) -> WKWebView? {
        let tab = Tab(isPrivate: opener.isPrivate)
        tab.browser = self
        let index = tabs.firstIndex { $0.id == opener.id }.map { $0 + 1 } ?? tabs.count
        tab.url = url?.absoluteString.isEmpty == false ? url : URL(string: "about:blank")
        let view = tab.adopt(configuration)
        tabs.insert(tab, at: index)
        select(tab)
        return view
    }

    func navigate(_ input: String) {
        guard let url = Address.resolve(input, engine: settings.engine) else { return }
        (active ?? newTab()).open(url)
    }

    func open(_ url: URL) { (active ?? newTab()).open(url) }

    /// Страница из другой программы: занимает пустую вкладку или открывается в новой, но никогда в приватной.
    func openIncoming(_ url: URL) {
        if let active, active.url == nil, !active.isPrivate { active.open(url) } else { newTab(url) }
    }

    /// Системе не хватает памяти: оставляем только открытую страницу.
    func freeMemory() {
        for tab in tabs where tab.id != activeID { tab.unload() }
    }

    private func forgetPrivateData() {
        Self.privateData.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
    }

    // MARK: Сессия

    private func restore() {
        let session: Session = settings.restoreTabs ? storage.load("session", default: Session()) : Session()
        tabs = session.tabs.map { saved in
            let tab = Tab(url: saved.url, title: saved.title)
            tab.browser = self
            return tab
        }
        if tabs.indices.contains(session.active) {
            select(tabs[session.active])
        } else {
            newTab()
        }
    }

    func saveSession() {
        let kept = tabs.filter { !$0.isPrivate && $0.url != nil }
        let saved = kept.compactMap { tab in tab.url.map { SavedTab(url: $0, title: tab.title) } }
        // Если открыта новая или приватная вкладка, в следующий раз начинаем с чистой.
        let index = kept.firstIndex { $0.id == activeID } ?? saved.count
        storage.save("session", Session(tabs: saved, active: index))
    }

    /// Программу свернули: больше такой возможности может не быть.
    func saveAll() {
        historySave?.cancel()
        storage.save("history", history)
        saveSession()
    }

    // MARK: История и закладки

    func visited(_ tab: Tab) {
        guard !tab.isPrivate, tab.problem == nil, let url = tab.url, url.scheme?.hasPrefix("http") == true else { return }
        history.record(url, title: tab.displayTitle)
        saveHistorySoon()
        saveSession()
    }

    func titleChanged(_ tab: Tab) {
        guard !tab.isPrivate, let url = tab.url else { return }
        history.rename(url, title: tab.title)
    }

    func removeVisit(_ visit: Visit) {
        history.remove(visit.url)
        saveHistorySoon()
    }

    private func saveHistorySoon() {
        historySave?.cancel()
        historySave = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.storage.save("history", self.history)
        }
    }

    func isBookmarked(_ url: URL?) -> Bool { bookmarks.contains { $0.url == url } }

    func toggleBookmark(_ tab: Tab) {
        guard let url = tab.url else { return }
        if let known = bookmarks.first(where: { $0.url == url }) {
            removeBookmark(known)
        } else {
            bookmarks.insert(Bookmark(url: url, title: tab.displayTitle), at: 0)
            storage.save("bookmarks", bookmarks)
            show("Добавлено в закладки")
        }
    }

    func removeBookmark(_ bookmark: Bookmark) {
        guard let index = bookmarks.firstIndex(of: bookmark) else { return }
        bookmarks.remove(at: index)
        storage.save("bookmarks", bookmarks)
        show("Закладка удалена") { [weak self] in
            guard let self else { return }
            self.bookmarks.insert(bookmark, at: min(index, self.bookmarks.count))
            self.storage.save("bookmarks", self.bookmarks)
        }
    }

    func clearData() {
        history.clear()
        closed = []
        storage.save("history", history)
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { [weak self] in
            Task { @MainActor in self?.show("Данные просмотра удалены") }
        }
    }

    // MARK: Настройки и блокировка

    private func settingsChanged(from old: Settings) {
        guard settings != old else { return }
        storage.save("settings", settings)
        if settings.adblock != old.adblock || settings.allowedHosts != old.allowedHosts { refreshRules() }
    }

    func isGuarded(_ url: URL?) -> Bool {
        SearchQuery(url) == nil && settings.adblock && !settings.allowedHosts.contains(Address.host(url))
    }

    func toggleGuard(_ tab: Tab) {
        let host = Address.host(tab.url)
        guard !host.isEmpty else { return }
        if let index = settings.allowedHosts.firstIndex(of: host) {
            settings.allowedHosts.remove(at: index)
        } else {
            settings.allowedHosts.append(host)
        }
        tab.reload()
    }

    private func refreshRules() {
        for tab in tabs { tab.applyRules(for: tab.url) }
    }

    // MARK: Уведомления

    func show(_ text: String, undo: (() -> Void)? = nil) {
        let next = Toast(text: text, undo: undo)
        toast = next
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.toastTime)
            if self?.toast == next { self?.toast = nil }
        }
    }

    func hideToast() { toast = nil }
}

// MARK: - Загрузки

extension Browser: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let name = safeFileName(suggestedFilename)
        // Движок пишет во временную папку: в «Загрузки» на Mac пускают только саму программу, да и недокачанное там ни к чему.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            downloadFailed(error)
            return nil
        }
        let target = folder.appendingPathComponent(name)
        downloads[ObjectIdentifier(download)] = target
        show("Загружается «\(name)»")
        return target
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let file = downloads.removeValue(forKey: ObjectIdentifier(download)) else { return }
        do {
            let place = try Self.keep(file, in: FileManager.default.urls(for: Self.downloadsPlace, in: .userDomainMask)[0])
            show("«\(place.lastPathComponent)» — \(Self.downloadsName)")
        } catch {
            downloadFailed(error)
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        if let file = downloads.removeValue(forKey: ObjectIdentifier(download)) {
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
        downloadFailed(error)
    }

    private func downloadFailed(_ error: Error) {
        show("Файл не загрузился")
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
    private static let downloadsName = "в папке «Загрузки»"
    #else
    private static let downloadsPlace = FileManager.SearchPathDirectory.documentDirectory
    private static let downloadsName = "в программе «Файлы», папка Aurora"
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
