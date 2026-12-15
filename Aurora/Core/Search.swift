import Foundation

enum SearchScope: String, CaseIterable {
    case web, images, videos, news

    var title: String {
        switch self {
        case .web: return "Всё"
        case .images: return "Картинки"
        case .videos: return "Видео"
        case .news: return "Новости"
        }
    }

    func count(_ number: Int) -> String {
        switch self {
        case .web: return plural(number, "результат", "результата", "результатов")
        case .images: return plural(number, "картинка", "картинки", "картинок")
        case .videos: return "\(number) видео"
        case .news: return plural(number, "новость", "новости", "новостей")
        }
    }
}

func plural(_ number: Int, _ one: String, _ few: String, _ many: String) -> String {
    let (tens, units) = (number % 100, number % 10)
    if (11...14).contains(tens) { return "\(number) \(many)" }
    return "\(number) " + (units == 1 ? one : (2...4).contains(units) ? few : many)
}

/// Страница поиска Aurora: `aurora://search?q=космос&t=news`.
struct SearchQuery: Equatable {
    static let scheme = "aurora"
    static let host = "search"

    var text: String
    var scope = SearchScope.web
    /// Выдача для боковой панели: строка поиска там своя, в программе.
    var isPanel = false

    init(text: String, scope: SearchScope = .web, isPanel: Bool = false) {
        self.text = text
        self.scope = scope
        self.isPanel = isPanel
    }

    init?(_ url: URL?) {
        guard let url, url.scheme?.lowercased() == Self.scheme, url.host == Self.host,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        let text = (value("q") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        self.init(text: text, scope: value("t").flatMap { SearchScope(rawValue: $0) } ?? .web, isPanel: value("panel") != nil)
    }

    var url: URL? {
        let suffix = (scope == .web ? "" : "&t=" + scope.rawValue) + (isPanel ? "&panel=1" : "")
        return SearchEngine.url("\(Self.scheme)://\(Self.host)", "q", text).flatMap { URL(string: $0.absoluteString + suffix) }
    }
}

/// Один результат. Разделы отличаются лишь тем, какие поля заполнены.
struct SearchItem: Equatable {
    var title: String
    var url: URL
    /// Описание сайта.
    var snippet = ""
    /// Канал, издание и дата.
    var note = ""
    var image: URL?
    var duration = ""
    /// Картинка целиком: в выдаче показано уменьшенное превью.
    var full: URL?
}

/// Почему нет выдачи — словами: человеку нужен следующий шаг, а не текст сетевой библиотеки.
enum SearchProblem: Error, Equatable {
    case offline, slow, refused(Int), blocked, unreadable

    var text: String {
        switch self {
        case .offline: return "Нет связи с источником. Проверьте подключение к интернету."
        case .slow: return "Источник не ответил вовремя. Попробуйте ещё раз."
        case .refused(let code): return "Источник отказал в ответе (код \(code)). Попробуйте чуть позже."
        case .blocked: return "Источник просит подтвердить, что вы не робот. Попробуйте чуть позже."
        case .unreadable: return "Источник прислал непонятный ответ. Попробуйте ещё раз."
        }
    }
}

/// Поиск без ключей: сайты и видео — DuckDuckGo, картинки — Wikimedia Commons, новости — Bing.
enum Search {
    private static let sizeLimit = 4_000_000

    private static let session: URLSession = {
        let options = URLSessionConfiguration.ephemeral
        options.timeoutIntervalForRequest = 12
        options.httpShouldSetCookies = false
        // Телефонам Bing вместо ленты новостей отдаёт обычную страницу, поэтому имя то же, что у Aurora для Windows.
        options.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AuroraBrowser/1.0",
            "Accept-Language": "ru,en;q=0.7",
        ]
        return URLSession(configuration: options)
    }()

    static func find(_ query: SearchQuery) async throws -> [SearchItem] {
        switch query.scope {
        case .web: return try await web(query.text)
        case .images:
            let bing = "https://www.bing.com/images/async?first=0&count=35&mmasync=1&setlang=ru&cc=RU"
            if let data = try? await load(bing, "q", query.text) {
                let found = SearchParser.bingImages(text(data))
                if !found.isEmpty { return found }
            }
            let base = "https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrnamespace=6&gsrlimit=24&prop=imageinfo&iiprop=url&iiurlwidth=480&format=json"
            return SearchParser.commons(try await load(base, "gsrsearch", query.text))
        case .videos: return try await videos(query.text)
        case .news: return SearchParser.news(text(try await load("https://www.bing.com/news/search?format=RSS", "q", query.text)))
        }
    }

    private static func web(_ query: String) async throws -> [SearchItem] {
        do {
            let body = text(try await load("https://html.duckduckgo.com/html/", "q", query))
            let items = SearchParser.web(body)
            if items.isEmpty, body.contains("anomaly") || body.contains("challenge") { throw SearchProblem.blocked }
            return items
        } catch let problem as SearchProblem where problem != .offline {
            // DuckDuckGo не отвечает — спрашиваем Bing. Не вышло и там — говорим о первой причине.
            log.error("поиск: \(problem.text, privacy: .public)")
            guard let data = try? await load("https://www.bing.com/search?format=rss", "q", query) else { throw problem }
            let items = SearchParser.feed(text(data))
            guard !items.isEmpty else { throw problem }
            return items
        }
    }

    private static func videos(_ query: String) async throws -> [SearchItem] {
        let page = text(try await load("https://duckduckgo.com/?iax=videos&ia=videos", "q", query))
        guard let token = SearchParser.videoToken(page) else { throw SearchProblem.unreadable }
        return try SearchParser.videos(try await load("https://duckduckgo.com/v.js?l=us-en&o=json&f=,,,&p=1&vqd=\(token)", "q", query))
    }

    private static func text(_ data: Data) -> String { String(decoding: data, as: UTF8.self) }

    private static func load(_ base: String, _ name: String, _ query: String) async throws -> Data {
        guard let url = SearchEngine.url(base, name, query) else { throw SearchProblem.unreadable }
        do {
            let (data, response) = try await session.data(from: url)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 200
            guard (200..<300).contains(code) else { throw SearchProblem.refused(code) }
            guard data.count <= sizeLimit else { throw SearchProblem.unreadable }
            return data
        } catch let error as URLError {
            log.error("поиск: \(error.localizedDescription, privacy: .public)")
            throw error.code == .timedOut ? SearchProblem.slow : SearchProblem.offline
        }
    }

    /// Загрузка для краткого ответа: сбой — просто нет карточки.
    static func fetch(_ url: URL) async -> Data? {
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true, data.count <= sizeLimit else { return nil }
        return data
    }

    /// Подсказки к набранному. Без сети их просто не будет.
    static func suggestions(_ text: String, engine: SearchEngine) async -> [String] {
        guard let url = engine.suggestURL(text), let (data, _) = try? await URLSession.shared.data(from: url) else { return [] }
        return Address.parseSuggestions(data)
    }
}
