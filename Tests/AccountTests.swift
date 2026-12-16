import XCTest
@testable import Aurora

/// Аккаунт общий с Aurora для Windows: ключи и шифр должны совпадать байт в байт.
final class AccountTests: XCTestCase {
    // Значения посчитаны тем же алгоритмом, что у компьютера: PBKDF2-SHA256, 600 000 повторов, HMAC.
    private let signIn = "84933c3c13ee9b296dc236b1e7c5e30d08ce6d0cbf1b9005fbd2200f3c3cb865"
    private let vaultHex = "8ab2228a4cee0e7f8ea1038da51d94643381254a02c5eb897639f7acb27b4b12"
    /// Снимок, зашифрованный и сжатый zlib так же, как это делает компьютер.
    private let fromComputer = "v1.AAECAwQFBgcICQoLDTO+Bx8SJRia1vYcisxBVjdTskGBu2ubWl+dVKTxy5Zqs4nX/hhJYDC/Bw2O1UFLt0iQAktVW1p9ls8YJhfw+R8bgJ47ZoNVE5Hdo9YztlNcJiuPLVrRMdvzWv/GsxKU0pI6UJOOmOjnFH3z3ZNyuRRmH5cxCpyjeGMqE12Aly64tjzvjIqPMU3e7yoyFAW2t26YgCgvqgZM"

    private var vaultKey: Data {
        Data(stride(from: 0, to: vaultHex.count, by: 2).map { offset -> UInt8 in
            let start = vaultHex.index(vaultHex.startIndex, offsetBy: offset)
            return UInt8(vaultHex[start..<vaultHex.index(start, offsetBy: 2)], radix: 16)!
        })
    }

    func testKeysMatchTheComputer() {
        let keys = Vault.derive(email: " Me@Example.com ", password: "пароль-123")
        XCTAssertEqual(keys.signIn, signIn)
        XCTAssertEqual(keys.vault, vaultKey)
        XCTAssertNotEqual(Vault.derive(email: "other@example.com", password: "пароль-123").vault, keys.vault)
    }

    func testReadsDataSealedOnTheComputer() throws {
        let snapshot = try Snapshot.unseal(vaultKey, fromComputer)
        XCTAssertEqual(snapshot.bookmarks, [CloudBookmark(url: "https://a.ru/", title: "A")])
        XCTAssertEqual(snapshot.history, [CloudVisit(url: "https://b.ru/", title: "B", visits: 3, last_visit: 1_700_000_000)])
        XCTAssertEqual(snapshot.settings["theme"] as? String, "dark")
    }

    func testSealedDataOpensOnlyWithItsKey() throws {
        let key = Data(repeating: 7, count: 32)
        let snapshot = Snapshot(settings: ["a": 1], bookmarks: [CloudBookmark(url: "https://x.ru/", title: "закладки")], history: [])
        let sealed = try Vault.seal(key, try snapshot.pack())
        XCTAssertTrue(sealed.hasPrefix("v1."))
        XCTAssertFalse(sealed.contains("закладки"))
        XCTAssertEqual(try Snapshot.unseal(key, sealed), snapshot)
        XCTAssertThrowsError(try Snapshot.unseal(Data(repeating: 8, count: 32), sealed))
        XCTAssertNotEqual(try Vault.seal(key, Data("x".utf8)), try Vault.seal(key, Data("x".utf8)))
        for bad in ["", "v1.", "v1.AAAA", "data"] { XCTAssertNil(Vault.open(key, bad), bad) }
    }

    func testPackedDataIsZlibLikeTheComputer() throws {
        let packed = try Snapshot(bookmarks: [CloudBookmark(url: "https://x.ru/", title: "X")]).pack()
        XCTAssertEqual(Array(packed.prefix(2)), [0x78, 0x9C])
        XCTAssertEqual(try Snapshot.parse(packed).bookmarks.first?.url, "https://x.ru/")
    }

    // MARK: Слияние

    private func mark(_ url: String, _ title: String = "") -> CloudBookmark { CloudBookmark(url: url, title: title) }
    private func page(_ url: String, _ at: Int) -> CloudVisit { CloudVisit(url: url, title: url, visits: 1, last_visit: at) }

