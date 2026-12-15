import QuickLook
import SwiftUI

/// Карточка загрузки над нижней панелью: посылка влетает, полоса показывает ход, в конце — галочка и «Открыть».
struct DownloadCardView: View {
    @ObservedObject var browser: Browser
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            if let card = browser.download {
                row(card)
                    .transition(calm ? .opacity : .opacity.combined(with: .offset(y: 24)).combined(with: .scale(scale: 0.96, anchor: .bottom)))
                    .id(card.id)
            }
        }
        .animation(Motion.panel, value: browser.download?.id)
    }

    private func row(_ card: DownloadCard) -> some View {
        HStack(spacing: 14) {
            Parcel(state: card.state)
            VStack(alignment: .leading, spacing: 5) {
                Text(card.name).font(Theme.font(.subheadline, .semibold)).foregroundColor(Theme.text).lineLimit(1)
                if card.state == .active { Track(fraction: card.fraction) }
                Text(card.status).font(Theme.font(.footnote)).monospacedDigit()
                    .foregroundColor(card.state == .failed ? .red : Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action(card)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(minHeight: 64)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.line))
        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func action(_ card: DownloadCard) -> some View {
        switch card.state {
        case .done:
            Button("Открыть", action: browser.openDownload)
                .font(Theme.font(.subheadline, .semibold)).foregroundColor(Theme.accent)
                .frame(minWidth: 44, minHeight: 44).padding(.horizontal, 8)
        case .active:
            Button(action: browser.cancelDownload) { Image(systemName: "xmark") }
                .font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.secondary)
                .frame(width: 44, height: 44).accessibilityLabel("Отменить загрузку")
        case .failed:
            Button(action: browser.hideDownload) { Image(systemName: "xmark") }
                .font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.secondary)
                .frame(width: 44, height: 44).accessibilityLabel("Скрыть")
        }
    }
}

/// Значок файла: при появлении падает на место, в конце превращается в галочку.
private struct Parcel: View {
    let state: DownloadCard.State
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        SwapIcon(name: icon)
            .font(.system(size: 17, weight: .bold))
            .foregroundColor(.white)
            .frame(width: 38, height: 40)
            .background(fill, in: RoundedRectangle(cornerRadius: state == .done ? 20 : 10, style: .continuous))
            .animation(Motion.swap, value: state)
            .scaleEffect(landed || calm ? 1 : 0.6)
            .offset(y: landed || calm ? 0 : -18)
            .opacity(landed || calm ? 1 : 0)
            .onAppear { withAnimation(Motion.panel) { landed = true } }
            .accessibilityHidden(true)
    }

    private var icon: String {
        switch state {
        case .active: return "arrow.down"
        case .done: return "checkmark"
        case .failed: return "exclamationmark"
        }
    }

    private var fill: AnyShapeStyle {
        state == .failed ? AnyShapeStyle(Color.red.opacity(0.85)) : AnyShapeStyle(Theme.gradient)
    }
}

/// Полоса хода: растягивается трансформацией, а не шириной.
private struct Track: View {
    let fraction: Double

    var body: some View {
        Capsule().fill(Theme.line)
            .overlay(alignment: .leading) {
                Capsule().fill(Theme.gradient)
                    .scaleEffect(x: max(fraction, 0.02), y: 1, anchor: .leading)
                    .animation(.linear(duration: 0.2), value: fraction)
            }
            .frame(height: 4)
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }
}

/// Просмотр скачанного файла с кнопкой «Поделиться» — так на айфоне «открывают» файл.
struct FilePreview: UIViewControllerRepresentable {
    let file: URL

    func makeCoordinator() -> Source { Source(file: file) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let preview = QLPreviewController()
        preview.dataSource = context.coordinator
        return UINavigationController(rootViewController: preview)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    final class Source: NSObject, QLPreviewControllerDataSource {
        let file: URL
        init(file: URL) { self.file = file }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { file as NSURL }
    }
}
