#if targetEnvironment(macCatalyst)
import UIKit

/// Экраны для проверки сборки: `-clean YES -theme light -screen tabs -open https://… -shot /tmp/a.png`.
@MainActor
enum MacDemo {
    static func run(_ browser: Browser, _ window: MacWindow) {
        #if DEBUG
        let launch = UserDefaults.standard
        if launch.bool(forKey: "clean") { browser.closeAll() }
        if let theme = launch.string(forKey: "theme").flatMap(ThemeMode.init) { browser.settings.theme = theme }
        if let url = launch.string(forKey: "open").flatMap({ URL(string: $0) }) { browser.newTab(url) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { show(launch.string(forKey: "screen"), browser, window) }
        guard let path = launch.string(forKey: "shot") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { save(path) }
        #endif
    }

    #if DEBUG
    private static func show(_ screen: String?, _ browser: Browser, _ window: MacWindow) {
        switch screen {
        case "type": browser.editRequests.send()
        case "side":
            browser.side.isOpen = true
            browser.side.search("космос")
        case "library": window.panel = .library
        case "settings": window.panel = .settings
        case "default": MacSystem.becomeDefaultBrowser { print("по умолчанию: \($0)") }
        case "tabs": window.openTabs(browser)
        default: break
        }
    }

    private static func save(_ path: String) {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let bounds = windows.first?.bounds, let data = ScreenShot.take(bounds)?.pngData() else { return print("нет снимка") }
        do { try data.write(to: URL(fileURLWithPath: path)) } catch { print("снимок не записан: \(error)") }
    }
    #endif
}
#endif
