import SwiftUI

/// Нижняя панель: адрес и кнопки под большим пальцем.
struct BottomBar: View {
    @ObservedObject var browser: Browser
    @ObservedObject var tab: Tab
    let edit: () -> Void
    let tabs: () -> Void
    let step: (Int) -> Void
    @Binding var panel: Panel?

    @State private var drag: CGFloat = 0
    @State private var bursts = 0
    @Environment(\.accessibilityReduceMotion) private var calm
    private static let swipe: CGFloat = 60

    var body: some View {
        VStack(spacing: 4) {
            address.padding(.horizontal, 12)
            buttons
        }
        .padding(.top, 8)
        .background(Theme.chrome.ignoresSafeArea())
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) }
    }

    // MARK: Адрес

    private var address: some View {
        HStack(spacing: 0) {
            guardButton
            Button(action: edit) {
                Text(caption ?? "Поиск или адрес сайта")
                    .font(Theme.font(.body, tab.url == nil ? .regular : .semibold))
                    .foregroundColor(tab.url == nil ? Theme.secondary : Theme.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(caption.map { (tab.search == nil ? "Адрес: " : "Запрос: ") + $0 } ?? "Поиск или адрес сайта")
            reloadButton
        }
        .background(Theme.fill, in: Capsule())
        .overlay(Capsule().strokeBorder(tab.isPrivate ? Theme.accent.opacity(0.6) : Theme.line))
        .overlay(alignment: .bottomLeading) { progress }
        .clipShape(Capsule())
        .offset(x: calm ? 0 : drag)
        .simultaneousGesture(DragGesture(minimumDistance: 20).onChanged(dragged).onEnded(dropped))
        .accessibilityAction(named: "Следующая вкладка") { step(1) }
        .accessibilityAction(named: "Предыдущая вкладка") { step(-1) }
    }

    private var caption: String? {
        if let search = tab.search { return search.text }
        let host = Address.host(tab.url)
        return host.isEmpty ? nil : host
    }

    private func dragged(_ value: DragGesture.Value) {
        guard abs(value.translation.width) > abs(value.translation.height) else { return }
        drag = value.translation.width * 0.5
    }

    private func dropped(_ value: DragGesture.Value) {
        withAnimation(Motion.panel) { drag = 0 }
        let (x, y) = (value.translation.width, value.translation.height)
        if abs(x) > Self.swipe, abs(x) > abs(y) { step(x < 0 ? 1 : -1) } else if y < -Self.swipe { tabs() }
    }

    private var progress: some View {
        Theme.gradient
            .frame(height: 2.5)
            .scaleEffect(x: tab.progress, anchor: .leading)
            .opacity(tab.isLoading ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: tab.progress)
            .animation(.easeOut(duration: 0.3), value: tab.isLoading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var guardButton: some View {
        if let url = tab.url, tab.search == nil, !Address.host(url).isEmpty {
            let guarded = browser.isGuarded(url)
            Menu {
                Section(url.scheme == "https" ? "Соединение защищено" : "Соединение не защищено: не вводите здесь пароли") {
                    if browser.settings.adblock {
                        Button { browser.toggleGuard(tab) } label: {
                            Label(guarded ? "Не блокировать рекламу здесь" : "Блокировать рекламу здесь", systemImage: guarded ? "shield.slash" : "shield")
                        }
                    }
                }
            } label: {
                SwapIcon(name: url.scheme != "https" ? "lock.open" : guarded ? "checkmark.shield" : "lock")
                    .foregroundColor(url.scheme != "https" ? Theme.danger : guarded ? Theme.mint : Theme.secondary)
                    .frame(width: 46, height: 46)
            }
            .accessibilityLabel("Сведения о сайте")
        } else {
            Image(systemName: tab.isPrivate ? "eyeglasses" : "magnifyingglass")
                .foregroundColor(Theme.secondary).frame(width: 46, height: 46).accessibilityHidden(true)
        }
    }

    @ViewBuilder private var reloadButton: some View {
        if tab.url != nil {
            Button(action: reloadOrStop) {
                SwapIcon(name: tab.isLoading ? "xmark" : "arrow.clockwise").foregroundColor(Theme.secondary).frame(width: 46, height: 46)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(tab.isLoading ? "Остановить" : "Обновить")
        } else {
            Color.clear.frame(width: 46, height: 46)
        }
    }

    private func reloadOrStop() {
        if tab.isLoading { tab.webView?.stopLoading() } else { tab.reload() }
    }

    // MARK: Кнопки

    private var buttons: some View {
        HStack(spacing: 0) {
            button("magnifyingglass", "Поиск сбоку", enabled: true) { browser.side.isOpen = true }
            button("chevron.left", "Назад", enabled: tab.canGoBack || tab.hidesPage, action: tab.goBack)
            button("chevron.right", "Вперёд", enabled: tab.canGoForward, action: tab.goForward)
            button(browser.isBookmarked(tab.url) ? "star.fill" : "star", browser.isBookmarked(tab.url) ? "Убрать из закладок" : "В закладки",
                   enabled: tab.url != nil && tab.search == nil, tint: browser.isBookmarked(tab.url) ? Theme.accent : Theme.text, action: toggleStar)
                .overlay(Burst(trigger: bursts))
            tabsButton
            mainMenu
        }
        .padding(.horizontal, 8)
    }

    private func toggleStar() {
        if !browser.isBookmarked(tab.url) {
            bursts += 1
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        browser.toggleBookmark(tab)
    }

    private func button(
        _ icon: String, _ label: String, enabled: Bool, tint: Color = Theme.text, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            SwapIcon(name: icon).font(.system(size: 20, weight: .medium)).foregroundColor(enabled ? tint : Theme.tertiary.opacity(0.5))
                .frame(maxWidth: .infinity, minHeight: 46)
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private var tabsButton: some View {
        Button(action: tabs) {
            Text(browser.tabs.count > 99 ? "∞" : String(browser.tabs.count))
                .font(Theme.badge(13)).monospacedDigit()
                .contentTransition(.numericText()).animation(Motion.swap, value: browser.tabs.count)
                .foregroundColor(Theme.text)
                .frame(width: 24, height: 24)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.text, lineWidth: 1.6))
                .frame(maxWidth: .infinity, minHeight: 46)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Вкладки: \(browser.tabs.count)")
    }

    private var mainMenu: some View {
        Menu {
            Section {
                Button { browser.newTab() } label: { Label("Новая вкладка", systemImage: "plus") }
                Button { browser.newTab(isPrivate: true) } label: { Label("Приватная вкладка", systemImage: "eyeglasses") }
                if !browser.closed.isEmpty {
                    Button { browser.reopenClosed() } label: { Label("Открыть закрытую", systemImage: "arrow.uturn.backward") }
                }
            }
            if let url = tab.url, tab.search == nil {
                Section {
                    ShareLink(item: url) { Label("Поделиться", systemImage: "square.and.arrow.up") }
                    Button {
                        UIPasteboard.general.url = url
                        browser.show("Ссылка скопирована")
                    } label: { Label("Скопировать ссылку", systemImage: "link") }
                }
            }
            Section {
                Button { panel = .library } label: { Label("Закладки и история", systemImage: "book") }
                Button { panel = .settings } label: { Label("Настройки", systemImage: "gearshape") }
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 20, weight: .medium)).foregroundColor(Theme.text).frame(maxWidth: .infinity, minHeight: 46)
        }
        .accessibilityLabel("Меню")
    }
}
