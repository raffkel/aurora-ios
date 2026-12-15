import Foundation

/// Краткий ответ над выдачей из Википедии, как в Aurora для Windows.
/// Лучше не показать ничего, чем ответить не о том: статья берётся по точному названию
/// или когда все слова запроса есть в её заголовке.
struct SearchAnswer: Equatable {
    var title: String
    var subtitle = ""
    var text: String
    var image: URL?
    var url: URL
    /// Похожие статьи: готовые запросы для «Смотрите также».
    var related: [String] = []
}

enum Answers {
    private static let maxChars = 420
    private static let maxWords = 6
    private static let extraWords = 2
    private static let maxSubtitle = 90
    private static let relatedCount = 4
    private static let fields = "action=query&format=json&formatversion=2&redirects=1&prop=extracts%7Cpageimages%7Cinfo%7Cpageprops%7Cdescription&exintro=1&explaintext=1&exlimit=max&inprop=url&piprop=thumbnail&pithumbsize=480&ppprop=disambiguation"
    private static let questions = ["что это такое ", "что такое ", "кто такой ", "кто такая ", "кто такие ", "что значит ", "что означает ", "what is ", "who is ", "определение "]
    private static let tails = [" что это такое", " что это", " кто это", " это", " википедия", " wikipedia"]

    /// Ответ или `nil`. Сбой сети — тоже `nil`: карточка лишь дополняет выдачу.
    static func find(_ query: String, load: (URL) async -> Data?) async -> SearchAnswer? {
        let subject = subject(query)
        let count = subject.split(separator: " ").count
        guard count > 0, count <= maxWords else { return nil }
        let cyrillic = subject.unicodeScalars.contains { (0x400...0x4FF).contains($0.value) }
        for language in cyrillic ? ["ru"] : ["ru", "en"] {
            if var answer = await lookUp(language, subject, load) {
                answer.related = await related(language, answer.title, load)
                return answer
            }
        }
        return nil
    }

    private static func lookUp(_ language: String, _ subject: String, _ load: (URL) async -> Data?) async -> SearchAnswer? {
        let base = "https://\(language).wikipedia.org/w/api.php?\(fields)"
        let name = encode(subject.replacingOccurrences(of: "|", with: " "))
        if let url = URL(string: base + "&titles=" + name), let data = await load(url),
           let answer = pages(data).lazy.compactMap(answer).first { return answer }
        guard let url = URL(string: base + "&generator=search&gsrnamespace=0&gsrlimit=3&gsrsearch=" + name), let data = await load(url) else { return nil }
        return pages(data).filter { isAbout($0.title ?? "", subject) }.lazy.compactMap(answer).first
    }

    private static func related(_ language: String, _ title: String, _ load: (URL) async -> Data?) async -> [String] {
        let address = "https://\(language).wikipedia.org/w/api.php?action=query&format=json&formatversion=2&list=search&srnamespace=0&srprop=&srlimit=8&srsearch=morelike:" + encode(title)
        guard let url = URL(string: address), let data = await load(url),
              let found = try? JSONDecoder().decode(Related.self, from: data) else { return [] }
        let titles = (found.query?.search ?? []).map(\.title).filter { $0 != title && !$0.hasSuffix("(значения)") && !$0.hasSuffix("(disambiguation)") }
        return Array(titles.prefix(relatedCount))
    }

    // MARK: Разбор

    struct Page: Decodable {
        struct Thumb: Decodable { var source: String? }
        struct Props: Decodable { var disambiguation: String? }
        var title: String?, ns: Int?, index: Int?, extract: String?, fullurl: String?, description: String?
        var thumbnail: Thumb?
        var pageprops: Props?
    }

    private struct Reply: Decodable {
        struct Query: Decodable { var pages: [Page]? }
        var query: Query?
    }

    private struct Related: Decodable {
        struct Hit: Decodable { var title: String }
        struct Query: Decodable { var search: [Hit]? }
        var query: Query?
    }

