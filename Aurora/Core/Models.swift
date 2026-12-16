import Foundation

enum ThemeMode: String, Codable, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dark: return "Тёмная"
        case .light: return "Светлая"
        case .system: return "Системная"
        }
    }
}

struct Settings: Codable, Equatable {
    var theme: ThemeMode = .dark
    var engine: SearchEngine = .aurora
    var adblock = true
    var suggestions = true
    var restoreTabs = true
    /// Показывать скачанный файл сразу, как он готов.
    var openDownloads = true
    /// Сайты, на которых реклама не блокируется.
    var allowedHosts: [String] = []
    /// Когда появился свой поиск, номер стал вторым.
    var edition = 2
    /// Заставка при каждом запуске. Первый раз она показывается сама.
    var splash = false
    /// Ответ нейронки над выдачей: бесплатный сервис, без ключа.
    var aiAnswers = true
}

extension Settings {
    /// Поля, которых нет в старом файле, берутся по умолчанию: обновление не сбросит остальные.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        theme = try box.decodeIfPresent(ThemeMode.self, forKey: .theme) ?? theme
        engine = try box.decodeIfPresent(SearchEngine.self, forKey: .engine) ?? engine
        // Раньше Google стоял сам собой: такие настройки переходят на свой поиск, а выбранные человеком остаются.
        if try box.decodeIfPresent(Int.self, forKey: .edition) == nil, engine == .google { engine = .aurora }
        adblock = try box.decodeIfPresent(Bool.self, forKey: .adblock) ?? adblock
        suggestions = try box.decodeIfPresent(Bool.self, forKey: .suggestions) ?? suggestions
        restoreTabs = try box.decodeIfPresent(Bool.self, forKey: .restoreTabs) ?? restoreTabs
        openDownloads = try box.decodeIfPresent(Bool.self, forKey: .openDownloads) ?? openDownloads
        allowedHosts = try box.decodeIfPresent([String].self, forKey: .allowedHosts) ?? allowedHosts
        splash = try box.decodeIfPresent(Bool.self, forKey: .splash) ?? splash
        aiAnswers = try box.decodeIfPresent(Bool.self, forKey: .aiAnswers) ?? aiAnswers
    }
}

struct Bookmark: Codable, Equatable, Identifiable {
    var url: URL
    var title: String
    var id: URL { url }
}

struct Visit: Codable, Equatable, Identifiable {
    var url: URL
    var title: String
    var date: Date
    var id: URL { url }
}

struct SavedTab: Codable, Equatable {
    var url: URL
    var title: String
}

struct Session: Codable, Equatable {
    var tabs: [SavedTab] = []
    var active = 0
}

/// История: каждый адрес встречается один раз, свежие — в начале.
struct History: Codable, Equatable {
    /// Как на компьютере: иначе старые страницы из облака считались бы удалёнными здесь.
    static let limit = 3000
    private(set) var visits: [Visit] = []

    mutating func record(_ url: URL, title: String, date: Date = Date()) {
        visits.removeAll { $0.url == url }
        visits.insert(Visit(url: url, title: title, date: date), at: 0)
        if visits.count > Self.limit { visits.removeLast(visits.count - Self.limit) }
    }

    mutating func rename(_ url: URL, title: String) {
        guard let index = visits.firstIndex(where: { $0.url == url }) else { return }
        visits[index].title = title
    }

    mutating func remove(_ url: URL) { visits.removeAll { $0.url == url } }
    mutating func clear() { visits = [] }

    /// Историю прислал аккаунт: свежие — в начале.
    mutating func replace(_ list: [Visit]) {
        visits = Array(list.sorted { $0.date > $1.date }.prefix(Self.limit))
    }

    func search(_ text: String, limit: Int = .max) -> [Visit] {
        let query = text.trimmingCharacters(in: .whitespaces)
        let found = query.isEmpty ? visits : visits.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.url.absoluteString.localizedCaseInsensitiveContains(query)
        }
        return Array(found.prefix(limit))
    }
}
