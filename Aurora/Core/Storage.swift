import Foundation
import os

let log = Logger(subsystem: "app.aurora.browser", category: "app")

/// Хранит каждое значение отдельным файлом JSON.
struct Storage {
    let folder: URL

    static let standard: Storage = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Storage(folder: base.appendingPathComponent("Aurora", isDirectory: true))
    }()

    func load<Value: Decodable>(_ name: String, default fallback: Value) -> Value {
        let file = path(name)
        guard let data = try? Data(contentsOf: file) else { return fallback }
        do {
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            log.error("файл \(name, privacy: .public) не прочитан: \(error.localizedDescription, privacy: .public)")
            return fallback
        }
    }

    func save<Value: Encodable>(_ name: String, _ value: Value) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: path(name), options: .atomic)
        } catch {
            log.error("файл \(name, privacy: .public) не записан: \(error.localizedDescription, privacy: .public)")
        }
    }

    func path(_ name: String) -> URL { folder.appendingPathComponent(name + ".json") }
}