    func testMergeKeepsAdditionsFromBothSidesAndDropsDeletions() {
        let base = Snapshot(bookmarks: [mark("a"), mark("b")])
        let local = Snapshot(bookmarks: [mark("a"), mark("c")])
        let remote = Snapshot(bookmarks: [mark("a"), mark("b"), mark("d")])
        let merged = Merge.merge(local, remote, base: base).snapshot.bookmarks.map(\.url)
        XCTAssertEqual(Set(merged), ["a", "c", "d"])
    }

    func testHistoryDeletedHereIsDroppedEverywhere() {
        let base = Snapshot(history: [page("a", 1), page("b", 2)])
        let local = Snapshot(history: [page("a", 5)])
        let remote = Snapshot(history: [page("a", 1), page("b", 2), page("c", 3)])
        let result = Merge.merge(local, remote, base: base)
        XCTAssertEqual(result.snapshot.history.map(\.url), ["a", "c"])
        XCTAssertEqual(result.snapshot.history.first?.last_visit, 5)
    }

    func testAdoptTakesTheCloudAsIs() {
        let local = Snapshot(bookmarks: [mark("mine")], history: [page("old", 1)])
        let remote = Snapshot(settings: ["theme": "light"], bookmarks: [mark("cloud")], history: [page("c", 2)])
        let result = Merge.adopt(local, remote)
        XCTAssertEqual(result.snapshot.bookmarks.map(\.url), ["cloud"])
        XCTAssertEqual(result.dropHistory, ["old"])
    }

    func testComputerSettingsPassThroughUntouched() {
        let remote: [String: Any] = ["theme": "dark", "tiles": [["title": "A", "url": "https://a.ru"]]]
        let merged = Merge.mergeSettings(remote, remote, remote)
        XCTAssertTrue(NSDictionary(dictionary: merged).isEqual(to: remote))
    }

    // MARK: Ввод и профиль

    @MainActor
    func testChecksEmailAndPasswordBeforeAnyRequest() {
        XCTAssertEqual(Account.check("нет-почты", "12345678", create: false), "Проверьте адрес почты")
        XCTAssertEqual(Account.check("a@b.ru", "", create: false), "Введите пароль")
        XCTAssertEqual(Account.check("a@b.ru", "short", create: true), "Пароль должен быть не короче 8 символов")
        XCTAssertNil(Account.check("a@b.ru", "short", create: false))
    }

    func testProfilePhotoMustBeSmallInlineImage() {
        XCTAssertTrue(LocalProfile.validPhoto(""))
        XCTAssertTrue(LocalProfile.validPhoto("data:image/jpeg;base64,AAAA"))
        XCTAssertFalse(LocalProfile.validPhoto("https://evil.example/a.png"))
        XCTAssertFalse(LocalProfile.validPhoto("data:image/jpeg;base64,!!!"))
        XCTAssertFalse(LocalProfile.validPhoto("data:image/jpeg;base64," + String(repeating: "A", count: LocalProfile.maxPhoto)))
    }

    func testPostgresTimeIsRead() {
        XCTAssertEqual(Cloud.time("2023-11-14T22:13:20.123456+00:00"), 1_700_000_000)
        XCTAssertEqual(Cloud.time("2023-11-14T22:13:20+00:00"), 1_700_000_000)
    }

    // MARK: Перевод и нейронка

    @MainActor
    func testReadsBothTranslatorReplyShapes() {
        XCTAssertEqual(Translator.parse(Data(#"[["привет","en"],["мир","en"]]"#.utf8)), ["привет", "мир"])
        XCTAssertEqual(Translator.parse(Data(#"["привет"]"#.utf8)), ["привет"])
        XCTAssertNil(Translator.parse(Data("{}".utf8)))
    }

    func testAiAnswerLinksSourcesAndKeepsMarkupSafe() throws {
        let item = SearchItem(title: "Ракета", url: try XCTUnwrap(URL(string: "https://a.ru/")))
        let html = AiAnswer.html("**Да** <b>x</b> [1] [9]\n- пункт", [item])
        XCTAssertTrue(html.contains("<b>Да</b>"))
        XCTAssertTrue(html.contains("&lt;b&gt;x&lt;/b&gt;"))
        XCTAssertTrue(html.contains("<sup><a href=\"https://a.ru/\">1</a></sup>"))
        XCTAssertFalse(html.contains(">9<"))
        XCTAssertTrue(html.contains("<ul><li>пункт</li></ul>"))
    }
}
