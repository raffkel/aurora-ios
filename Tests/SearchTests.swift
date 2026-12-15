import XCTest
@testable import Aurora

final class SearchTests: XCTestCase {
    func testQueryRoundTrip() throws {
        for query in [SearchQuery(text: "c++ & c#"), SearchQuery(text: "космос", scope: .news), SearchQuery(text: "100% «да»", scope: .videos, isPanel: true)] {
            XCTAssertEqual(SearchQuery(try XCTUnwrap(query.url)), query)
        }
        for text in ["https://search?q=a", "aurora://open?q=a", "aurora://search", "aurora://search?q=%20"] { XCTAssertNil(SearchQuery(URL(string: text)), text) }
        XCTAssertEqual(SearchQuery(URL(string: "aurora://search?q=a&t=other"))?.scope, .web)
    }

    func testOwnEngineOpensSearchPageAndAddressesStillWork() {
        XCTAssertEqual(Address.resolve("погода", engine: .aurora).flatMap { SearchQuery($0) }, SearchQuery(text: "погода"))
        XCTAssertEqual(Address.resolve("habr.com", engine: .aurora)?.absoluteString, "https://habr.com")
    }

    func testWebResultsKeepTheirOwnSnippets() {
        let html = """
        <a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fa.com%2F%3Fq%3D1&amp;rut=1">Первый &amp; <b>главный</b></a>
        <a rel="nofollow" class="result__a" href="https://b.com/">Второй</a><a class="result__snippet" href="x">Про <b>второй</b>&#x27;</a>
        <a rel="nofollow" class="result__a" href="javascript:alert(1)">Чужой</a>
        """
        XCTAssertEqual(SearchParser.web(html), [
            SearchItem(title: "Первый & главный", url: URL(string: "https://a.com/?q=1")!),
            SearchItem(title: "Второй", url: URL(string: "https://b.com/")!, snippet: "Про второй'"),
        ])
        XCTAssertEqual(SearchParser.web("<html></html>"), [])
    }

    func testNewsAndFeed() {
        let news = """
        <item><title>Запуск &amp; полёт</title><link>http://www.bing.com/news/apiclick.aspx?aid=&amp;url=https%3a%2f%2fa.com%2fn&amp;c=1</link>
        <pubDate>Sat, 03 Dec 2026 10:00:00 GMT</pubDate><News:Source>Хабр</News:Source><News:Image>http://www.bing.com/th?id=1&amp;pid=News</News:Image></item>
        """
        XCTAssertEqual(SearchParser.news(news), [
            SearchItem(title: "Запуск & полёт", url: URL(string: "https://a.com/n")!, note: "Хабр · 3 дек", image: URL(string: "https://www.bing.com/th?id=1&pid=News")),
        ])
        let feed = "<title>Bing</title><item><title>А</title><link>https://a.com/</link><description>Текст</description></item>"
        XCTAssertEqual(SearchParser.feed(feed), [SearchItem(title: "А", url: URL(string: "https://a.com/")!, snippet: "Текст")])
    }

    func testImagesKeepSourceOrder() {
        let json = #"{"query":{"pages":{"1":{"title":"File:Second_one.jpg","index":2,"imageinfo":[{"thumburl":"https://t/2","descriptionurl":"https://c/2"}]},"2":{"title":"File:First.png","index":1,"imageinfo":[{"thumburl":"https://t/1","descriptionurl":"https://c/1"}]}}}}"#
        XCTAssertEqual(SearchParser.commons(Data(json.utf8)).map(\.title), ["First", "Second one"])
        XCTAssertEqual(SearchParser.commons(Data("{}".utf8)), [])
    }

    func testBingImagesKeepPageOriginalAndSite() {
        let body = #"<a class="iusc" m="{&quot;purl&quot;:&quot;https://www.a.ru/cats?x=1&amp;y=2&quot;,&quot;murl&quot;:&quot;http://a.ru/cat.jpg&quot;,&quot;turl&quot;:&quot;http://ts3.mm.bing.net/th?id=1&quot;,&quot;t&quot;:&quot;Рыжий &amp;lt;b&amp;gt;кот&quot;}"></a><a class="iusc" m="{&quot;purl&quot;:&quot;javascript:alert(1)&quot;,&quot;turl&quot;:&quot;https://t/2&quot;}"></a><a class="iusc" m="{сломано"></a>"#
        let images = SearchParser.bingImages(body)
        XCTAssertEqual(images.count, 1)
        XCTAssertEqual(images[0].url.absoluteString, "https://www.a.ru/cats?x=1&y=2")
        XCTAssertEqual(images[0].full?.absoluteString, "https://a.ru/cat.jpg")
        XCTAssertEqual(images[0].image?.absoluteString, "https://ts3.mm.bing.net/th?id=1")
        XCTAssertEqual(images[0].note, "a.ru")
        XCTAssertEqual(SearchParser.bingImages("<html>"), [])
    }

    func testAnswerSubjectAndTitleMatch() {
        XCTAssertEqual(Answers.subject("Что такое магнитный поток?"), "магнитный поток")
        XCTAssertEqual(Answers.subject("космос википедия"), "космос")
        XCTAssertTrue(Answers.isAbout("Магнитный поток", "магнитного потока"))
        XCTAssertTrue(Answers.isAbout("Rust (язык программирования)", "rust"))
        XCTAssertFalse(Answers.isAbout("История магнитных исследований в России", "магнитный"))
        XCTAssertEqual(Answers.subtitle("программа UNIX. Название унаследовано"), "Программа UNIX")
    }

