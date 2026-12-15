import Foundation

/// Разбор ответов источников. Чужой текст отсюда выходит без тегов, а в страницу попадает экранированным.
enum SearchParser {
    private static let webLimit = 20, imageLimit = 35, videoLimit = 16, newsLimit = 15

    // MARK: Сайты

    static func web(_ body: String) -> [SearchItem] {
        // Каждый кусок — один результат, поэтому чужое описание к нему не прилипнет.
        let parts = body.components(separatedBy: "class=\"result__a\"").dropFirst()
        return Array(parts.compactMap(webItem).prefix(webLimit))
    }

    private static func webItem(_ part: String) -> SearchItem? {
        guard let href = between(part, "href=\"", "\""), let title = between(part, ">", "</a>").map(clean), !title.isEmpty,
              let url = page(target(href, parameter: "uddg")) else { return nil }
        let snippet = between(part, "class=\"result__snippet\"", "</a>").flatMap { between($0 + "</a>", ">", "</a>") }
        return SearchItem(title: title, url: url, snippet: snippet.map(clean) ?? "")
    }

    /// Запасной источник: лента Bing.
    static func feed(_ xml: String) -> [SearchItem] {
        let found = items(xml).compactMap { item -> SearchItem? in
            guard let title = tag(item, "title"), !title.isEmpty, let url = tag(item, "link").flatMap(page) else { return nil }
            return SearchItem(title: title, url: url, snippet: tag(item, "description") ?? "")
        }
        return Array(found.prefix(webLimit))
    }

    // MARK: Новости

    static func news(_ xml: String) -> [SearchItem] {
        let found = items(xml).compactMap { item -> SearchItem? in
            guard let title = tag(item, "title"), !title.isEmpty, let link = tag(item, "link"),
                  let url = page(target(link, parameter: "url")) else { return nil }
            let note = [tag(item, "News:Source") ?? "", shortDate(tag(item, "pubDate") ?? "")].filter { !$0.isEmpty }
            return SearchItem(title: title, url: url, note: note.joined(separator: " · "), image: tag(item, "News:Image").flatMap(secure))
        }
        return Array(found.prefix(newsLimit))
    }

    /// `Sat, 13 Dec 2026 10:00:00 GMT` → `13 дек`.
    static func shortDate(_ date: String) -> String {
        let parts = date.split(separator: " ").map(String.init)
        let english = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let russian = ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
        guard parts.count > 2, let day = Int(parts[1]), let month = english.firstIndex(of: parts[2]) else { return "" }
        return "\(day) \(russian[month])"
    }

    private static func items(_ xml: String) -> [String] {
        xml.components(separatedBy: "<item>").dropFirst().map { $0.components(separatedBy: "</item>")[0] }
    }

    private static func tag(_ item: String, _ name: String) -> String? {
        guard let raw = between(item, "<\(name)>", "</\(name)>") else { return nil }
        return clean(raw.replacingOccurrences(of: "<![CDATA[", with: "").replacingOccurrences(of: "]]>", with: ""))
    }

    // MARK: Картинки

    private struct BingImage: Decodable { var purl: String?, murl: String?, turl: String?, t: String? }

    /// Картинки Bing: данные карточки лежат JSON-ом в её атрибуте `m`, как и на компьютере.
    static func bingImages(_ body: String) -> [SearchItem] {
        let found = body.components(separatedBy: "class=\"iusc\"").dropFirst().compactMap { card -> SearchItem? in
            guard let raw = between(card, " m=\"", "\""),
                  let item = try? JSONDecoder().decode(BingImage.self, from: Data(unescape(raw).utf8)),
                  let thumb = item.turl.flatMap(secure), let url = item.purl.flatMap(page) else { return nil }
            return SearchItem(title: clean(item.t ?? ""), url: url, note: Address.host(url), image: thumb, full: item.murl.flatMap(secure))
        }
        return Array(found.prefix(imageLimit))
    }

    private struct Commons: Decodable {
        struct Query: Decodable { var pages: [String: Page] }
        struct Page: Decodable { var title: String?, index: Int?, imageinfo: [Info]? }
        struct Info: Decodable { var thumburl: String?, descriptionurl: String?, url: String? }
        var query: Query?
    }

