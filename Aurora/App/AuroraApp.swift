import SwiftUI

@main
struct AuroraApp: App {
    @StateObject private var browser = Browser()
    @Environment(\.scenePhase) private var phase

    init() {
        // Заголовки окон рисует UIKit, и шрифт программы до них сам не доходит.
        guard let font = UIFont(name: "Inter-SemiBold", size: 17) else { return }
        UINavigationBar.appearance().titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: font)]
    }

    var body: some Scene {
        WindowGroup {
            BrowserView(browser: browser)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in browser.freeMemory() }
        }
        .onChange(of: phase) { phase in
            if phase == .background { browser.saveAll() }
        }
    }
}
