import SwiftUI

struct TabsView: View {
    @ObservedObject var browser: Browser
    /// Место страницы на экране: из него вылетает и в него возвращается снимок.
    let page: CGRect
    let close: () -> Void

    @State private var frames = CardFrames()
    @State private var flying: UIImage?
    @State private var card: CGRect
    @State private var progress: CGFloat = 0
    @State private var isLeaving = false
    @Environment(\.accessibilityReduceMotion) private var calm

    init(browser: Browser, page: CGRect, shot: UIImage?, close: @escaping () -> Void) {
        self.browser = browser
        self.page = page
        self.close = close
        _flying = State(initialValue: shot)
        _card = State(initialValue: page)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            content.opacity(isLeaving ? 0 : 1).animation(Motion.quick, value: isLeaving)
            GeometryReader { area in
                if let flying {
                    let origin = area.frame(in: .global).origin
                    Flight(
                        image: flying, path: FlightPath(page: page.offsetBy(dx: -origin.x, dy: -origin.y), card: card.offsetBy(dx: -origin.x, dy: -origin.y)),
                        progress: progress)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .allowsHitTesting(!isLeaving)
        .accessibilityAddTraits(.isModal)
        .onAppear(perform: land)
        #if DEBUG
        .onAppear {
            guard UserDefaults.standard.string(forKey: "screen") == "tour" else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { finish() }
        }
        #endif
    }

    private var content: some View {
        VStack(spacing: 0) {
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: TabCard.minWidth), spacing: 14)], spacing: 14) {
                        ForEach(browser.tabs) { tab in
                            TabCard(browser: browser, tab: tab, isActive: tab.id == browser.activeID, open: { pick(tab) })
                                .transition(calm ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                    .padding(16)
                    .animation(Motion.panel, value: browser.tabs.map(\.id))
                }
                .onAppear { scroller.scrollTo(browser.activeID, anchor: .center) }
                .onPreferenceChange(CardFramesKey.self) { [frames] in frames.all = $0 }
            }
            footer
        }
    }

    /// Страница опускается в свою карточку. Сетке нужен кадр, чтобы узнать её место.
    private func land() {
        guard flying != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            guard !isLeaving else { return }
            guard let place = frames.all[browser.activeID] else {
                flying = nil
                return
            }
            card = place
            withAnimation(Motion.zoom) { progress = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + Motion.zoomTime + 0.05) { if !isLeaving { flying = nil } }
        }
    }

    /// Карточка разворачивается в страницу.
    private func pick(_ tab: Tab) {
        let image = tab.snapshot
        browser.select(tab)
        guard !calm, let image, let place = frames.all[tab.id] else { return close() }
        isLeaving = true
        card = place
        flying = image
        progress = 1
        DispatchQueue.main.async {
            withAnimation(Motion.zoom) { progress = 0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + Motion.zoomTime, execute: close)
        }
    }

    private func finish() {
        if let tab = browser.active { pick(tab) } else { close() }
    }

    private var footer: some View {
        HStack {
            Menu {
                Button(role: .destructive, action: browser.closeAll) { Label("Закрыть все вкладки", systemImage: "xmark") }
                Button {
                    browser.newTab(isPrivate: true)
                    close()
                } label: { Label("Приватная вкладка", systemImage: "eyeglasses") }
            } label: {
                Image(systemName: "ellipsis").foregroundColor(Theme.text).frame(width: 64, height: 50)
            }
            .menuIndicator(.hidden)
            .accessibilityLabel("Действия с вкладками")
            Spacer()
            Button {
                browser.newTab()
                close()
            } label: {
                Image(systemName: "plus").font(.system(size: 22, weight: .semibold)).foregroundColor(.white)
                    .frame(width: 54, height: 46).background(Theme.button, in: Capsule())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Новая вкладка")
            Spacer()
            Button("Готово", action: finish).font(Theme.font(.body, .semibold)).foregroundColor(Theme.accent).frame(width: 64, height: 50)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Theme.chrome.ignoresSafeArea())
    }
}

private struct TabCard: View {
    @ObservedObject var browser: Browser
    @ObservedObject var tab: Tab
    let isActive: Bool
    let open: () -> Void

    // Карточка повторяет форму экрана: на айфоне она высокая, на Mac широкая.
    #if targetEnvironment(macCatalyst)
    static let minWidth: CGFloat = 240
    private static let previewHeight: CGFloat = 165
    #else
    static let minWidth: CGFloat = 150
    private static let previewHeight: CGFloat = 190
    #endif
    private static let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    var body: some View {
        Button(action: open) {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    if tab.isPrivate { Image(systemName: "eyeglasses").font(Theme.font(.caption)).foregroundColor(Theme.accent) }
                    Text(tab.displayTitle).font(Theme.font(.footnote, .semibold)).foregroundColor(Theme.text).lineLimit(1)
                    Spacer(minLength: 30)
                }
                .padding(.leading, 12)
                .frame(height: 40)
                preview
            }
            .background(Theme.panel)
            .clipShape(Self.shape)
            .overlay(Self.shape.strokeBorder(isActive ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.line), lineWidth: isActive ? 2 : 1))
        }
        .buttonStyle(PressStyle())
        .overlay(alignment: .topTrailing) { closeButton }
        .accessibilityElement(children: .contain)
    }

    private var closeButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            browser.close(tab)
        } label: {
            Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.secondary).frame(width: 42, height: 40)
        }
        .accessibilityLabel("Закрыть вкладку «\(tab.displayTitle)»")
    }

    private var preview: some View {
        Color.clear
            .frame(height: Self.previewHeight)
            .overlay(alignment: .top) {
                if let image = tab.snapshot {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if tab.search != nil {
                    Image(systemName: "magnifyingglass").font(.system(size: 34, weight: .medium)).foregroundColor(Theme.accent).frame(height: Self.previewHeight)
                } else if let url = tab.url {
                    SiteBadge(host: Address.host(url), size: 56).frame(height: Self.previewHeight)
                } else {
                    Wave(size: 44).frame(height: Self.previewHeight)
                }
            }
            .clipped()
            .background(GeometryReader { area in Color.clear.preference(key: CardFramesKey.self, value: [tab.id: area.frame(in: .global)]) })
            .accessibilityHidden(true)
    }
}
