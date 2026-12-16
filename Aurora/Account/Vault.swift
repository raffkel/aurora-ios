import CommonCrypto
import CryptoKit
import Foundation

/// Шифрование облачного хранилища, как в Aurora для Windows: сервер видит только шифротекст.
///
/// Из пароля получается главный ключ, а из него — два независимых: пароль для входа
/// в Supabase и ключ шифрования. Сервер знает только первый и не может вывести второй.
enum Vault {
    /// Рекомендация OWASP для PBKDF2-HMAC-SHA256. Должно совпадать с компьютером.
    private static let iterations: UInt32 = 600_000
    private static let format = "v1."
    private static let nonceLength = 12
    private static let purpose = Data("aurora-vault-v1".utf8)

    struct Keys {
        /// Пароль для Supabase: 64 шестнадцатеричных знака.
        let signIn: String
        let vault: Data
    }

    /// Адрес почты в одном виде: от него зависит соль, а значит и ключи.
    static func normalize(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Медленно: сотни миллисекунд. Вызывать вне главного потока.
    static func derive(email: String, password: String) -> Keys {
        let salt = Array("aurora:\(normalize(email))".utf8)
        let secret = Array(password.utf8)
        var master = [UInt8](repeating: 0, count: 32)
        secret.withUnsafeBufferPointer { pass in
            pass.baseAddress!.withMemoryRebound(to: CChar.self, capacity: max(secret.count, 1)) { chars in
                _ = CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2), chars, secret.count,
                    salt, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations,
                    &master, master.count)
            }
        }
        let key = SymmetricKey(data: master)
        return Keys(signIn: hex(label(key, "aurora sign-in")), vault: label(key, "aurora vault key"))
    }

    private static func label(_ master: SymmetricKey, _ purpose: String) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data(purpose.utf8), using: master))
    }

    private static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

    static func seal(_ key: Data, _ plain: Data) throws -> String {
        let box = try AES.GCM.seal(plain, using: SymmetricKey(data: key), authenticating: purpose)
        guard let packed = box.combined else { throw AccountError.text("Данные не зашифровались") }
        return format + packed.base64EncodedString()
    }

    /// `nil` — другой ключ (сменили пароль) или испорченные данные.
    static func open(_ key: Data, _ sealed: String) -> Data? {
        guard sealed.hasPrefix(format), let packed = Data(base64Encoded: String(sealed.dropFirst(format.count))),
              packed.count > nonceLength,
              let box = try? AES.GCM.SealedBox(combined: packed) else { return nil }
        return try? AES.GCM.open(box, using: SymmetricKey(data: key), authenticating: purpose)
    }
}

/// Ошибка аккаунта с готовым текстом для человека.
enum AccountError: Error, Equatable {
    case network
    case rejected(status: Int, code: String)
    case text(String)

    var signedOut: Bool {
        guard case let .rejected(status, code) = self else { return false }
        return status == 401 || ["refresh_token_not_found", "refresh_token_already_used", "session_not_found",
                                 "session_expired", "bad_jwt", "user_not_found", "invalid_grant"].contains(code)
    }

    var missingTable: Bool {
        if case let .rejected(_, code) = self { return code == "PGRST205" || code == "42P01" }
        return false
    }

    var message: String {
        switch self {
        case .network: return "Нет связи с сервером аккаунтов. Проверьте интернет"
        case let .text(text): return text
        case let .rejected(status, code):
            switch code {
            case "invalid_credentials", "invalid_grant": return "Неверная почта или пароль"
            case "email_not_confirmed": return "Почта не подтверждена. Откройте письмо и нажмите ссылку в нём, потом войдите"
            case "user_already_exists", "email_exists": return "Аккаунт с этой почтой уже есть. Войдите в него"
            case "over_email_send_rate_limit": return "Сервер сейчас не может отправить письмо. Попробуйте через час"
            case "over_request_rate_limit": return "Слишком много попыток. Подождите минуту"
            case "email_address_invalid", "validation_failed": return "Проверьте адрес почты"
            case "weak_password": return "Пароль слишком простой. Возьмите длиннее"
            case "signup_disabled", "email_provider_disabled": return "Регистрация на сервере выключена"
            default:
                if signedOut { return "Сеанс истёк. Войдите снова" }
                if status == 429 { return "Слишком много попыток. Подождите минуту" }
                if status >= 500 { return "Сервер аккаунтов не отвечает. Попробую позже" }
                return "Сервер ответил ошибкой \(status)"
            }
        }
    }
}
