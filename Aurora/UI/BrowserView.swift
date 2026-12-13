import SwiftUI

enum Panel: String, Identifiable {
    case library, settings
    var id: String { rawValue }
}

struct BrowserView: View {
    @ObservedObject var browser: Browser
    @State private var isEditing = false
    @State private var showsTabs = false
    @State private var panel: Panel?

    var body: some View {
        ZStack {
            Theme.chrome.ignoresSafeArea()
            if let tab = browser.active {
                VStack(spacing: 0) {
                    PageView(browser: browser, tab: tab, search: startEditing).id(tab.id)
                    BottomBar(browser: browser, tab: tab, edit: startEditing, tabs: openTabs, panel: $panel)
                }
                .ignoresSafeArea(.keyboard)
            }
            if showsTabs {
                TabsView(browser: browser) { withAnimation(Motion.panel) { showsTabs = false } }
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    .zIndex(1)
            }
            if isEditing {
                AddressEditor(browser: browser) { withAnimation(Motion.quick) { isEditing = false } }
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .overlay(alignment: .bottom) { ToastView(browser: browser).padding(.bottom, 124).ignoresSafeArea(.keyboard) }
        .sheet(item: $panel) { panel in
            Group {
                switch panel {
                case .library: LibraryView(browser: browser)
                case .settings: SettingsView(browser: browser, blocker: browser.blocker)
                }
            }
            .preferredColorScheme(scheme)
        }
        .preferredColorScheme(scheme)
        .onAppear(perform: openDemoScreen)
        .onOpenURL(perform: receive)
    }

    private func receive(_ link: URL) {
        guard let url = Address.incoming(link) else { return }
        isEditing = false
        showsTabs = false
        panel = nil
        browser.openIncoming(url)
    }

    private var scheme: ColorScheme? {
        switch browser.settings.theme {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    private func startEditing() {
        withAnimation(Motion.quick) { isEditing = true }
    }

    private func openTabs() {
        browser.active?.takeSnapshot()
        withAnimation(Motion.panel) { showsTabs = true }
    }

    /// Снимки экрана для проверки сборки: `-theme light -screen tabs -open https://…`.
    private func openDemoScreen() {
        #if DEBUG
        let launch = UserDefaults.standard
        if let theme = launch.string(forKey: "theme").flatMap(ThemeMode.init) { browser.settings.theme = theme }
        if let url = launch.string(forKey: "open").flatMap({ URL(string: $0) }) { browser.newTab(url) }
        switch launch.string(forKey: "screen") {
        case "tabs": DispatchQueue.main.asyncAfter(deadline: .now() + 6) { openTabs() }
        case "edit": startEditing()
        case "library": panel = .library
        case "settings": panel = .settings
        default: break
        }
        #endif
    }
}

struct ToastView: View {
    @ObservedObject var browser: Browser

    var body: some View {
        ZStack {
            if let toast = browser.toast {
                HStack(spacing: 14) {
                    Text(toast.text).font(.subheadline).foregroundColor(Theme.text).lineLimit(2)
                    if let undo = toast.undo {
                        Button("Вернуть") {
                            undo()
                            browser.hideToast()
                        }
                        .font(.subheadline.weight(.semibold)).foregroundColor(Theme.accent).frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 46)
                .background(Theme.panel, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.line))
                .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                .padding(.horizontal, 20)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .id(toast.id)
            }
        }
        .animation(Motion.panel, value: browser.toast)
        .onChange(of: browser.toast) { toast in
            if let toast { UIAccessibility.post(notification: .announcement, argument: toast.text) }
        }
    }
}
