import XCTest
@testable import Aurora

final class StateTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func url(_ text: String) -> URL { URL(string: text)! }

    func testHistoryKeepsOneEntryPerAddress() {
        var history = History()
        history.record(url("https://a.com"), title: "A")
        history.record(url("https://b.com"), title: "B")
        history.record(url("https://a.com"), title: "Снова A")
        XCTAssertEqual(history.visits.map(\.title), ["Снова A", "B"])
        XCTAssertEqual(history.search("снова").count, 1)
        XCTAssertEqual(history.search("B.COM").count, 1)
    }

    func testHistoryIsLimited() {
        var history = History()
        for index in 0..<(History.limit + 5) { history.record(url("https://a.com/\(index)"), title: "") }
        XCTAssertEqual(history.visits.count, History.limit)
    }

    func testOldSettingsOpenDownloadsByDefault() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"theme":"light","adblock":false}"#.utf8))
        XCTAssertTrue(old.openDownloads)
        XCTAssertFalse(old.adblock)
    }

    func testDownloadCardStatusFollowsProgress() {
        var card = DownloadCard(name: "a.zip")
        XCTAssertEqual(card.status, "Начинаю загрузку")
        card.fraction = 0.426
        XCTAssertEqual(card.status, "43 %")
        card.state = .done
        XCTAssertEqual(card.status, "Скачано")
        card.state = .failed
        XCTAssertEqual(card.status, "Не загрузилось")
    }

    func testStorageRoundTripAndBrokenFile() throws {
        let storage = Storage(folder: folder)
        XCTAssertEqual(storage.load("settings", default: Settings()), Settings())
        var settings = Settings()
        settings.engine = .yandex
        storage.save("settings", settings)
        XCTAssertEqual(storage.load("settings", default: Settings()), settings)
        try Data("{".utf8).write(to: storage.path("settings"))
        XCTAssertEqual(storage.load("settings", default: Settings()), Settings())
    }

    func testOldSettingsFileKeepsItsValues() throws {
        let settings = try JSONDecoder().decode(Settings.self, from: Data(#"{"engine":"bing"}"#.utf8))
        XCTAssertEqual(settings.engine, .bing)
        XCTAssertTrue(settings.adblock)
    }

    func testOldDefaultEngineMovesToOwnSearch() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"engine":"google"}"#.utf8))
        XCTAssertEqual(old.engine, .aurora)
        var chosen = Settings()
        chosen.engine = .google
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(chosen)).engine, .google)
    }

    @MainActor
    func testClosingTabsAlwaysLeavesOne() {
        let browser = Browser(storage: Storage(folder: folder))
        XCTAssertEqual(browser.tabs.count, 1)
        let second = browser.newTab()
        XCTAssertEqual(browser.activeID, second.id)
        browser.close(second)
        browser.close(browser.tabs[0])
        XCTAssertEqual(browser.tabs.count, 1)
        XCTAssertNotNil(browser.active)
    }

    @MainActor
    func testPrivateTabsLeaveNoTrace() {
        let storage = Storage(folder: folder)
        let browser = Browser(storage: storage)
        let tab = browser.newTab(url("https://secret.example"), isPrivate: true)
        browser.visited(tab)
        browser.saveAll()
        XCTAssertTrue(browser.history.visits.isEmpty)
        XCTAssertTrue(storage.load("session", default: Session()).tabs.isEmpty)
        browser.close(tab)
        XCTAssertTrue(browser.closed.isEmpty)
    }

    @MainActor
    func testIncomingPagesAvoidPrivateTabs() {
        let browser = Browser(storage: Storage(folder: folder))
        browser.openIncoming(url("https://a.com"))
        XCTAssertEqual(browser.tabs.count, 1)
        browser.newTab(isPrivate: true)
        browser.openIncoming(url("https://b.com"))
        XCTAssertEqual(browser.tabs.count, 3)
        XCTAssertEqual(browser.active?.isPrivate, false)
    }

    @MainActor
    func testBookmarkCanBeRestored() {
        let browser = Browser(storage: Storage(folder: folder))
        let tab = browser.newTab(url("https://a.com"))
        browser.toggleBookmark(tab)
        XCTAssertTrue(browser.isBookmarked(tab.url))
        browser.toggleBookmark(tab)
        XCTAssertFalse(browser.isBookmarked(tab.url))
        browser.toast?.undo?()
        XCTAssertTrue(browser.isBookmarked(tab.url))
    }

    func testProblemsIgnoreCancelledLoads() {
        XCTAssertNil(PageProblem(URLError(.cancelled)))
        XCTAssertEqual(PageProblem(URLError(.notConnectedToInternet)), .offline)
        XCTAssertEqual(PageProblem(URLError(.cannotFindHost)), .notFound)
    }

    func testDownloadsDoNotOverwriteFiles() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("a.pdf"))
        let path = await Browser.freePath(in: folder, name: "a.pdf")
        XCTAssertEqual(path.lastPathComponent, "a 2.pdf")
    }

    @MainActor
    func testKeepsDownloadUnderFreeName() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = root.appendingPathComponent("Загрузки", isDirectory: true)
        let temporary = root.appendingPathComponent("временная", isDirectory: true)
        defer { try? files.removeItem(at: root) }
        for place in [folder, temporary] { try files.createDirectory(at: place, withIntermediateDirectories: true) }
        try Data("старый".utf8).write(to: folder.appendingPathComponent("отчёт.pdf"))
        let file = temporary.appendingPathComponent("отчёт.pdf")
        try Data("новый".utf8).write(to: file)

        let kept = try Browser.keep(file, in: folder)

        XCTAssertEqual(kept.lastPathComponent, "отчёт 2.pdf")
        XCTAssertEqual(try Data(contentsOf: kept), Data("новый".utf8))
        XCTAssertFalse(files.fileExists(atPath: temporary.path))
    }
}
