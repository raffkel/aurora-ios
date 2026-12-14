#if targetEnvironment(macCatalyst)
import SwiftUI

/// Панель под вкладками: переходы, адрес, звезда, меню.
struct MacToolbar: View {
    @ObservedObject var browser: Browser
    @ObservedObject var tab: Tab
    @ObservedObject var window: MacWindow
    @Binding var text: String
    @FocusState.Binding var typing: Bool
    let go: () -> Void

    @State private var bursts = 0
    static let addressWidth: CGFloat = 680
    private static let prompt = "Поиск или адрес сайта"
    private static let selectionDelay = 0.06

    var body: some View {
        HStack(spacing: 4) {
            tool("chevron.left", "Назад", "⌘[", enabled: tab.canGoBack || tab.hidesPage, action: tab.goBack)
            tool("chevron.right", "Вперёд", "⌘]", enabled: tab.canGoForward, action: tab.goForward)
            tool(tab.isLoading ? "xmark" : "arrow.clockwise", tab.isLoading ? "Остановить" : "Обновить", "⌘R", enabled: tab.url != nil) {
                if tab.isLoading { tab.webView?.stopLoading() } else { tab.reload() }
            }
            Spacer(minLength: 8)
            address
            Spacer(minLength: 8)
            tool("sidebar.left", "Поиск сбоку", "⌥⌘F") { browser.side.isOpen.toggle() }
            tool("square.grid.2x2", "Все вкладки", "⇧⌘A") { window.openTabs(browser) }
            menu
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
        .background(Theme.chrome)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5) }
        .onAppear(perform: sync)
        .onChange(of: tab.url) { _ in sync() }
        .onChange(of: typing) { _ in sync() }
    }

    private func tool(_ icon: String, _ label: String, _ keys: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { SwapIcon(name: icon).font(.system(size: 14, weight: .medium)) }
            .buttonStyle(MacToolStyle())
            .disabled(!enabled)
            .accessibilityLabel(label)
            .help("\(label) (\(keys))")
    }

    private var menu: some View {
        Menu { MainMenu(browser: browser, tab: tab, panel: $window.panel) } label: {
            Image(systemName: "ellipsis").font(.system(size: 14, weight: .medium)).foregroundColor(Theme.text).frame(width: 32, height: 30)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .tint(Theme.text)
        .fixedSize()
        .accessibilityLabel("Меню")
    }

    // MARK: Адрес

    private var address: some View {
        HStack(spacing: 2) {
            if let url = tab.url, tab.search == nil, !typing, !Address.host(url).isEmpty {
                GuardMenu(browser: browser, tab: tab, url: url, size: 30).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            } else {
                Image(systemName: tab.isPrivate ? "eyeglasses" : "magnifyingglass").font(.system(size: 13, weight: .medium))
                    .foregroundColor(typing ? Theme.accent : Theme.secondary).frame(width: 30, height: 30).accessibilityHidden(true)
            }
            field
            star
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: Self.addressWidth, minHeight: 34)
        .background(Theme.fill, in: Capsule())
        .overlay(Capsule().strokeBorder(border, lineWidth: typing ? 1.5 : 1))
        .overlay(alignment: .bottomLeading) { progress }
        .clipShape(Capsule())
        .animation(Motion.quick, value: typing)
    }

    private var border: Color {
        if typing { return Theme.accent.opacity(0.7) }
        return tab.isPrivate ? Theme.accent.opacity(0.5) : Theme.line
    }

    private var field: some View {
        TextField(Self.prompt, text: $text)
            .textFieldStyle(.plain)
            .focused($typing)
            .multilineTextAlignment(typing ? .leading : .center)
            .font(Theme.font(.body, typing || tab.url == nil ? .regular : .medium))
            .foregroundColor(Theme.text)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onSubmit(go)
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                guard let field = note.object as? UITextField, field.placeholder == Self.prompt else { return }
                // Адрес выделяется целиком: новый набирается поверх. Сначала имя сайта должно смениться полным адресом, иначе выделение слетит.
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.selectionDelay) { if field.isFirstResponder { field.selectAll(nil) } }
            }
            .background {
                if typing { Button("") { typing = false }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
            }
    }

    /// Пока не печатают, в строке только имя сайта; при нажатии — полный адрес.
    private func sync() {
        if typing {
            text = tab.editText
        } else if let url = tab.url, url.isFileURL {
            text = url.lastPathComponent
        } else {
            text = tab.search?.text ?? Address.host(tab.url)
        }
    }

    @ViewBuilder private var star: some View {
        let marked = browser.isBookmarked(tab.url)
        if tab.url != nil, tab.search == nil, !typing {
            Button {
                if !marked { bursts += 1 }
                browser.toggleBookmark(tab)
            } label: { SwapIcon(name: marked ? "star.fill" : "star").font(.system(size: 13, weight: .medium)) }
                .buttonStyle(MacToolStyle(tint: marked ? Theme.accent : Theme.secondary))
                .overlay(Burst(trigger: bursts, reach: 30))
                .accessibilityLabel(marked ? "Убрать из закладок" : "В закладки")
                .help("В закладки (⌘D)")
        } else {
            Color.clear.frame(width: 32, height: 30)
        }
    }

    private var progress: some View {
        Theme.gradient
            .frame(height: 2)
            .scaleEffect(x: tab.progress, anchor: .leading)
            .opacity(tab.isLoading ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: tab.progress)
            .animation(.easeOut(duration: 0.3), value: tab.isLoading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
#endif
