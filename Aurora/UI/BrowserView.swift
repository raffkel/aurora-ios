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
    /// Первый запуск или включено в настройках. При снимках экранов — только по просьбе.
    @State private var showsSplash = BrowserView.isDemo ? UserDefaults.standard.string(forKey: "screen") == "splash" : !UserDefaults.standard.bool(forKey: BrowserView.splashKey)
    static let splashKey = "splash-shown"
    /// Запуск для снимков и тестов: тема передаётся параметром.
    static var isDemo: Bool { UserDefaults.standard.string(forKey: "theme") != nil }
    @State private var pageFrame = CGRect.zero
    @State private var shot: UIImage?
    /// Край, с которого въезжает соседняя вкладка. `nil` — вкладка меняется сразу.
    @State private var entry: Edge?
    /// Снимок уходящей страницы. Сам движок вместе с ней не едет: он пропадает с экрана сразу.
    @State private var leaving: UIImage?
    @State private var hasLeft = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            Theme.chrome.ignoresSafeArea()
            if let tab = browser.active {
                VStack(spacing: 0) {
                    ZStack {
                        PageView(browser: browser, tab: tab, search: startEditing)
                            .environment(\.isSettled, entry != nil || tab.snapshot != nil)
                            .id(tab.id)
                            .transition(turn)
                        if let leaving {
                            Image(uiImage: leaving).resizable()
                                .offset(x: hasLeft ? (entry == .trailing ? -pageFrame.width : pageFrame.width) : 0)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                                .zIndex(1)
                        }
                    }
                    .clipped()
                    .background(pageMeter)
                    BottomBar(browser: browser, tab: tab, edit: startEditing, tabs: openTabs, step: step, panel: $panel)
                }
                .ignoresSafeArea(.keyboard)
            }
            SidePanel(browser: browser, side: browser.side).zIndex(1)
            if showsTabs {
                TabsView(browser: browser, page: pageFrame, shot: shot) { withAnimation(Motion.quick) { showsTabs = false } }
                    .compositingGroup()
                    .transition(.opacity)
                    .zIndex(2)
            }
            if isEditing {
                AddressEditor(browser: browser) { withAnimation(Motion.quick) { isEditing = false } }
                    .transition(.opacity)
                    .zIndex(3)
            }
            if !showsSplash, !Self.isDemo || UserDefaults.standard.string(forKey: "screen") == "welcome" {
                AccountGate(account: browser.account).zIndex(4)
            }
            if showsSplash {
                SplashView {
                    showsSplash = false
                    UserDefaults.standard.set(true, forKey: Self.splashKey)
                }
                .zIndex(5)
            }
        }
        .overlay(alignment: .bottom) { ToastView(browser: browser).padding(.bottom, 124).ignoresSafeArea(.keyboard) }
        .overlay(alignment: .bottom) { DownloadCardView(browser: browser).padding(.bottom, 116).ignoresSafeArea(.keyboard) }
        .sheet(item: browser.gallery == nil ? $browser.preview : .constant(nil)) { FilePreview(file: $0.url).ignoresSafeArea() }
        .fullScreenCover(item: $browser.gallery) { ImageViewer(browser: browser, gallery: $0) }
        .sheet(item: $panel) { panel in
            Group {
                switch panel {
                case .library: LibraryView(browser: browser)
                case .settings: SettingsView(browser: browser, blocker: browser.blocker)
                }
            }
            .environment(\.font, Theme.font(.body))
            .preferredColorScheme(scheme)
        }
        .environment(\.font, Theme.font(.body))
        .preferredColorScheme(scheme)
        .onAppear {
            if browser.settings.splash, !Self.isDemo { showsSplash = true }
            openDemoScreen()
        }
        .onChange(of: entry, perform: turnPage)
        .onOpenURL(perform: receive)
        .onReceive(browser.editRequests) { startEditing() }
    }

    private func receive(_ link: URL) {
        guard let url = Address.incoming(link) else { return }
        isEditing = false
        showsTabs = false
        panel = nil
        browser.side.isOpen = false
        browser.openIncoming(url)
    }

    private var scheme: ColorScheme? { browser.settings.theme.scheme }

    private func startEditing() {
        withAnimation(Motion.quick) { isEditing = true }
    }

    private func openTabs() {
        let image = ScreenShot.take(pageFrame)
        if let image, let small = ScreenShot.small(image) { browser.active?.snapshot = small }
        shot = calm ? nil : image
        withAnimation(Motion.quick) { showsTabs = true }
    }

    private var pageMeter: some View {
        GeometryReader { area in
            Color.clear
                .onAppear { pageFrame = area.frame(in: .global) }
                .onChange(of: area.frame(in: .global)) { pageFrame = $0 }
        }
    }

    private var turn: AnyTransition {
        guard let entry else { return .identity }
        if calm { return .opacity }
        return .asymmetric(insertion: .move(edge: entry), removal: .identity)
    }

    private func step(_ offset: Int) {
        guard entry == nil, browser.neighbour(offset) != nil else { return }
        entry = offset > 0 ? .trailing : .leading
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// Вызывается, когда сторона уже на экране: иначе уходящая страница о ней не узнает и просто исчезнет.
    private func turnPage(_ edge: Edge?) {
        guard let edge else { return }
        if !calm { leaving = ScreenShot.take(pageFrame) }
        DispatchQueue.main.async {
            withAnimation(Motion.zoom) {
                browser.step(edge == .trailing ? 1 : -1)
                hasLeft = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Motion.zoomTime + 0.2) {
                entry = nil
                leaving = nil
                hasLeft = false
            }
        }
    }

    /// Снимки экрана для проверки сборки: `-theme light -screen tabs -open https://…`.
    private func openDemoScreen() {
        #if DEBUG
        let launch = UserDefaults.standard
        if let theme = launch.string(forKey: "theme").flatMap(ThemeMode.init) { browser.settings.theme = theme }
        if let url = launch.string(forKey: "open").flatMap({ URL(string: $0) }) { browser.newTab(url) }
        switch launch.string(forKey: "screen") {
        case "tabs": DispatchQueue.main.asyncAfter(deadline: .now() + 6) { openTabs() }
        case "tour":
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { openTabs() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { step(-1) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 17) { startEditing() }
        case "gallery":
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                if let query = SearchQuery(browser.active?.url) { browser.showImages(SearchHandler.shared.images(for: query), at: 0) }
            }
        case "new": browser.newTab()
        case "edit": startEditing()
        case "side":
            browser.side.isOpen = true
            browser.side.search("космос")
        case "library": panel = .library
        case "settings": panel = .settings
        default: break
        }
        #endif
    }
}

/// Окно входа при первом запуске, пока человек не вошёл или не нажал «Позже».
private struct AccountGate: View {
    @ObservedObject var account: Account

    var body: some View {
        if account.asksToSignIn, !account.isSignedIn {
            WelcomeView(account: account).transition(.opacity)
        }
    }
}

struct ToastView: View {
    @ObservedObject var browser: Browser
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            if let toast = browser.toast {
                HStack(spacing: 14) {
                    Text(toast.text).font(Theme.font(.subheadline)).foregroundColor(Theme.text).lineLimit(2)
                    if let undo = toast.undo {
                        Button("Вернуть") {
                            undo()
                            browser.hideToast()
                        }
                        .font(Theme.font(.subheadline, .semibold)).foregroundColor(Theme.accent).frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 46)
                .background(Theme.panel, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.line))
                .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                .padding(.horizontal, 20)
                .transition(calm ? .opacity : .opacity.combined(with: .offset(y: 24)))
                .id(toast.id)
            }
        }
        .animation(Motion.panel, value: browser.toast)
        .onChange(of: browser.toast) { toast in
            if let toast { UIAccessibility.post(notification: .announcement, argument: toast.text) }
        }
    }
}
