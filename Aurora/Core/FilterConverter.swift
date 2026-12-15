import Foundation

/// Переводит списки Adblock Plus в правила, которые понимает движок Safari.
/// Что перевести точно нельзя, пропускается: лишняя реклама лучше сломанного сайта.
struct FilterConverter {
    struct Rule: Encodable, Equatable {
        struct Trigger: Encodable, Equatable {
            var urlFilter: String
            var resourceType: [String]?
            var loadType: [String]?
            var loadContext: [String]?
            var ifDomain: [String]?
            var unlessDomain: [String]?

            enum CodingKeys: String, CodingKey {
                case urlFilter = "url-filter", resourceType = "resource-type", loadType = "load-type"
                case loadContext = "load-context", ifDomain = "if-domain", unlessDomain = "unless-domain"
            }
        }

        struct Action: Encodable, Equatable {
            var type: String
            var selector: String?
        }

        var trigger: Trigger
        var action: Action
    }

    /// WebKit принимает не больше 150 000 правил в одном списке.
    static let limit = 140_000
    private static let selectorsPerRule = 400
    /// Короче этого шаблон задевает слишком многое.
    private static let shortestPattern = 5
    /// Всё, кроме самих страниц: открытый человеком адрес не блокируется никогда.
    private static let content = ["image", "style-sheet", "script", "font", "raw", "svg-document", "media"]
    private static let types = [
        "image": ["image"], "stylesheet": ["style-sheet"], "script": ["script"], "font": ["font"],
        "media": ["media"], "xmlhttprequest": ["raw"], "websocket": ["raw"], "ping": ["raw"], "other": ["raw"],
        "object": ["media"], "subdocument": ["document"],
    ]
    /// Не меняют, что блокировать, — их можно просто не учитывать.
    private static let harmless: Set<String> = ["important", "match-case", "~match-case"]
    /// Расширенный синтаксис AdGuard и uBlock: сценарии, стили, `:has()`. Safari его не выполнит.
    private static let extended = try? NSRegularExpression(pattern: "#[%?$@+]|\\$\\$")

    private var blocks: [Rule] = []
    private var exceptions: [Rule] = []
    private var generic: [String] = []
    private var bySite: [String: [String]] = [:]
    private var spared: Set<String> = []

    mutating func add(_ text: String) {
        for line in text.split(whereSeparator: \.isNewline) {
            addLine(line.trimmingCharacters(in: .whitespaces))
        }
    }

    /// Исключения идут последними: они отменяют только то, что стоит выше.
    func rules() -> [Rule] {
        let hiding = hidingRules()
        let room = max(Self.limit - hiding.count - exceptions.count, 0)
        return hiding + Array(blocks.prefix(room)) + exceptions
    }

