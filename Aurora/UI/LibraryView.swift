import SwiftUI

struct LibraryView: View {
    @ObservedObject var browser: Browser
    @Environment(\.dismiss) private var dismiss
    @State private var section = Section.bookmarks
    @State private var query = ""

    private enum Section: String, CaseIterable { case bookmarks = "Закладки", history = "История" }

    var body: some View {
        NavigationStack {
            List {
                if section == .bookmarks { bookmarks } else { history }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .overlay { if isEmpty { empty } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Название или адрес")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Раздел", selection: $section) {
                        ForEach(Section.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
        }
        .tint(Theme.accent)
    }

    private var marked: [Bookmark] {
        guard !query.isEmpty else { return browser.bookmarks }
        return browser.bookmarks.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.url.absoluteString.localizedCaseInsensitiveContains(query)
        }
    }

    private var bookmarks: some View {
        ForEach(marked) { item in
            row(item.title, item.url)
                .swipeActions { Button("Удалить", role: .destructive) { browser.removeBookmark(item) } }
        }
    }

    private struct Day: Identifiable {
        let id: Date
        let visits: [Visit]
    }

    private var days: [Day] {
        let groups = Dictionary(grouping: browser.history.search(query, limit: 500)) { Calendar.current.startOfDay(for: $0.date) }
        return groups.keys.sorted(by: >).map { Day(id: $0, visits: groups[$0] ?? []) }
    }

    private var history: some View {
        ForEach(days) { group in
            SwiftUI.Section(Self.name(of: group.id)) {
                ForEach(group.visits) { visit in
                    row(visit.title, visit.url)
                        .swipeActions { Button("Удалить", role: .destructive) { browser.removeVisit(visit) } }
                }
            }
        }
    }

    private static func name(of day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Сегодня" }
        if Calendar.current.isDateInYesterday(day) { return "Вчера" }
        return day.formatted(Date.FormatStyle(locale: Locale(identifier: "ru_RU")).day().month(.wide).year())
    }

    private func row(_ title: String, _ url: URL) -> some View {
        Button {
            browser.open(url)
            dismiss()
        } label: { LinkRow(title: title, url: url) }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(Theme.line)
    }

    private var isEmpty: Bool { section == .bookmarks ? marked.isEmpty : browser.history.search(query, limit: 1).isEmpty }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: section == .bookmarks ? "star" : "clock").font(.system(size: 34)).foregroundColor(Theme.accent).padding(.bottom, 8)
            Text(query.isEmpty ? (section == .bookmarks ? "Закладок пока нет" : "История пуста") : "Ничего не найдено")
                .font(Theme.font(.headline, .bold)).foregroundColor(Theme.text)
            if query.isEmpty {
                Text(section == .bookmarks ? "Нажмите на звезду под адресом, чтобы сохранить страницу." : "Здесь появятся открытые сайты.")
                    .font(Theme.font(.subheadline)).foregroundColor(Theme.secondary).multilineTextAlignment(.center)
            }
        }
        .padding(40)
        .arrive()
        .id(section)
    }
}
