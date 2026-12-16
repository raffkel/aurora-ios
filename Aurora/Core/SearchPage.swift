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
            return "<a href=\"\(escape(url))\"\(mark)>\(icons[scope] ?? "")\(scope.title)</a>"
        }.joined()
    }

    // MARK: Вторая часть

    /// С `ai` страница остаётся открытой: следом по частям придёт ответ нейронки.
    static func results(_ query: SearchQuery, _ items: [SearchItem], answer: SearchAnswer? = nil, ai: Bool = false) -> String {
        guard !items.isEmpty else {
            return finish(notice("Ничего не нашлось", "По запросу «\(query.text)» ничего нет. Попробуйте другие слова или другой раздел.", google(query)))
        }
        let rows = items.enumerated().map { index, item in
            let link = query.scope == .images ? "\(imageURL)?i=\(index)" : item.url.absoluteString
            return "<a class=\"item\" href=\"\(escape(link))\" style=\"--i:\(min(index, staggered))\">\(content(item, query))</a>"
        }
        let card = answer.map { self.answer($0, query) } ?? ""
        let list = card + "<p class=\"count\">\(query.scope.count(items.count))</p><div class=\"list\">\(rows.joined())</div>"
        let body = list + "<footer>Не нашлось нужное? \(google(query))</footer>"
        return ai ? hideWait + body + aiOpen : finish(body)
    }

    // MARK: Ответ нейронки

    /// Карточка стоит в конце разметки, а на экране — над выдачей: текст дописывается в неё, пока выдача уже видна.
    private static let aiOpen = "<section class=\"ai\" aria-live=\"polite\"><h2><i></i>Ответ нейронки</h2><p class=\"think\">Нейронка пишет ответ</p><p class=\"draft\">"
    private static let aiClose = "<style>.ai .draft,.ai .think{display:none}</style></main></body></html>"
    static let aiStarted = "<style>.ai .think{display:none}</style>"

    static func aiPiece(_ text: String) -> String { escape(text) }

    static func aiDone(_ html: String) -> String {
        "</p><div class=\"final\">\(html)</div><p class=\"by\">Нейронка может ошибаться: проверяйте по источникам</p></section>" + aiClose
    }

    static func aiFailed(_ text: String) -> String {
        "</p><p class=\"fail\">\(escape(text))</p></section>" + aiClose
    }

    static func failure(_ query: SearchQuery, _ problem: SearchProblem) -> String {
        let again = "<a class=\"main\" href=\"\(escape(query.url?.absoluteString ?? ""))\">Повторить</a>"
        return finish(notice("Поиск не ответил", problem.text, again + google(query)))
    }

    /// Карточка «что это такое» над выдачей, как на компьютере.
    private static func answer(_ answer: SearchAnswer, _ query: SearchQuery) -> String {
        let picture = answer.image.map { "<span class=\"pic\"><img alt=\"\" src=\"\(escape($0.absoluteString))\"></span>" } ?? ""
        let subtitle = answer.subtitle.isEmpty ? "" : "<p class=\"subtitle\">\(escape(answer.subtitle))</p>"
        let related = answer.related.compactMap { title -> String? in
            guard let url = SearchQuery(text: title).url else { return nil }
            return "<a href=\"\(escape(url.absoluteString))\">\(escape(title))</a>"
        }
        let more = related.isEmpty ? "" : "<h3>Смотрите также</h3><div class=\"related\">\(related.joined())</div>"
        return """
        <section class="answer"><header><div><h2>\(escape(answer.title))</h2>\(subtitle)</div>\(picture)</header>\
        <p class="text">\(marked(answer.text, answer.title))</p>\
        <a class="source" href="\(escape(answer.url.absoluteString))"><i>W</i>Подробнее в Википедии</a>\(more)</section>
        """
    }

    private static let hideWait = "<style>.wait{display:none!important}</style>"
    private static func finish(_ body: String) -> String { "\(hideWait)\(body)</main></body></html>" }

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
            return "<span class=\"pic\">\(image)</span>" + title + (item.note.isEmpty ? "" : "<span class=\"by\">\(escape(item.note))</span>")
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

    private static let icons: [SearchScope: String] = [
        .web: "<svg viewBox=\"0 0 24 24\" aria-hidden=\"true\"><rect x=\"4\" y=\"4\" width=\"6.5\" height=\"6.5\" rx=\"1.5\"/><rect x=\"13.5\" y=\"4\" width=\"6.5\" height=\"6.5\" rx=\"1.5\"/><rect x=\"4\" y=\"13.5\" width=\"6.5\" height=\"6.5\" rx=\"1.5\"/><rect x=\"13.5\" y=\"13.5\" width=\"6.5\" height=\"6.5\" rx=\"1.5\"/></svg>",
        .images: "<svg viewBox=\"0 0 24 24\" aria-hidden=\"true\"><rect x=\"3.5\" y=\"5\" width=\"17\" height=\"14\" rx=\"2.5\"/><circle cx=\"9\" cy=\"10\" r=\"1.6\"/><path d=\"m20.5 16-4.5-4.5L7 19\"/></svg>",
        .videos: "<svg viewBox=\"0 0 24 24\" aria-hidden=\"true\"><path d=\"M8 5.5v13l10.5-6.5z\"/></svg>",
        .news: "<svg viewBox=\"0 0 24 24\" aria-hidden=\"true\"><path d=\"M7 3.5h7l4.5 4.5v12.5H7z\"/><path d=\"M14 3.5V8h4.5M10 13h5.5M10 16.5h5.5\"/></svg>",
    ]

    private static let lens = "<svg viewBox=\"0 0 24 24\" aria-hidden=\"true\"><circle cx=\"11\" cy=\"11\" r=\"7\"/><path d=\"m16.5 16.5 4 4\"/></svg>"
}
