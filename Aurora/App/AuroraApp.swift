import SwiftUI

@main
struct AuroraApp: App {
    @StateObject private var browser = Browser()
    @Environment(\.scenePhase) private var phase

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