    func json() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return String(decoding: try encoder.encode(rules()), as: UTF8.self)
    }

    // MARK: Разбор строк

    private mutating func addLine(_ line: String) {
        guard !line.isEmpty, !line.hasPrefix("!"), !line.hasPrefix("["), line.allSatisfy(\.isASCII) else { return }
        let whole = NSRange(line.startIndex..., in: line)
        if line.contains("#@#") {
            spared.formUnion(line.components(separatedBy: "#@#").dropFirst())
        } else if line.contains("##") {
            addHiding(line)
        } else if Self.extended?.firstMatch(in: line, range: whole) == nil {
            addNetwork(line)
        }
    }

    private mutating func addHiding(_ line: String) {
        let parts = line.components(separatedBy: "##")
        guard parts.count == 2, Self.isSimpleSelector(parts[1]) else { return }
        guard !parts[0].isEmpty else {
            generic.append(parts[1])
            return
        }
        for site in parts[0].split(separator: ",").map(String.init) where Self.isDomain(site) {
            bySite[site.lowercased(), default: []].append(parts[1])
        }
    }

    private mutating func addNetwork(_ line: String) {
        let allows = line.hasPrefix("@@")
        let body = allows ? String(line.dropFirst(2)) : line
        let (pattern, options) = Self.split(body)
        guard let filter = Self.urlFilter(pattern) else { return }
        var trigger = Rule.Trigger(urlFilter: filter, resourceType: Self.content)
        guard Self.apply(options, to: &trigger) else { return }
        if allows {
            exceptions.append(Rule(trigger: trigger, action: .init(type: "ignore-previous-rules")))
        } else {
            blocks.append(Rule(trigger: trigger, action: .init(type: "block")))
        }
    }

    private static func split(_ body: String) -> (String, [String]) {
        guard let dollar = body.lastIndex(of: "$") else { return (body, []) }
        let options = body[body.index(after: dollar)...].split(separator: ",").map(String.init)
        return (String(body[..<dollar]), options)
    }

    /// `false` — среди условий есть такое, которое Safari выразить не может.
    private static func apply(_ options: [String], to trigger: inout Rule.Trigger) -> Bool {
        var types: [String] = []
        for option in options where !harmless.contains(option) {
            if ["third-party", "3p", "~first-party", "~1p"].contains(option) {
                trigger.loadType = ["third-party"]
            } else if ["~third-party", "~3p", "first-party", "1p"].contains(option) {
                trigger.loadType = ["first-party"]
            } else if option.hasPrefix("domain=") {
                guard applyDomains(String(option.dropFirst(7)), to: &trigger) else { return false }
            } else if let known = Self.types[option] {
                types += known
                // Рамка внутри страницы, но никогда не сама страница, которую открыл человек.
                if option == "subdocument" { trigger.loadContext = ["child-frame"] }
            } else {
                return false
            }
        }
        // Рамки нельзя смешать с остальным: условие «внутри страницы» задело бы и картинки.
        if trigger.loadContext != nil, types != ["document"] { return false }
        if !types.isEmpty { trigger.resourceType = Array(Set(types)).sorted() }
        return true
    }

    /// Смешать «только на» и «кроме» в одном правиле Safari не позволяет.
    private static func applyDomains(_ list: String, to trigger: inout Rule.Trigger) -> Bool {
        let names = list.lowercased().split(separator: "|").map(String.init)
        let except = names.filter { $0.hasPrefix("~") }.map { String($0.dropFirst()) }
        guard !names.isEmpty, except.isEmpty || except.count == names.count else { return false }
        let sites = except.isEmpty ? names : except
        guard sites.allSatisfy(isDomain) else { return false }
        if except.isEmpty { trigger.ifDomain = sites.map { "*" + $0 } } else { trigger.unlessDomain = sites.map { "*" + $0 } }
        return true
    }

    /// Шаблон Adblock → регулярное выражение из тех немногих знаков, что понимает WebKit.
    static func urlFilter(_ pattern: String) -> String? {
        guard pattern.count >= shortestPattern, !(pattern.hasPrefix("/") && pattern.hasSuffix("/")) else { return nil }
        var body = Substring(pattern)
        var result = ""
        if body.hasPrefix("||") {
            result = "^https?://([^/:]+\\.)?"
            body = body.dropFirst(2)
        } else if body.hasPrefix("|") {
            result = "^"
            body = body.dropFirst()
        }
        var tail = ""
        if body.hasSuffix("|") {
            tail = "$"
            body = body.dropLast()
        } else if body.hasSuffix("^") {
            tail = "[/:?&=]"
            body = body.dropLast()
        }
        while body.hasSuffix("*") { body = body.dropLast() }
        while result.isEmpty, body.hasPrefix("*") { body = body.dropFirst() }
        guard body.count >= 3, !body.contains("|") else { return nil }
        for character in body {
            switch character {
            case "*": result += ".*"
            case "^": result += "[/:?&=]"
            case ".", "+", "?", "(", ")", "[", "]", "{", "}", "$", "\\": result += "\\" + String(character)
            default: result.append(character)
            }
        }
        return result + tail
    }

    // MARK: Скрытие элементов

    private func hidingRules() -> [Rule] {
        let shared = generic.filter { !spared.contains($0) }
        let everywhere = stride(from: 0, to: shared.count, by: Self.selectorsPerRule).map { start in
            Self.hide(shared[start..<min(start + Self.selectorsPerRule, shared.count)], on: nil)
        }
        let local = bySite.keys.sorted().compactMap { site -> Rule? in
            let selectors = (bySite[site] ?? []).filter { !spared.contains($0) }
            return selectors.isEmpty ? nil : Self.hide(selectors[...], on: site)
        }
        return everywhere + local
    }

    private static func hide(_ selectors: ArraySlice<String>, on site: String?) -> Rule {
        Rule(
            trigger: .init(urlFilter: ".*", ifDomain: site.map { ["*" + $0] }),
            action: .init(type: "css-display-none", selector: selectors.joined(separator: ", "))
        )
    }

    /// Класс, id или атрибут — `.ad`, `#box`, `[data-ad]`, `a[href*="ads."]`, `div.x > .y`.
    private static let part = #"(?:[.#][A-Za-z_][A-Za-z0-9_-]*|\[[A-Za-z_][A-Za-z0-9_-]*(?:[*^$|~]?="[^"\\\[\]]*")?\])"#
    private static let compound = "(?:[A-Za-z][A-Za-z0-9]*\(part)*|\(part)+)"
    private static let selectorShape = try? NSRegularExpression(pattern: "^\(compound)(?:(?: | > | \\+ | ~ )\(compound))*$")
    private static let partShape = try? NSRegularExpression(pattern: part)
    private static let longestSelector = 200

    /// Только то, что точно поймёт Safari: одна ошибка в селекторе отменила бы всю пачку.
    /// Голый тег вроде `div` спрятал бы полсайта, поэтому нужен хотя бы класс, id или атрибут.
    static func isSimpleSelector(_ selector: String) -> Bool {
        let range = NSRange(selector.startIndex..., in: selector)
        guard selector.count <= longestSelector, selector.allSatisfy(\.isASCII),
              selectorShape?.firstMatch(in: selector, range: range) != nil else { return false }
        return partShape?.firstMatch(in: selector, range: range) != nil
    }

    private static func isDomain(_ text: String) -> Bool {
        text.contains(".") && !text.hasPrefix("~")
            && text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "." }
    }
}
