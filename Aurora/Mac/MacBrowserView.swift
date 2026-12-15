#if targetEnvironment(macCatalyst)
import SwiftUI

/// Что открыто в окне. Отдельно от вида, чтобы сюда дотягивались меню и клавиши.
@MainActor
final class MacWindow: ObservableObject {
    @Published var showsTabs = false
    @Published var panel: Panel?
    var pageFrame = CGRect.zero
    private(set) var shot: UIImage?

    func openTabs(_ browser: Browser) {
        guard !showsTabs else { return closeTabs() }
        let image = ScreenShot.take(pageFrame)
        if let image, let small = ScreenShot.small(image) { browser.active?.snapshot = small }
        shot = UIAccessibility.isReduceMotionEnabled ? nil : image
        withAnimation(Motion.quick) { showsTabs = true }
    }

    func closeTabs() { withAnimation(Motion.quick) { showsTabs = false } }
}

/// Окно Aurora на Mac: вкладки и адрес сверху, страница под ними.
struct MacBrowserView: View {
    @ObservedObject var browser: Browser
    @ObservedObject var window: MacWindow
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 0) {
            MacTabStrip(browser: browser)
            if let tab = browser.active {
                MacToolbar(browser: browser, tab: tab, window: window, text: $text, typing: $typing, go: go).id(tab.id).zIndex(1)
                page(tab)
            }
        }
        .background(Theme.chrome)
        .ignoresSafeArea()
        .overlay(alignment: .bottom) { ToastView(browser: browser).padding(.bottom, 28) }
        .overlay(alignment: .bottomTrailing) { DownloadCardView(browser: browser).frame(maxWidth: 420).padding([.bottom, .trailing], 20) }
        .sheet(item: browser.gallery == nil ? $browser.preview : .constant(nil)) { FilePreview(file: $0.url).ignoresSafeArea() }
        .fullScreenCover(item: $browser.gallery) { ImageViewer(browser: browser, gallery: $0) }
        .sheet(item: $window.panel) { sheet($0) }
        .modifier(MacControls(scheme: browser.settings.theme.scheme))
        .onAppear {
            MacSystem.prepareWindow()
            MacDemo.run(browser, window)
        }
        .onOpenURL { if let url = Address.external($0) { browser.openIncoming(url) } }
        .onReceive(browser.editRequests) { typing = true }
        .onChange(of: browser.activeID) { _ in
            typing = false
            // Открыли пустую вкладку — можно сразу печатать. Поле адреса у неё своё, оно появится на следующем шаге.
            if browser.active?.url == nil { DispatchQueue.main.async { typing = browser.active?.url == nil } }
        }
    }

    private func page(_ tab: Tab) -> some View {
        ZStack(alignment: .top) {
            PageView(browser: browser, tab: tab, search: { typing = true })
                .environment(\.isSettled, tab.snapshot != nil)
                .id(tab.id)
                .background(pageMeter)
            SidePanel(browser: browser, side: browser.side)
            if window.showsTabs {
                TabsView(browser: browser, page: window.pageFrame, shot: window.shot, close: window.closeTabs)
                    .compositingGroup()
                    .transition(.opacity)
            }
            if typing, !text.isEmpty || tab.url != nil { suggestions }
        }
        .clipped()
    }

    private var suggestions: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.18).onTapGesture { typing = false }.accessibilityHidden(true)
            ScrollView { AddressSuggestions(browser: browser, text: text, open: open).padding(.vertical, 8) }
                .frame(maxWidth: MacToolbar.addressWidth, maxHeight: 440)
                .fixedSize(horizontal: false, vertical: true)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line))
                .shadow(color: .black.opacity(0.35), radius: 26, y: 14)
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .arrive()
        }
    }

    private var pageMeter: some View {
        GeometryReader { area in
            Color.clear
                .onAppear { window.pageFrame = area.frame(in: .global) }
                .onChange(of: area.frame(in: .global)) { window.pageFrame = $0 }
        }
    }

    private func sheet(_ panel: Panel) -> some View {
        Group {
            switch panel {
            case .library: LibraryView(browser: browser)
            case .settings: SettingsView(browser: browser, blocker: browser.blocker)
            }
        }
        .modifier(MacControls(scheme: browser.settings.theme.scheme))
        .frame(minWidth: 520, minHeight: 600)
    }

    private func go() {
        if let url = Address.resolve(text, engine: browser.settings.engine) { open(url) }
    }

    private func open(_ url: URL) {
        typing = false
        browser.open(url)
    }
}

/// Системные кнопки и переключатели Mac выглядят по-своему; здесь они такие же, как во всей программе.
struct MacControls: ViewModifier {
    let scheme: ColorScheme?

    func body(content: Content) -> some View {
        content
            .buttonStyle(.borderless)
            .toggleStyle(.switch)
            .tint(Theme.accent)
            .environment(\.font, Theme.font(.body))
            .preferredColorScheme(scheme)
    }
}
#endif
