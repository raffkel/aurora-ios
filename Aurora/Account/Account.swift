import Combine
import SwiftUI
import UIKit

/// Профиль на этом устройстве: имя, «о себе», цвет и аватарка. `updated` решает, чей свежее.
struct LocalProfile: Codable, Equatable {
    var name = ""
    var bio = ""
    var color = 0
    var photo = ""
    var updated = 0

    var card: CloudProfile { CloudProfile(name: name, bio: bio, color: color, photo: photo) }

    static let colors: [UInt32] = [0x5B5BD6, 0x0E7C86, 0x2F7D32, 0xB4540F, 0xC2185B, 0x7B3FB8, 0x1F6FD1, 0x8D6E1F]
    static let maxName = 40
    static let maxBio = 300
    static let maxPhoto = 96 * 1024
    private static let prefixes = ["data:image/jpeg;base64,", "data:image/webp;base64,", "data:image/png;base64,"]

    /// Аватарка из облака попадает в программу: проверяем, что это маленькая картинка.
    static func validPhoto(_ photo: String) -> Bool {
        if photo.isEmpty { return true }
        guard photo.utf8.count <= maxPhoto, let prefix = prefixes.first(where: photo.hasPrefix) else { return false }
        return Data(base64Encoded: String(photo.dropFirst(prefix.count))) != nil
    }

    var image: UIImage? {
        guard let comma = photo.firstIndex(of: ","), let data = Data(base64Encoded: String(photo[photo.index(after: comma)...])) else { return nil }
        return UIImage(data: data)
    }
}

/// Аккаунт Aurora: тот же, что на компьютере и в плеере Lyra.
/// Закладки, история и профиль шифруются паролем и синхронизируются сами.
@MainActor
final class Account: ObservableObject {
    enum State: Equatable { case signedOut, idle, syncing, failed(String) }

    private struct Credentials: Codable {
        var email: String
        var session: CloudSession
        var key: Data
    }

    private struct Status: Codable {
        var email = ""
        var lastSync = 0
        var revision = 0
        /// Первый вход на этом устройстве в аккаунт, где уже есть данные: берём облако как есть.
        var adopt = false
    }

    static let minPassword = 8
    private static let period: UInt64 = 120_000_000_000
    private static let debounce: UInt64 = 4_000_000_000
    private static let attempts = 3
    private static let credentialsName = "credentials"

    @Published private(set) var state: State = .signedOut
    @Published private(set) var email = ""
    @Published private(set) var lastSync = 0
    @Published var profile: LocalProfile { didSet { profileChanged(from: oldValue) } }
    /// Окно входа при запуске: «Позже» прячет его до следующего запуска.
    @Published var asksToSignIn = false

    weak var browser: Browser?
    private let storage: Storage
    private var status: Status
    private var credentials: Credentials?
    private var loop: Task<Void, Never>?
    private var soon: Task<Void, Never>?
    private var running = false
    private var again = false
    /// Растёт при каждом выходе: начатая до него синхронизация ничего не запишет.
    private var generation = 0
    private var failures = 0

    init(storage: Storage = .standard) {
        self.storage = storage
        status = storage.load("account", default: Status())
        profile = storage.load("profile", default: LocalProfile())
        credentials = Keychain.read(Self.credentialsName)
        if let credentials {
            email = credentials.email
            lastSync = status.lastSync
            state = .idle
        } else {
            asksToSignIn = !storage.load("account-offered", default: false)
        }
    }

    var isSignedIn: Bool { credentials != nil }
    var displayName: String { profile.name.isEmpty ? email : profile.name }

    // MARK: Вход и выход

    static func check(_ email: String, _ password: String, create: Bool) -> String? {
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        if parts.count != 2 || parts[0].isEmpty || !parts[1].contains(".") || email.contains(where: \.isWhitespace) {
            return "Проверьте адрес почты"
        }
        if password.isEmpty { return "Введите пароль" }
        if create, password.count < minPassword { return "Пароль должен быть не короче \(minPassword) символов" }
        return nil
    }