    func testAnswerSkipsListsOfMeaningsAndShortensText() {
        let long = String(repeating: "Слово слово слово слово. ", count: 30)
        let json = #"{"query":{"pages":[{"ns":0,"title":"Лук","fullurl":"https://ru.wikipedia.org/wiki/1","extract":"Лук — это растение семейства луковых, известное с древности.","pageprops":{"disambiguation":""}},{"ns":0,"index":1,"title":"Космос","fullurl":"https://ru.wikipedia.org/wiki/2","extract":"\#(long)","thumbnail":{"source":"https://t/1.png"}}]}}"#
        let answers = Answers.pages(Data(json.utf8)).compactMap(Answers.answer)
        XCTAssertEqual(answers.map(\.title), ["Космос"])
        XCTAssertLessThanOrEqual(answers[0].text.count, 421)
        XCTAssertTrue(answers[0].text.hasSuffix("."))
        XCTAssertEqual(answers[0].image?.absoluteString, "https://t/1.png")
        let accented = #"{"query":{"pages":[{"ns":0,"title":"Космос","fullurl":"https://ru.wikipedia.org/wiki/3","extract":"Ко\u0301смос — всё пространство за пределами атмосферы Земли."}]}}"#
        XCTAssertEqual(Answers.pages(Data(accented.utf8)).compactMap(Answers.answer).first?.text, "Космос — всё пространство за пределами атмосферы Земли.")
    }

    func testAnswerCardIsEscapedAndLinksRelatedSearches() {
        let answer = SearchAnswer(title: "<b>Кот</b>", text: "Кот — животное.", url: URL(string: "https://ru.wikipedia.org/wiki/Кот")!, related: ["Кошка"])
        let page = SearchPage.results(SearchQuery(text: "кот"), [SearchItem(title: "A", url: URL(string: "https://a.com/")!)], answer: answer)
        XCTAssertTrue(page.contains("&lt;b&gt;Кот&lt;/b&gt;"))
        XCTAssertTrue(page.contains("Подробнее в Википедии"))
        XCTAssertTrue(page.contains("aurora://search?q="))
    }

    func testImagesOpenViewerInsteadOfSite() {
        let query = SearchQuery(text: "кот", scope: .images)
        let item = SearchItem(title: "Кот", url: URL(string: "https://commons.wikimedia.org/wiki/File:Cat.jpg")!)
        let page = SearchPage.results(query, [item, item])
        XCTAssertTrue(page.contains("href=\"aurora://image?i=1\""))
        XCTAssertFalse(page.contains("href=\"https://commons"))
        XCTAssertEqual(SearchPage.imageIndex(URL(string: "aurora://image?i=7")), 7)
        XCTAssertNil(SearchPage.imageIndex(URL(string: "aurora://image?i=-1")))
        XCTAssertNil(SearchPage.imageIndex(URL(string: "aurora://edit")))
    }

    func testVideos() throws {
        let json = #"{"results":[{"content":"https://www.youtube.com/watch?v=1","title":"Т","duration":"1:02","uploader":"К","images":{"medium":"https://t/1"}},{"title":"без ссылки"}]}"#
        let items = try SearchParser.videos(Data(json.utf8))
        XCTAssertEqual(items.map(\.note), ["К · youtube.com"])
        XCTAssertThrowsError(try SearchParser.videos(Data("<html>".utf8)))
        XCTAssertEqual(SearchParser.videoToken(#"x vqd="4-1234567890" y"#), "4-1234567890")
        XCTAssertNil(SearchParser.videoToken(#"vqd="1&evil=2""#))
    }

    func testPageNeverTrustsForeignText() {
        let query = SearchQuery(text: "<script>alert(1)</script>")
        let item = SearchItem(title: "<img onerror=1>", url: URL(string: "https://a.com/?a=1&b=2")!, snippet: "a <script> b")
        let page = SearchPage.head(query) + SearchPage.results(query, [item]) + SearchPage.failure(query, .offline) + SearchPage.results(query, [])
        XCTAssertFalse(page.contains("<script"))
        XCTAssertFalse(page.contains("<img onerror"))
        XCTAssertTrue(page.contains("https://a.com/?a=1&amp;b=2"))
    }

    func testMarksWholeWordsFromTheirStart() {
        XCTAssertEqual(SearchPage.marked("Rust language & trust", "rust lang"), "<mark>Rust</mark> <mark>language</mark> &amp; trust")
        XCTAssertEqual(SearchPage.marked("a < b", "b"), "a &lt; b")
    }

    func testPlurals() {
        XCTAssertEqual([1, 2, 5, 11, 21].map { SearchScope.news.count($0) }, ["1 новость", "2 новости", "5 новостей", "11 новостей", "21 новость"])
    }

    /// Живые источники: ломаются без предупреждения, поэтому только сообщаем.
    func testRealSources() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["REAL_LISTS"] == "1")
        for scope in SearchScope.allCases {
            do {
                let items = try await Search.find(SearchQuery(text: "космос", scope: scope))
                print("поиск \(scope.rawValue): \(items.count)")
            } catch { print("поиск \(scope.rawValue): ошибка \(error)") }
        }
    }
}
