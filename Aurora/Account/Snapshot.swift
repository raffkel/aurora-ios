import Foundation

/// Данные аккаунта в облаке: тот же формат, что у Aurora для Windows.
struct CloudBookmark: Codable, Equatable {
    var url: String
    var title: String
}

struct CloudVisit: Codable, Equatable {
    var url: String
    var title: String
    var visits: Int
    var last_visit: Int
}

struct Snapshot: Equatable {
    static let historyLimit = 3000

    /// Настройки компьютера. Телефон их не меняет, а передаёт дальше как есть.
    var settings: [String: Any] = [:]
    var bookmarks: [CloudBookmark] = []
    var history: [CloudVisit] = []

    static func == (a: Snapshot, b: Snapshot) -> Bool {
        a.bookmarks == b.bookmarks && a.history == b.history && NSDictionary(dictionary: a.settings).isEqual(to: b.settings)
    }

    // MARK: Упаковка

    private static let maxBytes = 32 * 1024 * 1024

    /// JSON, сжатый zlib: так же пакует компьютер.
    func pack() throws -> Data {
        let object: [String: Any] = [
            "settings": settings,
            "bookmarks": bookmarks.map { ["url": $0.url, "title": $0.title] },
            "history": history.map { ["url": $0.url, "title": $0.title, "visits": $0.visits, "last_visit": $0.last_visit] },
        ]
        let json = try JSONSerialization.data(withJSONObject: object)
        guard let deflated = try? (json as NSData).compressed(using: .zlib) as Data else { return json }
        var packed = Data([0x78, 0x9C])
        packed.append(deflated)
        var check = Self.adler32(json).bigEndian
        packed.append(Data(bytes: &check, count: 4))
        return packed
    }

    /// Старые версии клали несжатый JSON — он тоже читается.
    static func unseal(_ key: Data, _ sealed: String) throws -> Snapshot {
        guard let plain = Vault.open(key, sealed) else {
            throw AccountError.text("Данные в облаке не расшифровываются. Если пароль меняли на другом устройстве, выйдите и войдите с новым")
        }
        return try parse(plain)
    }

    /// Упакованный снимок без шифра: так хранится общая версия с прошлого раза.
    static func parse(_ plain: Data) throws -> Snapshot {
        var json = plain
        if plain.first != UInt8(ascii: "{") {
            guard plain.count > 6, let inflated = try? (plain.dropFirst(2).dropLast(4) as NSData).decompressed(using: .zlib) as Data,
                  inflated.count <= maxBytes else { throw AccountError.text("Данные в облаке повреждены") }
            json = inflated
        }
        guard let object = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else {
            throw AccountError.text("Данные в облаке повреждены")
        }
        let marks = (object["bookmarks"] as? [[String: Any]] ?? []).compactMap { row -> CloudBookmark? in
            guard let url = row["url"] as? String else { return nil }
            return CloudBookmark(url: url, title: row["title"] as? String ?? "")
        }
        let visits = (object["history"] as? [[String: Any]] ?? []).compactMap { row -> CloudVisit? in
            guard let url = row["url"] as? String else { return nil }
            return CloudVisit(url: url, title: row["title"] as? String ?? "", visits: row["visits"] as? Int ?? 1, last_visit: row["last_visit"] as? Int ?? 0)
        }
        return Snapshot(settings: object["settings"] as? [String: Any] ?? [:], bookmarks: marks, history: visits)
    }

    private static func adler32(_ data: Data) -> UInt32 {
        var a: UInt32 = 1
        var b: UInt32 = 0
        for byte in data {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        return (b << 16) | a
    }
}

/// Слияние трёх версий, как на компьютере: своя, облачная и общая с прошлого раза.
enum Merge {
    struct Result {
        var snapshot: Snapshot
        var dropHistory: [String]
    }

    private static func keep(_ local: Bool, _ remote: Bool, _ base: Bool) -> Bool {
        (local && remote) || (local && !base) || (remote && !base)
    }

