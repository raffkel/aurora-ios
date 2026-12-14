import SwiftUI

struct NewTabView: View {
    @ObservedObject var browser: Browser
    let isPrivate: Bool
    let search: () -> Void

    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var shown = false

    private static let tiles: [Bookmark] = [
        ("YouTube", "https://www.youtube.com/"), ("Википедия", "https://ru.wikipedia.org/"), ("GitHub", "https://github.com/"),
        ("Хабр", "https://habr.com/"), ("ВКонтакте", "https://vk.com/"), ("Reddit", "https://www.reddit.com/"),
    ].compactMap { title, address in URL(string: address).map { Bookmark(url: $0, title: title) } }

    var body: some View {
        ZStack {
            AuroraGlow()
            ScrollView {
                VStack(spacing: 0) {
                    logo.padding(.top, 52)
                    if isPrivate { privateNote } else { content }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            if calm { shown = true } else { withAnimation(.easeOut(duration: 0.8)) { shown = true } }
        }
    }

    private var logo: some View {
        HStack(spacing: 10) {
            Wave(size: 24, drawn: shown ? 1 : 0)
            Text("AURORA").font(Theme.font(.caption, .bold)).tracking(4).foregroundColor(Theme.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Aurora")
    }

    private var content: some View {
        VStack(spacing: 28) {
            VStack(spacing: 4) {
                Text(Self.greeting(hour: Calendar.current.component(.hour, from: Date())))
                    .font(Theme.font(.largeTitle, .heavy)).tracking(-0.9).foregroundColor(Theme.text)
                Text(Date().formatted(Date.FormatStyle(locale: Locale(identifier: "ru_RU")).weekday(.wide).day().month(.wide)))
                    .font(Theme.font(.subheadline)).foregroundColor(Theme.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.top, 22)
            searchField
            shelf("Быстрый доступ") { tiles }
            if !browser.history.visits.isEmpty { shelf("Продолжить") { recent } }
        }
    }

    static func greeting(hour: Int) -> String {
        switch hour {
        case 5..<12: return "Доброе утро"
        case 12..<18: return "Добрый день"
        case 18..<23: return "Добрый вечер"
        default: return "Доброй ночи"
        }
    }

    private var searchField: some View {
        Button(action: search) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundColor(Theme.accent)
                Text("Поиск в \(browser.settings.engine.title) или адрес").lineLimit(1).foregroundColor(Theme.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 54)
            .background(Theme.fillStrong, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.line))
        }
        .buttonStyle(PressStyle())
    }

    private func shelf<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Theme.font(.footnote, .bold)).foregroundColor(Theme.tertiary).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var tiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(Array(Self.tiles.enumerated()), id: \.element.id) { index, tile in
                Button { browser.open(tile.url) } label: {
                    VStack(spacing: 8) {
                        SiteBadge(host: Address.host(tile.url), letter: String(tile.title.prefix(1)), tint: index)
                        Text(tile.title).font(Theme.font(.caption, .medium)).lineLimit(1).foregroundColor(Theme.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 92)
                    .background(Theme.fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.line))
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    private var recent: some View {
        VStack(spacing: 0) {
            ForEach(browser.history.visits.prefix(3)) { visit in
                Button { browser.open(visit.url) } label: { LinkRow(title: visit.title, url: visit.url) }
                    .buttonStyle(PressStyle())
            }
        }
        .padding(.vertical, 4)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.line))
    }

    private var privateNote: some View {
        VStack(spacing: 12) {
            Image(systemName: "eyeglasses").font(.system(size: 40)).foregroundColor(Theme.accent).padding(.top, 56)
            Text("Приватная вкладка").font(Theme.font(.title2, .heavy)).foregroundColor(Theme.text)
            Text("Aurora не запомнит историю, а cookie исчезнут, когда вы закроете последнюю приватную вкладку. Провайдер и сами сайты всё равно видят, что вы открываете.")
                .font(Theme.font(.subheadline)).foregroundColor(Theme.secondary).multilineTextAlignment(.center)
            searchField.padding(.top, 16)
        }
    }
}

struct LinkRow: View {
    let title: String
    let url: URL

    var body: some View {
        HStack(spacing: 12) {
            SiteBadge(host: Address.host(url), size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title.isEmpty ? Address.host(url) : title).font(Theme.font(.subheadline, .semibold)).foregroundColor(Theme.text)
                Text(Address.pretty(url)).font(Theme.font(.caption)).foregroundColor(Theme.tertiary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 56)
        .accessibilityElement(children: .combine)
    }
}
