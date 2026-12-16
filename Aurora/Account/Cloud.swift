import Foundation

/// Сеанс аккаунта в Supabase. Токены лежат только в связке ключей.
struct CloudSession: Codable, Equatable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Int
    var userID: String

    private static let margin = 60
    var isFresh: Bool { expiresAt - Self.margin > Int(Date().timeIntervalSince1970) }
}

/// Общий с плеером Lyra и Aurora для Windows профиль: имя, «о себе», цвет и аватарка.
struct CloudProfile: Codable, Equatable {
    var name = ""
    var bio = ""
    var color = 0
    var photo = ""

    static let empty = CloudProfile()
}

struct VaultRow: Decodable {
    var data: String
    var revision: Int
}

/// Тот же сервер аккаунтов, что у Aurora для Windows и плеера Lyra.
enum Cloud {
    private static let base = "https://yzosnmjbtbvzhwhysfuz.supabase.co"
    /// Публичный ключ: доступ к данным даёт только вход, его защищает RLS.
    private static let publishableKey = "sb_publishable_YmxElD-0pqlivrlJY4UOzw_pRRtCIO0"
    private static let pauses: [UInt64] = [700_000_000, 3_000_000_000]
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    // MARK: Вход

    /// `nil` — аккаунт создан, но сначала нужно подтвердить почту.
    static func signUp(_ email: String, _ password: String) async throws -> CloudSession? {
        let body = try await call("POST", "/auth/v1/signup", json: ["email": email, "password": password])
        return parseSession(body)
    }

    static func signIn(_ email: String, _ password: String) async throws -> CloudSession {
        let body = try await call("POST", "/auth/v1/token?grant_type=password", json: ["email": email, "password": password])
        guard let session = parseSession(body) else { throw AccountError.rejected(status: 200, code: "no_session") }
        return session
    }

    static func refresh(_ old: CloudSession) async throws -> CloudSession {
        let body = try await call("POST", "/auth/v1/token?grant_type=refresh_token", json: ["refresh_token": old.refreshToken])
        guard let session = parseSession(body) else { throw AccountError.rejected(status: 200, code: "no_session") }
        return session
    }

    /// Закрывает только этот сеанс: на других устройствах вход остаётся.
    static func signOut(_ session: CloudSession) async {
        _ = try? await call("POST", "/auth/v1/logout?scope=local", token: session.accessToken, json: [:])
    }

    // MARK: Хранилище

    static func load(_ session: CloudSession) async throws -> VaultRow? {
        let body = try await call("GET", "/rest/v1/vault?select=data,revision&user_id=eq.\(session.userID)", token: session.accessToken)
        guard let rows = try? JSONDecoder().decode([VaultRow].self, from: body) else { throw AccountError.rejected(status: 200, code: "bad_body") }
        return rows.first
    }

    /// `false` — строку уже создал другой компьютер.
    static func create(_ session: CloudSession, _ data: String) async throws -> Bool {
        do {
            _ = try await call("POST", "/rest/v1/vault", token: session.accessToken,
                               json: ["user_id": session.userID, "data": data, "revision": 1], prefer: "return=minimal")
            return true
        } catch AccountError.rejected(status: 409, _) {
            return false
        }
    }

    /// `false` — за это время данные поменял кто-то ещё.
    static func update(_ session: CloudSession, _ data: String, revision: Int) async throws -> Bool {
        let body = try await call("PATCH", "/rest/v1/vault?user_id=eq.\(session.userID)&revision=eq.\(revision)", token: session.accessToken,
                                  json: ["data": data, "revision": revision + 1, "updated_at": "now"], prefer: "return=representation")
        let rows = (try? JSONSerialization.jsonObject(with: body)) as? [Any]
        return !(rows ?? []).isEmpty
    }

    // MARK: Профиль

    static func loadProfile(_ session: CloudSession) async throws -> (CloudProfile, Int)? {
        let body = try await call("GET", "/rest/v1/profiles?select=name,bio,color,photo,updated_at&user_id=eq.\(session.userID)", token: session.accessToken)
        return parseProfile(body)
    }

    static func saveProfile(_ session: CloudSession, _ profile: CloudProfile) async throws -> Int {
        let fields: [String: Any] = ["user_id": session.userID, "name": profile.name, "bio": profile.bio, "color": profile.color, "photo": profile.photo]
        let body = try await call("POST", "/rest/v1/profiles?on_conflict=user_id&select=name,bio,color,photo,updated_at", token: session.accessToken,
                                  json: fields, prefer: "resolution=merge-duplicates,return=representation")
        return parseProfile(body)?.1 ?? Int(Date().timeIntervalSince1970)
    }

    private static func parseProfile(_ body: Data) -> (CloudProfile, Int)? {
        guard let rows = (try? JSONSerialization.jsonObject(with: body)) as? [[String: Any]], let row = rows.first else { return nil }
        let profile = CloudProfile(name: row["name"] as? String ?? "", bio: row["bio"] as? String ?? "",
                                   color: row["color"] as? Int ?? 0, photo: row["photo"] as? String ?? "")
        return (profile, time(row["updated_at"] as? String ?? ""))
    }

    /// Время из Postgres: `2026-01-02T03:04:05.123456+00:00`.
    static func time(_ text: String) -> Int {
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        // Микросекунды ISO8601DateFormatter не читает: оставляем три знака.
        let trimmed = text.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        let date = fractional.date(from: trimmed) ?? plain.date(from: trimmed)
        return Int(date?.timeIntervalSince1970 ?? 0)
    }

    // MARK: Запрос

    private static func parseSession(_ body: Data) -> CloudSession? {
        guard let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let access = json["access_token"] as? String, let refresh = json["refresh_token"] as? String,
              let user = (json["user"] as? [String: Any])?["id"] as? String else { return nil }
        let expires = json["expires_at"] as? Int ?? Int(Date().timeIntervalSince1970) + (json["expires_in"] as? Int ?? 3600)
        return CloudSession(accessToken: access, refreshToken: refresh, expiresAt: expires, userID: user)
    }

    private static func call(_ method: String, _ path: String, token: String? = nil, json: [String: Any]? = nil, prefer: String? = nil) async throws -> Data {
        guard let url = URL(string: base + path) else { throw AccountError.network }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(publishableKey, forHTTPHeaderField: "apikey")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let json {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: json)
        }
        var waits = pauses.makeIterator()
        while true {
            do {
                return try await once(request)
            } catch AccountError.network {
                guard let pause = waits.next() else { throw AccountError.network }
                try? await Task.sleep(nanoseconds: pause)
            }
        }
    }

    private static func once(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw AccountError.network
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw AccountError.rejected(status: status, code: errorCode(data)) }
        return data
    }

    private static func errorCode(_ body: Data) -> String {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        return ["error_code", "error", "code"].lazy.compactMap { json[$0] as? String }.first ?? ""
    }
}
