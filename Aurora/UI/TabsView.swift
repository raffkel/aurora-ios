import SwiftUI

struct TabsView: View {
    @ObservedObject var browser: Browser
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                        ForEach(browser.tabs) { tab in
                            TabCard(browser: browser, tab: tab, isActive: tab.id == browser.activeID, open: { pick(tab) })
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                    .padding(16)
                    .animation(Motion.panel, value: browser.tabs.map(\.id))
                }
                .onAppear { scroller.scrollTo(browser.activeID, anchor: .center) }
            }
            footer
        }
        .background(Theme.background.ignoresSafeArea())
        .accessibilityAddTraits(.isModal)
    }

    private func pick(_ tab: Tab) {
        browser.select(tab)
        close()
    }

    private var footer: some View {
        HStack {
            Menu {
                Button(role: .destructive, action: browser.closeAll) { Label("Закрыть все вкладки", systemImage: "xmark") }
                Button {
                    browser.newTab(isPrivate: true)
                    close()
                } label: { Label("Приватная вкладка", systemImage: "eyeglasses") }
            } label: {
                Image(systemName: "ellipsis").foregroundColor(Theme.text).frame(width: 64, height: 50)
            }
            .accessibilityLabel("Действия с вкладками")
            Spacer()
            Button {
                browser.newTab()
                close()
            } label: {
                Image(systemName: "plus").font(.system(size: 22, weight: .semibold)).foregroundColor(.white)
                    .frame(width: 54, height: 46).background(Theme.button, in: Capsule())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Новая вкладка")
            Spacer()
            Button("Готово", action: close).foregroundColor(Theme.accent).fontWeight(.semibold).frame(width: 64, height: 50)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Theme.chrome.ignoresSafeArea())
    }
}

private struct TabCard: View {
    @ObservedObject var browser: Browser
    @ObservedObject var tab: Tab
    let isActive: Bool
    let open: () -> Void

    private static let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    var body: some View {
        Button(action: open) {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    if tab.isPrivate { Image(systemName: "eyeglasses").font(Theme.font(.caption)).foregroundColor(Theme.accent) }
                    Text(tab.displayTitle).font(Theme.font(.footnote, .semibold)).foregroundColor(Theme.text).lineLimit(1)
                    Spacer(minLength: 30)
                }
                .padding(.leading, 12)
                .frame(height: 40)
                preview
            }
            .background(Theme.panel)
            .clipShape(Self.shape)
            .overlay(Self.shape.strokeBorder(isActive ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.line), lineWidth: isActive ? 2 : 1))
        }
        .buttonStyle(PressStyle())
        .overlay(alignment: .topTrailing) { closeButton }
        .accessibilityElement(children: .contain)
    }

    private var closeButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            browser.close(tab)
        } label: {
            Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.secondary).frame(width: 42, height: 40)
        }
        .accessibilityLabel("Закрыть вкладку «\(tab.displayTitle)»")
    }

    private var preview: some View {
        Color.clear
            .frame(height: 190)
            .overlay(alignment: .top) {
                if let image = tab.snapshot, tab.url != nil {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if tab.search != nil {
                    Image(systemName: "magnifyingglass").font(.system(size: 34, weight: .medium)).foregroundColor(Theme.accent).frame(height: 190)
                } else if let url = tab.url {
                    SiteBadge(host: Address.host(url), size: 56).frame(height: 190)
                } else {
                    Wave(size: 44).frame(height: 190)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
