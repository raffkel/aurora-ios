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
    /// Аккаунт: закладки и история синхронизируются с компьютером и плеером Lyra.
    let account = Account()
    let side = SideSearch()
    /// Страница поиска просит открыть адресную строку.
    let editRequests = PassthroughSubject<Void, Never>()
    private let storage: Storage
    /// Идущие загрузки: куда пишет движок и какая карточка за ними следит.
    var pending: [ObjectIdentifier: PendingDownload] = [:]
    /// Карточка последней загрузки над нижней панелью.
    @Published var download: DownloadCard?
    /// Файл, открытый в просмотре после скачивания.
    @Published var preview: PreviewFile?
    /// Картинки из выдачи, открытые в просмотре.
    @Published var gallery: Gallery?
    private var historySave: Task<Void, Never>?

    init(storage: Storage = .standard) {
        self.storage = storage
        settings = storage.load("settings", default: Settings())
        bookmarks = storage.load("bookmarks", default: [])
        history = storage.load("history", default: History())
        super.init()
        side.browser = self
        account.browser = self
        SearchHandler.shared.aiEnabled = settings.aiAnswers
        restore()
        blocker.onReady = { [weak self] in self?.refreshRules() }
        account.start()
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
        account.changed()
        storage.save("history", history)
        saveSession()
    }

    // MARK: История и закладки

    func visited(_ tab: Tab) {
        guard !tab.isPrivate, tab.problem == nil, let url = tab.url, url.scheme?.hasPrefix("http") == true else { return }
        history.record(url, title: tab.displayTitle)
        saveHistorySoon()
        account.changed()
        saveSession()
    }

    func titleChanged(_ tab: Tab) {
        guard !tab.isPrivate, let url = tab.url else { return }
        history.rename(url, title: tab.title)
    }

    func removeVisit(_ visit: Visit) {
        history.remove(visit.url)
        saveHistorySoon()
        account.changed()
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
            account.changed()
            show("Добавлено в закладки")
        }
    }

    func removeBookmark(_ bookmark: Bookmark) {
        guard let index = bookmarks.firstIndex(of: bookmark) else { return }
        bookmarks.remove(at: index)
        storage.save("bookmarks", bookmarks)
        account.changed()
        show("Закладка удалена") { [weak self] in
            guard let self else { return }
            self.bookmarks.insert(bookmark, at: min(index, self.bookmarks.count))
            self.storage.save("bookmarks", self.bookmarks)
            self.account.changed()
        }
    }

    // MARK: Аккаунт

    /// Свои закладки и история в облачном формате. Число посещений телефон не считает: берём известное.
    func accountSnapshot(remote: Snapshot, base: Snapshot?) -> Snapshot {
        var counts: [String: Int] = [:]
        for visit in (base?.history ?? []) + remote.history { counts[visit.url] = max(counts[visit.url] ?? 0, visit.visits) }
        let marks = bookmarks.map { CloudBookmark(url: $0.url.absoluteString, title: $0.title) }
        let visits = history.visits.map { visit in
            CloudVisit(url: visit.url.absoluteString, title: visit.title, visits: max(counts[visit.url.absoluteString] ?? 1, 1),
                       last_visit: Int(visit.date.timeIntervalSince1970))
        }
        // Настройки компьютера телефон не трогает: передаёт их как есть.
        let settings = remote.settings.isEmpty ? (base?.settings ?? [:]) : remote.settings
        return Snapshot(settings: settings, bookmarks: marks, history: visits)
    }

    func applyAccount(_ merged: Merge.Result, from local: Snapshot) {
        let target = merged.snapshot
        if target.bookmarks != local.bookmarks {
            bookmarks = target.bookmarks.compactMap { mark in URL(string: mark.url).map { Bookmark(url: $0, title: mark.title) } }
            storage.save("bookmarks", bookmarks)
        }
        if target.history != local.history || !merged.dropHistory.isEmpty {
            history.replace(target.history.compactMap { visit in
                URL(string: visit.url).map { Visit(url: $0, title: visit.title, date: Date(timeIntervalSince1970: TimeInterval(visit.last_visit))) }
            })
            storage.save("history", history)
        }
    }

    /// Выход из аккаунта: на устройстве не остаётся ни закладок, ни истории, ни входов на сайтах.
    func wipeAccountData() {
        historySave?.cancel()
        bookmarks = []
        history.clear()
        closed = []
        storage.save("bookmarks", bookmarks)
        storage.save("history", history)
        let old = tabs
        tabs = []
        old.forEach { $0.close() }
        newTab()
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
        forgetPrivateData()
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
        SearchHandler.shared.aiEnabled = settings.aiAnswers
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
