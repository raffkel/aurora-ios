import SwiftUI

/// Адресная строка во весь экран: вкладки, закладки, история и подсказки поиска.
struct AddressEditor: View {
    @ObservedObject var browser: Browser
    let close: () -> Void

    @State private var text = ""
    @State private var online: [String] = []
    @State private var chooseAll = false
    @FocusState private var focused: Bool

    private static let pause: UInt64 = 180_000_000

    var body: some View {
        VStack(spacing: 0) {
            field
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { suggestions }.padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Theme.background.ignoresSafeArea())
        .onAppear {
            text = browser.active?.url?.absoluteString ?? ""
            chooseAll = !text.isEmpty
            focused = true
        }
        .task(id: text) { await loadSuggestions() }
    }

    private var field: some View {
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundColor(Theme.accent)
                TextField("Поиск или адрес сайта", text: $text)
                    .focused($focused)
                    .keyboardType(.webSearch)
                    .submitLabel(.go)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundColor(Theme.text)
                    .onSubmit { go(text) }
                    .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                        // Открытый адрес сразу выделен: новый набирается поверх.
                        guard chooseAll, let field = note.object as? UITextField else { return }
                        chooseAll = false
                        DispatchQueue.main.async { field.selectAll(nil) }
                    }
                if !text.isEmpty {
                    Button { text = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(Theme.tertiary).frame(width: 32, height: 44)
                    }
                    .accessibilityLabel("Стереть")
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .frame(minHeight: 48)
            .background(Theme.fillStrong, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.6)))
            Button("Отмена", action: close).foregroundColor(Theme.accent).frame(minHeight: 44)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var query: String { text.trimmingCharacters(in: .whitespaces) }
    private var isUntouched: Bool { text == browser.active?.url?.absoluteString }

    @ViewBuilder private var suggestions: some View {
        if query.isEmpty || isUntouched {
            links(Array(browser.bookmarks.prefix(6)), title: "Закладки")
            links(browser.history.search("", limit: 8).map { Bookmark(url: $0.url, title: $0.title) }, title: "История")
        } else {
            if Address.url(from: query) != nil { line(query, icon: "globe") { go(query) } }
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
            Text(title).font(.footnote.weight(.semibold)).foregroundColor(Theme.tertiary)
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

    private func go(_ input: String) {
        browser.navigate(input)
        close()
    }

    private func open(_ url: URL) {
        browser.open(url)
        close()
    }

    /// Набранное уходит поисковику, только если это разрешено и вкладка не приватная.
    private func loadSuggestions() async {
        let query = self.query
        let allowed = browser.settings.suggestions && browser.active?.isPrivate != true
        guard allowed, !query.isEmpty, !isUntouched, Address.url(from: query) == nil,
              let url = browser.settings.engine.suggestURL(query)
        else {
            online = []
            return
        }
        try? await Task.sleep(nanoseconds: Self.pause)
        guard !Task.isCancelled else { return }
        // Без сети подсказок просто не будет: остаются закладки и история.
        guard let (data, _) = try? await URLSession.shared.data(from: url), !Task.isCancelled else { return }
        online = Address.parseSuggestions(data)
    }
}
