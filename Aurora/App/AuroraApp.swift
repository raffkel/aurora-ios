import SwiftUI

@main
struct AuroraApp: App {
    @StateObject private var browser = Browser()
    @Environment(\.scenePhase) private var phase
    #if targetEnvironment(macCatalyst)
    @StateObject private var window = MacWindow()
    @UIApplicationDelegateAdaptor(MacDelegate.self) private var delegate
    #endif

    init() {
        // Заголовки окон рисует UIKit, и шрифт программы до них сам не доходит.
        if let font = UIFont(name: Theme.face(.bold), size: 17) {
            UINavigationBar.appearance().titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: font)]
        }
        if let font = UIFont(name: Theme.face(.medium), size: 13) {
            UISegmentedControl.appearance().setTitleTextAttributes([.font: font], for: .normal)
        }
    }

    private var root: some View {
        #if targetEnvironment(macCatalyst)
        MacBrowserView(browser: browser, window: window)
        #else
        BrowserView(browser: browser)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            root
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in browser.freeMemory() }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in browser.saveAll() }
        }
        #if targetEnvironment(macCatalyst)
        .commands { MacCommands(browser: browser, window: window) }
        #endif
        .onChange(of: phase) { phase in
            if phase == .background { browser.saveAll() }
            // Вернулись в программу: заодно забираем то, что поменяли на компьютере.
            if phase == .active { browser.account.start() }
        }
    }
}
