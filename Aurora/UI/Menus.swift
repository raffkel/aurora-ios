import SwiftUI

/// Замок у адреса: защищено ли соединение и блокируется ли реклама.
struct GuardMenu: View {
    @ObservedObject var browser: Browser
    @ObservedObject var tab: Tab
    let url: URL
    var size: CGFloat = 46

    var body: some View {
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
                .frame(width: size, height: size)
        }
        .accessibilityLabel("Сведения о сайте")
    }
}

/// Пункты главного меню.
struct MainMenu: View {
    @ObservedObject var browser: Browser
    @ObservedObject var tab: Tab
    @Binding var panel: Panel?

    var body: some View {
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
                Button { Translator.toggle(tab, browser: browser) } label: {
                    switch tab.translation {
                    case .off: Label("Перевести на русский", systemImage: "character.bubble")
                    case .busy: Label("Перевожу… Показать оригинал", systemImage: "character.bubble")
                    case .on: Label("Показать оригинал", systemImage: "character.bubble.fill")
                    }
                }
            }
        }
        Section {
            Button { panel = .library } label: { Label("Закладки и история", systemImage: "book") }
            Button { panel = .settings } label: { Label("Настройки", systemImage: "gearshape") }
        }
    }
}