    static func commons(_ data: Data) -> [SearchItem] {
        // Когда ничего не нашлось, раздела `query` в ответе нет.
        guard let pages = (try? JSONDecoder().decode(Commons.self, from: data))?.query?.pages.values else { return [] }
        let found = pages.sorted { ($0.index ?? .max) < ($1.index ?? .max) }.compactMap { item -> SearchItem? in
            guard let info = item.imageinfo?.first, let image = info.thumburl.flatMap(secure) else { return nil }
            let name = (item.title ?? "Без названия").replacingOccurrences(of: "File:", with: "").replacingOccurrences(of: "_", with: " ")
            return SearchItem(
                title: (name as NSString).deletingPathExtension, url: info.descriptionurl.flatMap(page) ?? image, image: image,
                full: info.url.flatMap(secure))
        }
        return Array(found.prefix(imageLimit))
    }

    // MARK: Видео

    private struct Videos: Decodable {
        struct Item: Decodable { var content: String?, title: String?, duration: String?, uploader: String?, images: Images? }
        struct Images: Decodable { var medium: String? }
        var results: [Item]?
    }

    static func videos(_ data: Data) throws -> [SearchItem] {
        guard let reply = try? JSONDecoder().decode(Videos.self, from: data) else { throw SearchProblem.unreadable }
        let found = (reply.results ?? []).compactMap { item -> SearchItem? in
            guard let url = item.content.flatMap(page) else { return nil }
            let note = [item.uploader ?? "", Address.host(url)].filter { !$0.isEmpty }.joined(separator: " · ")
            return SearchItem(
                title: item.title ?? "Без названия", url: url, note: note, image: item.images?.medium.flatMap(secure), duration: item.duration ?? "")
        }
        return Array(found.prefix(videoLimit))
    }

    /// Разовый ключ, без которого DuckDuckGo не отдаёт видео.
    static func videoToken(_ page: String) -> String? {
        guard let token = between(page, "vqd=\"", "\""), token.count > 8, token.allSatisfy({ $0.isNumber || $0 == "-" }) else { return nil }
        return token
    }

    // MARK: Адреса и текст

    /// Настоящий адрес из ссылки-посредника: `/l/?uddg=https%3A%2F%2F…`.
    private static func target(_ link: String, parameter: String) -> String {
        let link = unescape(link)
        let full = link.hasPrefix("//") ? "https:" + link : link
        let inner = URLComponents(string: full)?.queryItems?.first { $0.name == parameter }?.value ?? ""
        return inner.hasPrefix("http") ? inner : full
    }

    /// Открывать можно только обычные страницы.
    private static func page(_ text: String) -> URL? {
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()), url.host?.isEmpty == false else { return nil }
        return url
    }

    private static func secure(_ text: String) -> URL? {
        page(text.hasPrefix("http://") ? "https://" + text.dropFirst(7) : text)
    }

    private static func between(_ text: String, _ open: String, _ close: String) -> String? {
        guard let start = text.range(of: open), let end = text.range(of: close, range: start.upperBound..<text.endIndex) else { return nil }
        return String(text[start.upperBound..<end.lowerBound])
    }

    /// Убирает теги, раскрывает сущности и лишние пробелы.
    static func clean(_ html: String) -> String {
        unescape(html.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let entities = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "mdash": "—", "ndash": "–", "laquo": "«", "raquo": "»", "hellip": "…",
    ]

    static func unescape(_ text: String) -> String {
        var out = ""
        var rest = Substring(text)
        while let start = rest.firstIndex(of: "&") {
            out += rest[..<start]
            let tail = rest[rest.index(after: start)...]
            if let end = tail.prefix(10).firstIndex(of: ";"), let known = decoded(String(tail[..<end])) {
                out += known
                rest = tail[tail.index(after: end)...]
            } else {
                out += "&"
                rest = tail
            }
        }
        return out + rest
    }

    private static func decoded(_ entity: String) -> String? {
        if let known = entities[entity] { return known }
        guard entity.hasPrefix("#") else { return nil }
        let number = entity.dropFirst().lowercased()
        let code = number.hasPrefix("x") ? UInt32(number.dropFirst(), radix: 16) : UInt32(number)
        return code.flatMap { Unicode.Scalar($0) }.map { String(Character($0)) }
    }
}
