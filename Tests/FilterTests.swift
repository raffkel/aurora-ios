import WebKit
import XCTest
@testable import Aurora

final class FilterTests: XCTestCase {
    private func rules(_ text: String) -> [FilterConverter.Rule] {
        var converter = FilterConverter()
        converter.add(text)
        return converter.rules()
    }

    func testBlocksDomainAndSubdomains() throws {
        let rule = try XCTUnwrap(rules("||ads.example.com^$third-party").first)
        XCTAssertEqual(rule.action.type, "block")
        XCTAssertEqual(rule.trigger.loadType, ["third-party"])
        XCTAssertEqual(rule.trigger.urlFilter, "^https?://([^/:]+\\.)?ads\\.example\\.com[/:?&=]")
        // Страницы в список не входят: набранный адрес откроется всегда.
        XCTAssertFalse(try XCTUnwrap(rule.trigger.resourceType).contains("document"))
    }

    func testSkipsWhatSafariCannotExpress() {
        for line in ["! note", "[Adblock Plus 2.0]", "/ad[0-9]+/", "||a.com^$popup", "||a.com^$redirect=x", "a.com#?#div:has(b)", "##div", "##.a:has(b)", "a.com#%#//scriptlet(\"x\")", "a.com#$#.x { color: red }", "##div[style=\"a\"] .\"x", "ad"] {
            XCTAssertTrue(rules(line).isEmpty, line)
        }
    }

    func testRicherSelectorsAndOptions() throws {
        let hidden = rules("##.ad\n##div.promo > .x\n##a[href*=\"ads.example\"]\n##[data-ad]").map(\.action.selector)
        XCTAssertEqual(hidden, [#".ad, div.promo > .x, a[href*="ads.example"], [data-ad]"#])
        let frame = try XCTUnwrap(rules("||ads.example.com^$subdocument,3p").first)
        XCTAssertEqual(frame.trigger.resourceType, ["document"])
        XCTAssertEqual(frame.trigger.loadContext, ["child-frame"])
        XCTAssertEqual(frame.trigger.loadType, ["third-party"])
        XCTAssertEqual(rules("||ads.example.com^$important,script").first?.trigger.resourceType, ["script"])
        XCTAssertTrue(rules("||ads.example.com^$subdocument,image").isEmpty)
    }

    func testExceptionsComeLast() {
        let found = rules("@@||good.com/ads.js\n||bad.com^\n##.banner")
        XCTAssertEqual(found.map(\.action.type), ["css-display-none", "block", "ignore-previous-rules"])
    }

    func testDomainConditions() throws {
        XCTAssertEqual(rules("/banner.js$domain=a.com|b.com").first?.trigger.ifDomain, ["*a.com", "*b.com"])
        XCTAssertEqual(rules("/banner.js$domain=~a.com").first?.trigger.unlessDomain, ["*a.com"])
        XCTAssertTrue(rules("/banner.js$domain=a.com|~b.a.com").isEmpty)
    }

    func testHidingIsGroupedAndSpared() {
        XCTAssertEqual(rules("##.ad\n###box\n##.fine\nsite.com#@#.fine").map(\.action.selector), [".ad, #box"])
        XCTAssertEqual(rules("site.com##.promo").first?.trigger.ifDomain, ["*site.com"])
    }

    /// Настоящая проверка: правила принимает сам WebKit.
    @MainActor
    func testWebKitCompilesRules() async throws {
        var converter = FilterConverter()
        converter.add("||ads.com^$third-party,script\n/ban*ner.$image,domain=a.com\n@@||ok.com^$domain=~b.com\n##.ad\n##a[href*=\"ad.\"] > div.x\na.com##.x\n|https://t.co/px|\n&ad_box=\n||frames.com^$subdocument")
        XCTAssertEqual(converter.rules().count, 8)
        let list = try await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "test", encodedContentRuleList: try converter.json())
        XCTAssertNotNil(list)
    }

    /// Полные списки из сети: именно на них компиляция могла бы сорваться. Нужна сеть, поэтому только по просьбе.
    @MainActor
    func testWebKitCompilesRealLists() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["REAL_LISTS"] == "1")
        for list in Blocker.lists {
            let data = try await download(try XCTUnwrap(URL(string: list.url)))
            var converter = FilterConverter()
            converter.add(String(decoding: data, as: UTF8.self))
            let rules = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "real-" + list.name, encodedContentRuleList: try converter.json())
            XCTAssertNotNil(rules)
            print("\(list.name): \(converter.rules().count)")
        }
    }

    /// Обрыв связи на сервере сборки — не ошибка программы: три попытки, потом тест пропускается.
    private func download(_ url: URL) async throws -> Data {
        for _ in 0..<3 {
            do {
                return try await URLSession.shared.data(from: url).0
            } catch let error as URLError {
                print("Список не скачался: \(error.code.rawValue)")
                try await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
        throw XCTSkip("Нет связи с \(url.host ?? "сервером")")
    }
}