    /// `nil` — вошли. Иначе — текст для человека; `confirm` — нужно подтвердить почту.
    func signIn(email raw: String, password: String, create: Bool) async -> (text: String, confirm: Bool)? {
        let email = Vault.normalize(raw)
        if let problem = Self.check(email, password, create: create) { return (problem, false) }
        let keys = await Task.detached(priority: .userInitiated) { Vault.derive(email: email, password: password) }.value
        let session: CloudSession
        do {
            if create {
                guard let made = try await Cloud.signUp(email, keys.signIn) else {
                    return ("Аккаунт создан. Откройте письмо на почте, нажмите ссылку в нём и войдите", true)
                }
                session = made
            } else {
                session = try await Cloud.signIn(email, keys.signIn)
            }
        } catch {
            return ((error as? AccountError ?? .network).message, false)
        }
        let owner: String = storage.load("account-owner", default: "")
        if !owner.isEmpty {
            // На устройстве уже был кто-то: начинаем с данных аккаунта, без чужого.
            browser?.wipeAccountData()
            profile = LocalProfile()
            status = Status(email: email, adopt: true)
        } else {
            // Первый аккаунт на устройстве: всё, что накоплено до него, уходит в аккаунт.
            status = Status(email: email)
            removeBase()
        }
        storage.save("account-owner", email)
        let saved = Credentials(email: email, session: session, key: keys.vault)
        guard Keychain.write(Self.credentialsName, saved) else { return ("Не удалось сохранить вход на этом устройстве", false) }
        credentials = saved
        self.email = email
        asksToSignIn = false
        saveStatus()
        state = .idle
        start()
        return nil
    }

    /// Мгновенно: данные аккаунта пропадают с устройства, сеанс отзывается в фоне.
    func signOut() {
        generation += 1
        loop?.cancel()
        soon?.cancel()
        if let session = credentials?.session { Task.detached { await Cloud.signOut(session) } }
        Keychain.remove(Self.credentialsName)
        credentials = nil
        status = Status()
        saveStatus()
        removeBase()
        email = ""
        lastSync = 0
        profile = LocalProfile()
        browser?.wipeAccountData()
        state = .signedOut
    }

    func later() {
        asksToSignIn = false
        storage.save("account-offered", true)
    }

    // MARK: Синхронизация

