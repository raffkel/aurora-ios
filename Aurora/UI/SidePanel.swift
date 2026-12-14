import SwiftUI

/// Панель слева поверх сайта. Сайт под ней остаётся на месте.
struct SidePanel: View {
    @ObservedObject var browser: Browser
    @ObservedObject var side: SideSearch

    @State private var drag: CGFloat = 0
    @State private var online: [String] = []
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var calm

    private static let pause: UInt64 = 180_000_000
    private static let swipe: CGFloat = 70

    var body: some View {
        GeometryReader { area in
            ZStack(alignment: .leading) {
                if side.isOpen {
                    Color.black.opacity(0.45).ignoresSafeArea()
                        .onTapGesture(perform: close)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                    panel
                        .frame(width: min(area.size.width * 0.9, 420))
                        .offset(x: min(drag, 0))
                        .transition(calm ? .opacity : .move(edge: .leading))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .animation(Motion.panel, value: side.isOpen)
        }
        .allowsHitTesting(side.isOpen)
    }

    private var panel: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                title
                field
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            // Тянуть можно за шапку: в самой выдаче листаются разделы.
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 12).onChanged { drag = $0.translation.width }.onEnded(dropped))
            ZStack(alignment: .top) {
                if side.hasResults { WebContainer(webView: side.webView) } else { empty }
                if focused, !online.isEmpty { tips }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.line).frame(width: 1).ignoresSafeArea() }
        .accessibilityAddTraits(.isModal)
        .onAppear { focused = !side.hasResults }
        .task(id: side.text) { await loadTips() }
    }

    private var title: some View {
        HStack {
            Text("Поиск").font(Theme.font(.title3, .heavy)).foregroundColor(Theme.text).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.secondary)
                    .frame(width: 34, height: 34).background(Theme.fillStrong, in: Circle()).frame(width: 44, height: 44)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Закрыть поиск")
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundColor(Theme.accent)
            TextField("Что найти?", text: $side.text)
                .focused($focused)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundColor(Theme.text)
                .onSubmit { side.search(side.text) }
            if !side.text.isEmpty {
                Button {
                    side.text = ""
                    focused = true
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(Theme.tertiary).frame(width: 32, height: 44)
                }
                .accessibilityLabel("Стереть")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(minHeight: 48)
        .background(Theme.fillStrong, in: Capsule())
        .overlay(Capsule().strokeBorder(focused ? Theme.accent.opacity(0.7) : Theme.line))
        .animation(Motion.quick, value: focused)
    }

    private var tips: some View {
        VStack(spacing: 0) {
            ForEach(online, id: \.self) { tip in
                Button { pick(tip) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass").foregroundColor(Theme.tertiary)
                        Text(tip).foregroundColor(Theme.text).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 46)
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(.vertical, 6)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.line))
        .shadow(color: .black.opacity(0.3), radius: 20, y: 10)
        .padding(.horizontal, 12)
        .transition(.opacity)
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 26, weight: .medium)).foregroundColor(Theme.accent)
                .frame(width: 72, height: 72)
                .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.bottom, 12)
            Text("Ищите, не уходя с сайта").font(Theme.font(.headline, .bold)).foregroundColor(Theme.text)
            Text("Выдача останется здесь, даже когда вы откроете ссылку.").font(Theme.font(.subheadline)).foregroundColor(Theme.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
        .padding(.top, 56)
        .arrive(after: 0.12)
    }

    private func pick(_ tip: String) {
        focused = false
        side.search(tip)
    }

    private func close() {
        focused = false
        side.isOpen = false
    }

    private func dropped(_ value: DragGesture.Value) {
        let leaves = value.translation.width < -Self.swipe
        withAnimation(Motion.panel) { drag = 0 }
        if leaves { close() }
    }

    private func loadTips() async {
        online = []
        let query = side.text.trimmingCharacters(in: .whitespaces)
        let allowed = browser.settings.suggestions && browser.active?.isPrivate != true
        guard allowed, focused, !query.isEmpty, Address.url(from: query) == nil else { return }
        try? await Task.sleep(nanoseconds: Self.pause)
        guard !Task.isCancelled else { return }
        let found = await Search.suggestions(query, engine: .aurora)
        guard !Task.isCancelled else { return }
        online = Array(found.filter { $0 != query }.prefix(5))
    }
}
