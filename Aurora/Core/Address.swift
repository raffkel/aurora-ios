import Foundation

enum SearchEngine: String, Codable, CaseIterable, Identifiable {
    case aurora, google, duckduckgo, yandex, bing
    var id: String { rawValue }

    var title: String {
        switch self {
        case .aurora: return "Aurora"
        case .google: return "Google"
        case .duckduckgo: return "DuckDuckGo"
        case .yandex: return "Яндекс"
        case .bing: return "Bing"
        }
    }

    func searchURL(_ query: String) -> URL? {
        switch self {
        case .aurora: return SearchQuery(text: query).url
        case .google: return Self.url("https://www.google.com/search", "q", query)
        case .duckduckgo: return Self.url("https://duckduckgo.com/", "q", query)
        case .yandex: return Self.url("https://yandex.ru/search/", "text", query)
        case .bing: return Self.url("https://www.bing.com/search", "q", query)
        }
    }

    /// Все сервисы отвечают одинаково: `[запрос, [подсказки]]`.
    func suggestURL(_ query: String) -> URL? {
        switch self {
        case .google: return Self.url("https://suggestqueries.google.com/complete/search?client=firefox&ie=utf-8&oe=utf-8", "q", query)
        case .aurora, .duckduckgo: return Self.url("https://duckduckgo.com/ac/?type=list", "q", query)
        case .yandex: return Self.url("https://suggest.yandex.ru/suggest-ff.cgi", "part", query)
        case .bing: return Self.url("https://api.bing.com/osjson.aspx", "query", query)
        }
    }

    static func url(_ base: String, _ name: String, _ query: String) -> URL? {
        // URLQueryItem не трогает «+», и сервер прочёл бы его как пробел.
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        guard let value = query.addingPercentEncoding(withAllowedCharacters: safe) else { return nil }
        return URL(string: base + (base.contains("?") ? "&" : "?") + name + "=" + value)
    }
}

enum Address {
    /// Превращает набранное в адрес, а если это не адрес — в поисковый запрос.
    static func resolve(_ input: String, engine: SearchEngine) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return url(from: text) ?? engine.searchURL(text)
    }

    static func url(from text: String) -> URL? {
        guard !text.contains(where: \.isWhitespace) else { return nil }
        let lower = text.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            guard let url = URL(string: text), url.host?.isEmpty == false else { return nil }
            return url
        }
        // «слово:что-то» — чужая схема, кроме «узел:порт».
        let head = String(text.prefix { !"/?#".contains($0) })
        let parts = head.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2, !head.contains("@"), let host = parts.first, looksLikeHost(String(host)) else { return nil }
        if parts.count == 2, Int(parts[1]).map({ (1...65535).contains($0) }) != true { return nil }
        let local = host.lowercased() == "localhost" || isIPv4(String(host))
        return URL(string: (local ? "http://" : "https://") + text)
    }

    private static func looksLikeHost(_ host: String) -> Bool {
        if host.lowercased() == "localhost" || isIPv4(host) { return true }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ isLabel(String($0)) }), let zone = labels.last else { return false }
        return zone.count >= 2 && !zone.allSatisfy(\.isNumber)
    }

    private static func isLabel(_ label: String) -> Bool {
        !label.isEmpty && !label.hasPrefix("-") && !label.hasSuffix("-")
            && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }

    private static func isIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { Int($0).map { (0...255).contains($0) } == true }
    }

    /// Адрес из ссылки `aurora://open?url=…`. Позвать Aurora может любая программа и любой сайт, поэтому годятся только обычные страницы.
    static func incoming(_ link: URL) -> URL? {
        guard link.scheme?.lowercased() == "aurora", link.host?.lowercased() == "open",
              let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems,
              let text = items.first(where: { $0.name == "url" })?.value,
              let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()), url.host?.isEmpty == false
        else { return nil }
        return url
    }

    /// Ссылка, с которой систему попросили открыть Aurora: обычный адрес, файл или `aurora://`.
    static func external(_ link: URL) -> URL? {
        if link.isFileURL { return link }
        if ["http", "https"].contains(link.scheme?.lowercased()), link.host?.isEmpty == false { return link }
        return incoming(link)
    }

    /// Имя узла без www — так сайт узнают люди.
    static func host(_ url: URL?) -> String {
        guard let host = url?.host?.lowercased() else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    static func pretty(_ url: URL) -> String {
        let full = url.absoluteString
        var text = full
        for prefix in ["https://", "http://"] where text.hasPrefix(prefix) { text.removeFirst(prefix.count) }
        if text.hasPrefix("www.") { text.removeFirst(4) }
        if text.hasSuffix("/") { text.removeLast() }
        return text.removingPercentEncoding ?? text
    }

    static func parseSuggestions(_ data: Data) -> [String] {
        guard let reply = try? JSONSerialization.jsonObject(with: data) as? [Any], reply.count > 1 else { return [] }
        return reply[1] as? [String] ?? []
    }
}

/// Имя файла от сайта: без папок и без служебных знаков.
func safeFileName(_ suggested: String) -> String {
    let name = suggested.components(separatedBy: CharacterSet(charactersIn: "/\\:").union(.controlCharacters)).joined(separator: "_")
    let trimmed = name.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    return trimmed.isEmpty ? "файл" : String(trimmed.suffix(120))
}