    /// Запускает синхронизацию раз в две минуты, пока программа открыта.
    func start() {
        guard credentials != nil else { return }
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sync()
                let failed = self?.failures ?? 0
                // После сбоя пробуем раньше: 30 с, минута, две.
                let wait = failed > 0 ? min(Self.period, UInt64(30_000_000_000) << UInt64(min(failed - 1, 2))) : Self.period
                try? await Task.sleep(nanoseconds: wait)
            }
        }
    }

    func stop() { loop?.cancel() }

    /// Что-то поменялось на устройстве: отправим через несколько секунд одним разом.
    func changed() {
        guard credentials != nil else { return }
        soon?.cancel()
        soon = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.debounce)
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    func sync() async {
        guard credentials != nil else { return }
        if running { again = true; return }
        running = true
        defer { running = false }
        repeat {
            again = false
            await syncOnce()
        } while again
    }

    private func syncOnce() async {
        let started = generation
        state = .syncing
        do {
            try await exchange(started)
            try await exchangeProfile(started)
            guard started == generation else { return }
            failures = 0
            status.lastSync = Int(Date().timeIntervalSince1970)
            lastSync = status.lastSync
            saveStatus()
            state = .idle
        } catch {
            guard started == generation else { return }
            let problem = error as? AccountError ?? .network
            if problem.signedOut {
                signOut()
                browser?.show("Сеанс истёк. Войдите снова")
                return
            }
            failures += 1
            state = .failed(problem.message)
        }
    }

    private func freshSession(_ started: Int) async throws -> CloudSession {
        guard var saved = credentials, started == generation else { throw AccountError.text("Войдите в аккаунт") }
        if saved.session.isFresh { return saved.session }
        let session = try await Cloud.refresh(saved.session)
        guard started == generation else { throw AccountError.text("Войдите в аккаунт") }
        saved.session = session
        credentials = saved
        Keychain.write(Self.credentialsName, saved)
        return session
    }

    private func exchange(_ started: Int) async throws {
        guard let key = credentials?.key, let browser else { return }
        for _ in 0..<Self.attempts {
            let session = try await freshSession(started)
            let row = try await Cloud.load(session)
            let remote = try row.map { try Snapshot.unseal(key, $0.data) } ?? Snapshot()
            guard started == generation else { return }
            let base = loadBase()
            let local = browser.accountSnapshot(remote: remote, base: base)
            let merged = status.adopt ? Merge.adopt(local, remote) : Merge.merge(local, remote, base: base)
            browser.applyAccount(merged, from: local)
            var revision = row?.revision ?? 0
            if row == nil || merged.snapshot != remote {
                let data = try Vault.seal(key, try merged.snapshot.pack())
                let stored: Bool
                if row == nil {
                    stored = try await Cloud.create(session, data)
                } else {
                    stored = try await Cloud.update(session, data, revision: revision)
                }
                if !stored { continue }
                revision += 1
            }
            guard started == generation else { return }
            saveBase(merged.snapshot)
            status.adopt = false
            status.revision = revision
            return
        }
        throw AccountError.text("Данные одновременно меняет другое устройство. Попробую ещё раз позже")
    }

    // MARK: Профиль

    private func profileChanged(from old: LocalProfile) {
        guard profile != old else { return }
        storage.save("profile", profile)
    }

    /// Человек поменял профиль здесь: он становится свежее облачного.
    func editProfile(_ change: (inout LocalProfile) -> Void) {
        var next = profile
        change(&next)
        next.name = String(next.name.prefix(LocalProfile.maxName))
        next.bio = String(next.bio.prefix(LocalProfile.maxBio))
        guard next.card != profile.card else { return }
        next.updated = Int(Date().timeIntervalSince1970)
        profile = next
        changed()
    }

    private func exchangeProfile(_ started: Int) async throws {
        let session = try await freshSession(started)
        let remote: (CloudProfile, Int)?
        do {
            remote = try await Cloud.loadProfile(session)
        } catch let problem as AccountError where problem.missingTable {
            return
        }
        guard started == generation else { return }
        let mine = profile.card
        if let remote {
            let (theirs, at) = remote
            if theirs == mine { return }
            if at > profile.updated {
                guard LocalProfile.validPhoto(theirs.photo) else { return }
                profile = LocalProfile(name: theirs.name, bio: theirs.bio, color: theirs.color % LocalProfile.colors.count, photo: theirs.photo, updated: at)
                return
            }
        } else if mine == .empty {
            return
        }
        let at = try await Cloud.saveProfile(session, mine)
        guard started == generation, profile.card == mine else { return }
        profile.updated = at
    }

    // MARK: Хранение

    private func saveStatus() { storage.save("account", status) }

    private var basePath: URL { storage.folder.appendingPathComponent("account-base.bin") }

    private func loadBase() -> Snapshot? {
        guard let data = try? Data(contentsOf: basePath) else { return nil }
        return try? Snapshot.parse(data)
    }

    private func saveBase(_ snapshot: Snapshot) {
        guard let data = try? snapshot.pack() else { return }
        try? FileManager.default.createDirectory(at: storage.folder, withIntermediateDirectories: true)
        try? data.write(to: basePath, options: [.atomic, .completeFileProtection])
    }

    private func removeBase() { try? FileManager.default.removeItem(at: basePath) }
}

extension Account.State {
    var text: String {
        switch self {
        case .signedOut: return "Вход не выполнен"
        case .syncing: return "Синхронизирую…"
        case .idle: return "Всё синхронизировано"
        case let .failed(text): return text
        }
    }
}
