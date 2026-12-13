import Foundation

/// Почему сайт не открылся — словами, понятными человеку.
enum PageProblem: Equatable {
    case offline, notFound, timeout, refused, insecure, broken

    /// `nil` — это не ошибка: переход отменили или он стал загрузкой файла.
    init?(_ error: Error) {
        let error = error as NSError
        guard error.domain == NSURLErrorDomain else { return nil }
        switch error.code {
        case NSURLErrorCancelled: return nil
        case NSURLErrorNotConnectedToInternet, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff: self = .offline
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed: self = .notFound
        case NSURLErrorTimedOut: self = .timeout
        case NSURLErrorCannotConnectToHost, NSURLErrorNetworkConnectionLost: self = .refused
        case NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasUnknownRoot,
             NSURLErrorServerCertificateNotYetValid, NSURLErrorSecureConnectionFailed: self = .insecure
        default: self = .broken
        }
    }

    var title: String {
        switch self {
        case .offline: return "Нет интернета"
        case .notFound: return "Такого сайта нет"
        case .timeout: return "Сайт не отвечает"
        case .refused: return "Не удалось подключиться"
        case .insecure: return "Соединение небезопасно"
        case .broken: return "Страница не открылась"
        }
    }

    var advice: String {
        switch self {
        case .offline: return "Проверьте Wi‑Fi или мобильный интернет и попробуйте снова."
        case .notFound: return "Проверьте, нет ли в адресе опечатки."
        case .timeout: return "Сервер слишком долго молчит. Попробуйте чуть позже."
        case .refused: return "Сервер не принял соединение или оно оборвалось."
        case .insecure: return "Сайт не смог подтвердить, что он настоящий, поэтому Aurora его не открыла."
        case .broken: return "Сайт ответил чем-то непонятным. Попробуйте обновить страницу."
        }
    }
}