    static func pages(_ data: Data) -> [Page] {
        let pages = (try? JSONDecoder().decode(Reply.self, from: data))?.query?.pages ?? []
        return pages.sorted { ($0.index ?? .max) < ($1.index ?? .max) }
    }

    static func answer(_ page: Page) -> SearchAnswer? {
        // «Яблоко (значения)» — список статей, а не ответ.
        guard page.ns == 0, page.pageprops?.disambiguation == nil, let title = page.title,
              let extract = page.extract, let paragraph = firstParagraph(extract),
              let link = page.fullurl, link.hasPrefix("https://"), let url = URL(string: link) else { return nil }
        let image = page.thumbnail?.source.flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil }
        return SearchAnswer(title: title, subtitle: subtitle(page.description ?? ""), text: shorten(paragraph), image: image, url: url)
    }

    // MARK: Текст

    /// «Что такое магнитный поток?» → «магнитный поток».
    static func subject(_ query: String) -> String {
        var text = query.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while let last = text.last, "?!. ".contains(last) { text.removeLast() }
        if let start = questions.first(where: { text.hasPrefix($0) }) { text = String(text.dropFirst(start.count)) }
        if let end = tails.first(where: { text.hasSuffix($0) }) { text = String(text.dropLast(end.count)) }
        return text.trimmingCharacters(in: CharacterSet(charactersIn: " -—,\"«»"))
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Слово без окончания: «магнитного» и «магнитный» — одно и то же.
    private static func stem(_ word: String) -> String {
        let length = word.count
        let kept = length >= 8 ? length - 3 : length >= 6 ? length - 2 : min(length, 4)
        return String(word.prefix(kept))
    }

    static func isAbout(_ title: String, _ subject: String) -> Bool {
        let wanted = words(subject)
        let all = words(title)
        let main = words(title.components(separatedBy: " (")[0])
        return !wanted.isEmpty && main.count <= wanted.count + extraWords
            && wanted.allSatisfy { word in all.contains { $0.hasPrefix(stem(word)) } }
    }

    private static func firstParagraph(_ extract: String) -> String? {
        // Ударение срастается с буквой в один символ, поэтому убирать его нужно по кодам, а не по буквам.
        let hidden: Set<Unicode.Scalar> = ["\u{301}", "\u{2061}", "\u{200B}"]
        return extract.components(separatedBy: "\n").lazy
            .map { line in
                var scalars = String.UnicodeScalarView()
                scalars.append(contentsOf: line.unicodeScalars.filter { !hidden.contains($0) })
                return String(scalars).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            }
            .first { $0.count > 30 }
    }

    /// «программа UNIX. Название…» → «Программа UNIX».
    static func subtitle(_ description: String) -> String {
        let line = (description.components(separatedBy: ". ").first ?? "").trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard line.count <= maxSubtitle, let first = line.first else { return "" }
        return first.uppercased() + line.dropFirst()
    }

    /// Обрезает по концу предложения, а если первое слишком длинное — по слову.
    static func shorten(_ text: String) -> String {
        guard text.count > maxChars else { return text }
        let head = String(text.prefix(maxChars))
        // Последний конец предложения: за точкой пробел и заглавная буква.
        let whole = NSRange(head.startIndex..., in: head)
        if let last = sentenceEnd?.matches(in: head, range: whole).last, last.range.location > 60,
           let range = Range(last.range, in: head) {
            return String(head[..<range.upperBound])
        }
        let cut = head.range(of: " ", options: .backwards).map { String(head[..<$0.lowerBound]) } ?? head
        return cut.trimmingCharacters(in: CharacterSet(charactersIn: ",;:— ")) + "…"
    }

    private static let sentenceEnd = try? NSRegularExpression(pattern: "[.!?](?= [А-ЯЁA-Z«])")

    private static func encode(_ text: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}
