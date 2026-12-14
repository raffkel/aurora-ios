#if targetEnvironment(macCatalyst)
import SwiftUI

/// Убирает пункты для документов: браузеру нечего дублировать и переименовывать.
final class MacDelegate: UIResponder, UIApplicationDelegate {
    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .main else { return }
        for item in [UIMenu.Identifier.document, .openRecent] { builder.remove(menu: item) }
    }
}

/// Строка меню и клавиши — те же, что в Safari и Chrome.
struct MacCommands: Commands {
    @ObservedObject var browser: Browser
    @ObservedObject var window: MacWindow

    private static let zoomStep: CGFloat = 1.1

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Настройки…") { window.panel = .settings }.keyboardShortcut(",")
        }
        CommandGroup(replacing: .newItem) {
            Button("Новая вкладка") { browser.newTab() }.keyboardShortcut("t")
            Button("Приватная вкладка") { browser.newTab(isPrivate: true) }.keyboardShortcut("n", modifiers: [.command, .shift])
            Button("Открыть закрытую вкладку") { browser.reopenClosed() }.keyboardShortcut("t", modifiers: [.command, .shift])
            Button("Перейти к адресу") { browser.editRequests.send() }.keyboardShortcut("l")
        }
        CommandGroup(replacing: .saveItem) {
            Button("Закрыть вкладку") { if let tab = browser.active { browser.close(tab) } }.keyboardShortcut("w")
        }
        CommandMenu("Страница") { page }
        CommandMenu("Вкладки") { tabs }
    }

    @ViewBuilder private var page: some View {
        Group {
            Button("Назад") { browser.active?.goBack() }.keyboardShortcut("[")
            Button("Вперёд") { browser.active?.goForward() }.keyboardShortcut("]")
            Button("Обновить") { browser.active?.reload() }.keyboardShortcut("r")
            Divider()
            Button("Найти на странице") { browser.active?.findOnPage() }.keyboardShortcut("f")
            Button("Поиск сбоку") { browser.side.isOpen.toggle() }.keyboardShortcut("f", modifiers: [.command, .option])
        }
        Divider()
        Group {
            Button("Крупнее") { browser.active?.zoom(by: Self.zoomStep) }.keyboardShortcut("+")
            Button("Мельче") { browser.active?.zoom(by: 1 / Self.zoomStep) }.keyboardShortcut("-")
            Button("Обычный размер") { browser.active?.zoom(by: nil) }.keyboardShortcut("0")
            Divider()
            Button("Добавить или убрать закладку") { if let tab = browser.active { browser.toggleBookmark(tab) } }.keyboardShortcut("d")
            Button("Закладки и история") { window.panel = .library }.keyboardShortcut("y")
        }
    }

    @ViewBuilder private var tabs: some View {
        Button("Все вкладки") { window.openTabs(browser) }.keyboardShortcut("a", modifiers: [.command, .shift])
        Button("Следующая вкладка") { browser.step(1) }.keyboardShortcut("]", modifiers: [.command, .shift])
        Button("Предыдущая вкладка") { browser.step(-1) }.keyboardShortcut("[", modifiers: [.command, .shift])
        Divider()
        ForEach(1..<10) { number in
            Button(number == 9 ? "Последняя вкладка" : "Вкладка \(number)") { pick(number) }
                .keyboardShortcut(KeyEquivalent(Character(String(number))))
        }
    }

    private func pick(_ number: Int) {
        let index = number == 9 ? browser.tabs.count - 1 : number - 1
        if browser.tabs.indices.contains(index) { browser.select(browser.tabs[index]) }
    }
}
#endif
