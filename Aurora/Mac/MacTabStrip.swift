#if targetEnvironment(macCatalyst)
import SwiftUI

/// Вкладки в строке заголовка окна, справа от кнопок закрытия.
struct MacTabStrip: View {
    @ObservedObject var browser: Browser
    @Namespace private var shelf
    @Environment(\.accessibilityReduceMotion) private var calm

    private static let height: CGFloat = 42
    private static let trafficLights: CGFloat = 84

    var body: some View {
        HStack(spacing: 4) {
            ForEach(browser.tabs) { tab in
                MacTabItem(tab: tab, isActive: tab.id == browser.activeID, shelf: shelf, pick: { browser.select(tab) }, close: { browser.close(tab) })
                    .transition(calm ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
            }
            Button { browser.newTab() } label: { Image(systemName: "plus").font(.system(size: 13, weight: .semibold)) }
                .buttonStyle(MacToolStyle())
                .accessibilityLabel("Новая вкладка")
                .help("Новая вкладка (⌘T)")
            Spacer(minLength: 40)
        }
        .padding(.leading, Self.trafficLights)
        .padding(.trailing, 8)
        .frame(height: Self.height)
        .animation(Motion.panel, value: browser.tabs.map(\.id))
        .animation(Motion.swap, value: browser.activeID)
    }
}

private struct MacTabItem: View {
    @ObservedObject var tab: Tab
    let isActive: Bool
    let shelf: Namespace.ID
    let pick: () -> Void
    let close: () -> Void
    @State private var hovered = false

    private static let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 8) {
                icon
                Text(tab.displayTitle).font(Theme.font(.footnote, isActive ? .semibold : .medium))
                    .foregroundColor(isActive ? Theme.text : Theme.secondary).lineLimit(1)
                Spacer(minLength: 14)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30)
            .background { backdrop }
            .contentShape(Self.shape)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) { if hovered || isActive { closeButton } }
        .frame(minWidth: 44, maxWidth: 210)
        .onHover { hovered = $0 }
        .contextMenu { Button("Закрыть вкладку", action: close) }
        .help(tab.displayTitle)
    }

    @ViewBuilder private var backdrop: some View {
        if isActive {
            Self.shape.fill(Theme.fillStrong).overlay(Self.shape.strokeBorder(Theme.line)).matchedGeometryEffect(id: "active", in: shelf)
        } else if hovered {
            Self.shape.fill(Theme.fill)
        }
    }

    @ViewBuilder private var icon: some View {
        if tab.isPrivate {
            Image(systemName: "eyeglasses").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.accent)
        } else if tab.search != nil {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.accent)
        } else if let url = tab.url {
            SiteBadge(host: Address.host(url), size: 17)
        } else {
            Wave(size: 15)
        }
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundColor(Theme.secondary).frame(width: 20, height: 20)
        }
        .buttonStyle(PressStyle())
        .padding(.trailing, 5)
        .accessibilityLabel("Закрыть вкладку «\(tab.displayTitle)»")
    }
}

/// Кнопка панели: подсвечивается под курсором.
struct MacToolStyle: ButtonStyle {
    var tint: Color = Theme.text

    func makeBody(configuration: Configuration) -> some View { MacToolFace(configuration: configuration, tint: tint) }
}

private struct MacToolFace: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color
    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        configuration.label
            .foregroundColor(isEnabled ? tint : Theme.tertiary.opacity(0.5))
            .frame(width: 32, height: 30)
            .background(hovered && isEnabled ? Theme.fillStrong : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !calm ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
            .animation(Motion.quick, value: hovered)
            .onHover { hovered = $0 }
    }
}
#endif
