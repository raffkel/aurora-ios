import SwiftUI

struct SettingsView: View {
    @ObservedObject var browser: Browser
    @ObservedObject var blocker: Blocker
    @Environment(\.dismiss) private var dismiss
    @State private var asksToClear = false

    var body: some View {
        NavigationStack {
            Form {
                AccountRow(account: browser.account)
                Section(header: Text("Внешний вид").font(Theme.font(.footnote, .semibold))) {
                    Picker("Тема", selection: $browser.settings.theme) { ForEach(ThemeMode.allCases) { Text($0.title).tag($0) } }
                        .pickerStyle(.segmented)
                    Toggle(isOn: $browser.settings.splash) { SettingLabel("Заставка при запуске", "sparkles", tint: 2) }
                }
                Section {
                    Picker(selection: $browser.settings.engine) { ForEach(SearchEngine.allCases) { Text($0.title).tag($0) } } label: {
                        SettingLabel("Поисковая система", "magnifyingglass", tint: 2)
                    }
                    Toggle(isOn: $browser.settings.suggestions) { SettingLabel("Подсказки поиска", "text.bubble", tint: 3) }
                    Toggle(isOn: $browser.settings.aiAnswers) { SettingLabel("Ответ нейронки в поиске", "wand.and.stars", tint: 0) }
                } header: { Text("Поиск").font(Theme.font(.footnote, .semibold)) } footer: {
                    Text(searchNote).font(Theme.font(.footnote))
                }
                Section(header: Text("Вкладки").font(Theme.font(.footnote, .semibold))) {
                    Toggle(isOn: $browser.settings.restoreTabs) { SettingLabel("Восстанавливать при запуске", "arrow.counterclockwise", tint: 1) }
                }
                Section {
                    Toggle(isOn: $browser.settings.openDownloads) { SettingLabel("Открывать после скачивания", "arrow.down.circle", tint: 2) }
                } header: { Text("Загрузки").font(Theme.font(.footnote, .semibold)) } footer: {
                    Text("Файлы сохраняются \(Browser.downloadsName)").font(Theme.font(.footnote))
                }
                adblock
                #if targetEnvironment(macCatalyst)
                DefaultBrowserSection()
                #else
                Section {
                    NavigationLink { LinksGuide() } label: { SettingLabel("Открывать в Aurora", "link", tint: 0) }
                } header: { Text("Ссылки из других программ").font(Theme.font(.footnote, .semibold)) }
                #endif
                Section {
                    Button("Удалить данные просмотра…", role: .destructive) { asksToClear = true }
                } footer: { signature }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .confirmationDialog("Удалить данные просмотра?", isPresented: $asksToClear, titleVisibility: .visible) {
                Button("Удалить данные", role: .destructive, action: browser.clearData)
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Исчезнут история, cookie и кеш. На сайтах придётся войти заново. Закладки и загруженные файлы останутся.")
            }
        }
        .tint(Theme.accent)
    }

    private var searchNote: String {
        let tips = " В приватных вкладках подсказки выключены."
        guard browser.settings.engine == .aurora else { return "Набранный текст отправляется поисковой системе." + tips }
        let ai = browser.settings.aiAnswers ? " Нейронке Pollinations уходят запрос и начало выдачи." : ""
        return "Поиск Aurora показывает выдачу сам, без рекламы. Запросы уходят в DuckDuckGo, Bing и Wikimedia Commons." + ai + tips
    }

    private var signature: some View {
        VStack(spacing: 10) {
            Wave(size: 30)
            Text("Aurora для \(Self.device), версия \(Self.version)").font(Theme.font(.footnote))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 28)
    }

    #if targetEnvironment(macCatalyst)
    private static let device = "Mac"
    #else
    private static let device = "iPhone"
    #endif
    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"

    private var adblock: some View {
        Section {
            Toggle(isOn: $browser.settings.adblock) { SettingLabel("Блокировать рекламу и слежку", "shield", tint: 4) }
            ForEach(browser.settings.allowedHosts, id: \.self) { Text($0).foregroundColor(Theme.secondary) }
                .onDelete { browser.settings.allowedHosts.remove(atOffsets: $0) }
        } header: { Text("Приватность").font(Theme.font(.footnote, .semibold)) } footer: { Text(status).font(Theme.font(.footnote)) }
    }

    private var status: String {
        let exceptions = browser.settings.allowedHosts.isEmpty ? "" : " Сайты в списке — исключения, их можно смахнуть."
        guard browser.settings.adblock else { return "Блокировка выключена." + exceptions }
        switch blocker.state {
        case .loading: return "Загружаю списки рекламы: в первый раз это занимает до минуты."
        case .ready: return "Списки EasyList, EasyPrivacy и RuAdList обновляются сами." + exceptions
        case .failed: return "Списки рекламы не загрузились. Aurora попробует снова при следующем запуске."
        }
    }
}

/// Аккаунт вверху настроек: аватарка, имя и состояние синхронизации.
private struct AccountRow: View {
    @ObservedObject var account: Account

    var body: some View {
        Section {
            NavigationLink { AccountView(account: account) } label: {
                HStack(spacing: 14) {
                    AvatarView(account: account, size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(account.isSignedIn ? account.displayName : "Войти в аккаунт")
                            .font(Theme.font(.headline, .semibold)).foregroundColor(Theme.text).lineLimit(1)
                        Text(account.isSignedIn ? account.state.text : "Закладки, история и профиль на всех устройствах")
                            .font(Theme.font(.footnote)).foregroundColor(Theme.secondary).lineLimit(2)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

/// Строка настроек с цветным значком: раздел находится взглядом.
struct SettingLabel: View {
    let title: String
    let icon: String
    let tint: Int

    init(_ title: String, _ icon: String, tint: Int) {
        self.title = title
        self.icon = icon
        self.tint = tint
    }

    var body: some View {
        let colors = SiteBadge.palette[tint % SiteBadge.palette.count]
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(
                    LinearGradient(colors: [Color(UIColor(hex: colors.0)), Color(UIColor(hex: colors.1))], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
        }
    }
}
