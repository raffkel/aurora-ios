import Foundation

/// Страница выдачи. Сценариев в ней нет: сначала уходит шапка с заготовками, потом — сами результаты.
enum SearchPage {
    /// Нажатие на строку в шапке: программа открывает свою адресную строку.
    static let editURL = "aurora://edit"
    /// Нажатие на картинку: программа открывает свой просмотр, а на сайт — по кнопке. `aurora://image?i=3`.
    static let imageURL = "aurora://image"

    /// Номер картинки из адреса просмотра.
    static func imageIndex(_ url: URL?) -> Int? {
        guard let url, url.absoluteString.hasPrefix(imageURL + "?"),
              let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "i" })?.value
        else { return nil }
        return Int(value).flatMap { $0 >= 0 ? $0 : nil }
    }
    private static let staggered = 10
    private static let ghosts = 8

    // MARK: Первая часть

    static func head(_ query: SearchQuery) -> String {
        let ghost = "<div class=\"ghost\"><i></i><i></i><i></i></div>"
        return """
        <!DOCTYPE html><html lang="ru"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src https:; font-src aurora:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
        <meta name="color-scheme" content="dark light"><meta name="referrer" content="no-referrer">
        <title>\(escape(query.text)) — поиск</title><style>\(SearchStyle.css)</style></head>
        <body class="\(query.isPanel ? "panel" : "full")"><header>\(query.isPanel ? "" : bar(query.text))<nav aria-label="Разделы поиска">\(scopes(query))</nav></header>
        <main class="\(query.scope.rawValue)"><div class="wait" role="status" aria-label="Ищем">\(String(repeating: ghost, count: ghosts))</div>
        """
    }

    private static func bar(_ text: String) -> String {
        "<a class=\"bar\" href=\"\(editURL)\" aria-label=\"Изменить запрос: \(escape(text))\">\(lens)<span>\(escape(text))</span></a>"
    }

    private static func scopes(_ query: SearchQuery) -> String {
        SearchScope.allCases.map { scope in
            let url = SearchQuery(text: query.text, scope: scope, isPanel: query.isPanel).url?.absoluteString ?? ""
            let mark = scope == query.scope ? " class=\"on\" aria-current=\"page\"" : ""
            return "<a href=\"\(escape(url))\"\(mark)>\(scope.title)</a>"
        }.joined()
    }

    // MARK: Вторая часть

    static func results(_ query: SearchQuery, _ items: [SearchItem]) -> String {
        guard !items.isEmpty else {
            return finish(notice("Ничего не нашлось", "По запросу «\(query.text)» ничего нет. Попробуйте другие слова или другой раздел.", google(query)))
        }
        let rows = items.enumerated().map { index, item in
            let link = query.scope == .images ? "\(imageURL)?i=\(index)" : item.url.absoluteString
            return "<a class=\"item\" href=\"\(escape(link))\" style=\"--i:\(min(index, staggered))\">\(content(item, query))</a>"
        }
        let list = "<p class=\"count\">\(query.scope.count(items.count))</p><div class=\"list\">\(rows.joined())</div>"
        return finish(list + "<footer>Не нашлось нужное? \(google(query))</footer>")
    }

    static func failure(_ query: SearchQuery, _ problem: SearchProblem) -> String {
        let again = "<a class=\"main\" href=\"\(escape(query.url?.absoluteString ?? ""))\">Повторить</a>"
        return finish(notice("Поиск не ответил", problem.text, again + google(query)))
    }

    private static func finish(_ body: String) -> String { "<style>.wait{display:none!important}</style>\(body)</main></body></html>" }

    private static func notice(_ title: String, _ text: String, _ actions: String) -> String {
        "<section class=\"notice\"><div class=\"halo\">\(lens)</div><h1>\(title)</h1><p>\(escape(text))</p><div class=\"actions\">\(actions)</div></section>"
    }

    private static func google(_ query: SearchQuery) -> String {
        "<a href=\"\(escape(SearchEngine.google.searchURL(query.text)?.absoluteString ?? ""))\">Искать в Google</a>"
    }

    private static func content(_ item: SearchItem, _ query: SearchQuery) -> String {
        let title = "<span class=\"title\">\(escape(item.title))</span>"
        let note = item.note.isEmpty ? "" : "<span class=\"note\">\(escape(item.note))</span>"
        // Пока картинки нет или она не загрузилась, на её месте остаётся подложка.
        let image = item.image.map { "<img alt=\"\" loading=\"lazy\" src=\"\(escape($0.absoluteString))\">" } ?? ""
        switch query.scope {
        case .web:
            let snippet = item.snippet.isEmpty ? "" : "<span class=\"snippet\">\(marked(item.snippet, query.text))</span>"
            return from(item.url) + title + snippet
        case .images:
            return "<span class=\"pic\">\(image)</span>" + title
        case .videos:
            let time = item.duration.isEmpty ? "" : "<b>\(escape(item.duration))</b>"
            return "<span class=\"pic\">\(image)\(time)</span>" + title + note
        case .news:
            return "<span class=\"text\">\(note)\(title)</span>" + (image.isEmpty ? "" : "<span class=\"pic\">\(image)</span>")
        }
    }

    /// `habr.com › ru › articles`: видно, куда ведёт ссылка, без технического хвоста.
    private static func from(_ url: URL) -> String {
        let host = Address.host(url)
        let path = url.path.split(separator: "/").map { " › " + String($0) }.joined()
        let letter = String(host.prefix(1)).uppercased()
        let icon = "<i>\(escape(letter))<img alt=\"\" loading=\"lazy\" src=\"https://icons.duckduckgo.com/ip3/\(escape(host)).ico\"></i>"
        return "<span class=\"from\">\(icon)<span>\(escape(host))<em>\(escape(path))</em></span></span>"
    }

    /// Слова запроса в описании выделены: глаз сразу находит нужное место.
    static func marked(_ text: String, _ query: String) -> String {
        let words = query.split(whereSeparator: \.isWhitespace).filter { $0.count > 2 }.map { NSRegularExpression.escapedPattern(for: String($0)) }
        let pattern = "(?<![\\p{L}\\d])(?:" + words.joined(separator: "|") + ")[\\p{L}\\d]*"
        guard !words.isEmpty, let finder = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return escape(text) }
        let source = text as NSString
        var out = ""
        var done = 0
        for match in finder.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            out += escape(source.substring(with: NSRange(location: done, length: match.range.location - done)))
            out += "<mark>" + escape(source.substring(with: match.range)) + "</mark>"
            done = NSMaxRange(match.range)
        }
        return out + escape(source.substring(from: done))
    }

    static func escape(_ text: String) -> String {
        [("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;"), ("'", "&#39;")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    private static let lens = "<svg viewBox=\"0 0 24 24\" aria-hidden=\"true\"><circle cx=\"11\" cy=\"11\" r=\"7\"/><path d=\"m16.5 16.5 4 4\"/></svg>"
}
