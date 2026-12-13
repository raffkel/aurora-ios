import Foundation

/// Вся работа — в скриптах папки Web. Класс нужен системе, чтобы загрузить расширение.
final class LinkHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        context.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
