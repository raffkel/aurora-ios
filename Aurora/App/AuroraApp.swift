import SwiftUI

@main
struct AuroraApp: App {
    @StateObject private var browser = Browser()
    @Environment(\.scenePhase) private var phase

    init() {
        // Заголовки окон рисует UIKit, и шрифт программы до них сам не доходит.
        if let font = UIFont(name: Theme.face(.bold), size: 17) {
            UINavigationBar.appearance().titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: font)]
        }
        if let font = UIFont(name: Theme.face(.medium), size: 13) {
            UISegmentedControl.appearance().setTitleTextAttributes([.font: font], for: .normal)
        }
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
