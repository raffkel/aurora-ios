import SwiftUI

/// Заставка, пока сайт не прислал первую страницу: видно, кто открывается.
struct OpeningView: View {
    let url: URL?

    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var shown = false
    @State private var isSlow = false
    private static let slow: UInt64 = 5_000_000_000

    var body: some View {
        ZStack {
            AuroraGlow()
            VStack(spacing: 10) {
                SiteBadge(host: Address.host(url), size: 76)
                    .scaleEffect(shown || calm ? 1 : 0.6)
                    .background { if !calm { ripples } }
                    .padding(.bottom, 26)
                Text(Address.host(url)).font(Theme.font(.title2, .semibold)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                Text(isSlow ? "Сайт отвечает дольше обычного. Ещё ждём…" : "Открываем…")
                    .font(Theme.font(Theme.font(.subheadline))).foregroundColor(Theme.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .opacity(shown ? 1 : 0)
            .offset(y: shown || calm ? 0 : 12)
        }
        .accessibilityElement(children: .combine)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.72)) { shown = true } }
        .task {
            try? await Task.sleep(nanoseconds: Self.slow)
            if !Task.isCancelled { withAnimation { isSlow = true } }
        }
    }

    /// Кольца расходятся от значка, пока ждём ответ.
    private var ripples: some View {
        TimelineView(.animation) { time in
            ZStack {
                ForEach(0..<3, id: \.self) { index in ripple(Self.phase(time.date, index)) }
            }
        }
        .accessibilityHidden(true)
    }

    private static func phase(_ date: Date, _ index: Int) -> CGFloat {
        let turn = date.timeIntervalSinceReferenceDate / 2.4 + Double(index) / 3
        return CGFloat(turn.truncatingRemainder(dividingBy: 1))
    }

    private func ripple(_ phase: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 22 + 18 * phase, style: .continuous)
            .strokeBorder(Theme.gradient, lineWidth: 1.5)
            .scaleEffect(1 + phase * 0.95)
            .opacity(Double(1 - phase) * 0.55)
    }
}