    static func merge(_ local: Snapshot, _ remote: Snapshot, base: Snapshot?) -> Result {
        let lists = base ?? Snapshot()
        let (history, drop) = mergeHistory(local.history, remote.history, lists.history)
        return Result(snapshot: Snapshot(settings: mergeSettings(local.settings, remote.settings, base?.settings),
                                         bookmarks: mergeBookmarks(local.bookmarks, remote.bookmarks, lists.bookmarks),
                                         history: history),
                      dropHistory: drop)
    }

    /// Вход в аккаунт, который уже был на другом устройстве: берём облако как есть.
    static func adopt(_ local: Snapshot, _ remote: Snapshot) -> Result {
        let inCloud = Set(remote.history.map(\.url))
        var snapshot = remote
        if remote.settings.isEmpty { snapshot.settings = local.settings }
        return Result(snapshot: snapshot, dropHistory: local.history.map(\.url).filter { !inCloud.contains($0) })
    }

    static func mergeSettings(_ local: [String: Any], _ remote: [String: Any], _ base: [String: Any]?) -> [String: Any] {
        let base = base ?? local
        var merged = remote
        for (key, value) in local {
            let same = base[key].map { NSDictionary(dictionary: ["v": $0]).isEqual(to: ["v": value]) } ?? false
            if !same || remote[key] == nil { merged[key] = value }
        }
        return merged
    }

    static func mergeBookmarks(_ local: [CloudBookmark], _ remote: [CloudBookmark], _ base: [CloudBookmark]) -> [CloudBookmark] {
        let mine = index(local, \.url), theirs = index(remote, \.url), common = index(base, \.url)
        var seen = Set<String>()
        return (remote + local).compactMap { mark in
            guard seen.insert(mark.url).inserted else { return nil }
            let l = mine[mark.url], r = theirs[mark.url], c = common[mark.url]
            guard keep(l != nil, r != nil, c != nil) else { return nil }
            if let l, r != nil, let c, l.title != c.title { return l }
            return r ?? l
        }
    }

    static func mergeHistory(_ local: [CloudVisit], _ remote: [CloudVisit], _ base: [CloudVisit]) -> ([CloudVisit], [String]) {
        let mine = index(local, \.url), theirs = index(remote, \.url), common = index(base, \.url)
        let remoteFull = remote.count >= Snapshot.historyLimit
        let oldestRemote = remote.map(\.last_visit).min() ?? .min
        var drop: [String] = []
        var merged: [CloudVisit] = []
        var seen = Set<String>()
        for entry in remote + local {
            guard seen.insert(entry.url).inserted else { continue }
            let l = mine[entry.url], r = theirs[entry.url], c = common[entry.url]
            if keep(l != nil, r != nil, c != nil) {
                switch (l, r) {
                case let (l?, r?): merged.append(combine(l, r))
                case let (only?, nil), let (nil, only?): merged.append(only)
                default: break
                }
            } else if let l, r == nil, c != nil, !remoteFull || l.last_visit > oldestRemote {
                drop.append(l.url)
            }
        }
        merged.sort { $0.last_visit > $1.last_visit }
        return (Array(merged.prefix(Snapshot.historyLimit)), drop)
    }

    private static func combine(_ a: CloudVisit, _ b: CloudVisit) -> CloudVisit {
        let newer = b.last_visit > a.last_visit ? b : a
        return CloudVisit(url: a.url, title: newer.title.isEmpty ? a.title : newer.title,
                          visits: max(a.visits, b.visits), last_visit: max(a.last_visit, b.last_visit))
    }

    private static func index<T>(_ items: [T], _ key: KeyPath<T, String>) -> [String: T] {
        var out: [String: T] = [:]
        for item in items where out[item[keyPath: key]] == nil { out[item[keyPath: key]] = item }
        return out
    }
}
