import XCTest
@testable import Aurora

final class AddressTests: XCTestCase {
    private func open(_ text: String) -> String? { Address.resolve(text, engine: .google)?.absoluteString }

    func testOpensSitesTypedWithoutScheme() {
        XCTAssertEqual(open("habr.com"), "https://habr.com")
        XCTAssertEqual(open("  ru.wikipedia.org/wiki/Swift "), "https://ru.wikipedia.org/wiki/Swift")
        XCTAssertEqual(open("example.com:8443/a?b=1"), "https://example.com:8443/a?b=1")
    }

    func testLocalAddressesUseHttp() {
        XCTAssertEqual(open("localhost:3000"), "http://localhost:3000")
        XCTAssertEqual(open("192.168.1.1"), "http://192.168.1.1")
    }

    func testEverythingElseIsSearched() {
        for text in ["погода", "swift 5.9", "3.14", "a@b.com", "javascript:alert(1)", "tel:123", "file:///etc/passwd", "что-то. ещё"] {
            XCTAssertTrue(open(text)?.hasPrefix("https://www.google.com/search?q=") == true, text)
        }
        XCTAssertNil(open("   "))
    }

    func testSearchKeepsSpecialCharacters() {
        XCTAssertEqual(open("c++ & c#"), "https://www.google.com/search?q=c%2B%2B%20%26%20c%23")
        XCTAssertEqual(SearchEngine.yandex.searchURL("кот")?.absoluteString, "https://yandex.ru/search/?text=%D0%BA%D0%BE%D1%82")
    }

    func testHostAndPrettyAddress() throws {
        let url = try XCTUnwrap(URL(string: "https://www.Example.com/a/"))
        XCTAssertEqual(Address.host(url), "example.com")
        XCTAssertEqual(Address.host(nil), "")
        XCTAssertEqual(Address.pretty(try XCTUnwrap(URL(string: "https://www.example.com/a/"))), "example.com/a")
    }

    func testIncomingLinksOpenOnlyPages() throws {
        func incoming(_ text: String) throws -> String? { Address.incoming(try XCTUnwrap(URL(string: text)))?.absoluteString }
        XCTAssertEqual(try incoming("aurora://open?url=https%3A%2F%2Fa.com%2F%3Fq%3D1%262%23top"), "https://a.com/?q=1&2#top")
        XCTAssertEqual(try incoming("aurora://open?url=https%3A%2F%2Fa.com%2F%3Fq%3D%25D0%25BA%252B"), "https://a.com/?q=%D0%BA%2B")
        for text in ["aurora://open?url=javascript%3Aalert(1)", "aurora://open?url=file%3A%2F%2F%2Fetc", "aurora://open", "aurora://other?url=https%3A%2F%2Fa.com", "https://a.com"] {
            XCTAssertNil(try incoming(text), text)
        }
    }

    func testSuggestionsIgnoreBrokenReplies() {
        XCTAssertEqual(Address.parseSuggestions(Data(#"["ко",["кот","кофе"],[],{}]"#.utf8)), ["кот", "кофе"])
        XCTAssertEqual(Address.parseSuggestions(Data("<html>".utf8)), [])
        XCTAssertEqual(Address.parseSuggestions(Data("[]".utf8)), [])
    }

    func testFileNamesCannotLeaveFolder() {
        XCTAssertEqual(safeFileName("../../a.pdf"), "_.._a.pdf")
        XCTAssertEqual(safeFileName(".."), "файл")
        XCTAssertEqual(safeFileName("отчёт.pdf"), "отчёт.pdf")
    }

    func testExternalLinks() {
        let page = URL(string: "https://example.com/a?b=1")!
        XCTAssertEqual(Address.external(page), page)
        XCTAssertEqual(Address.external(URL(string: "aurora://open?url=https%3A%2F%2Fexample.com%2F")!)?.host, "example.com")
        XCTAssertEqual(Address.external(URL(fileURLWithPath: "/tmp/a.html"))?.isFileURL, true)
        XCTAssertNil(Address.external(URL(string: "aurora://open?url=file%3A%2F%2F%2Fetc%2Fpasswd")!))
        XCTAssertNil(Address.external(URL(string: "javascript:alert(1)")!))
    }
}
