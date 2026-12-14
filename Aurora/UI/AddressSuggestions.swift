import SwiftUI

/// Что предложить под адресной строкой: закладки, история и подсказки поиска.
struct AddressSuggestions: View {
    @ObservedObject var browser: Browser
    let text: String
    let open: (URL) -> Void

    @State private var online: [String] = []
    private static let pause: UInt64 = 180_000_000

    private var query: String { text.trimmingCharacters(in: .whitespaces) }
    private var isUntouched: Bool { text == browser.active?.editText }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { list }
            .task(id: text) { await loadSuggestions() }
    }

    @ViewBuilder private var list: some View {
        if query.isEmpty || isUntouched {
            links(Array(browser.bookmarks.prefix(6)), title: "Закладки")
            links(browser.history.search("", limit: 8).map { Bookmark(url: $0.url, title: $0.title) }, title: "История")
        } else {
            if let url = Address.url(from: query) { line(query, icon: "globe") { open(url) } }
            line("Найти «\(query)»", icon: "magnifyingglass") {
                if let url = browser.settings.engine.searchURL(query) { open(url) }
            }
            ForEach(online.filter { $0 != query }.prefix(5), id: \.self) { item in
                line(item, icon: "magnifyingglass") { if let url = browser.settings.engine.searchURL(item) { open(url) } }
            }
            links(found, title: "Закладки и история")
        }
    }

    private var found: [Bookmark] {
        let marked = browser.bookmarks.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.url.absoluteString.localizedCaseInsensitiveContains(query)
        }
        let known = Set(marked.map(\.url))
        let visited = browser.history.search(query, limit: 12).filter { !known.contains($0.url) }
        return Array((marked + visited.map { Bookmark(url: $0.url, title: $0.title) }).prefix(8))
    }

    @ViewBuilder private func links(_ items: [Bookmark], title: String) -> some View {
        if !items.isEmpty {
            Text(title).font(Theme.font(.footnote, .bold)).foregroundColor(Theme.tertiary)
                .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(items) { item in
                Button { open(item.url) } label: { LinkRow(title: item.title, url: item.url) }.buttonStyle(PressStyle()).padding(.horizontal, 6)
            }
        }
    }

    private func line(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundColor(Theme.secondary).frame(width: 34)
                Text(title).lineLimit(1).foregroundColor(Theme.text)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
        }
        .buttonStyle(PressStyle())
    }

    /// Набранное уходит поисковику, только если это разрешено и вкладка не приватная.
    private func loadSuggestions() async {
        let query = self.query
        let allowed = browser.settings.suggestions && browser.active?.isPrivate != true
        guard allowed, !query.isEmpty, !isUntouched, Address.url(from: query) == nil else {
            online = []
            return
        }
        try? await Task.sleep(nanoseconds: Self.pause)
        guard !Task.isCancelled else { return }
        // Без сети подсказок просто не будет: остаются закладки и история.
        let found = await Search.suggestions(query, engine: browser.settings.engine)
        if !Task.isCancelled { online = found }
    }
}
