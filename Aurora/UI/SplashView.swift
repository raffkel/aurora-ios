import SwiftUI

/// Заставка при запуске, как на компьютере: вспышка, из неё рисуется знак, проявляется имя,
/// по нему проходит волна сияния. Нажатие пропускает её.
struct SplashView: View {
    let done: () -> Void

    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var flash = false
    @State private var drawn: CGFloat = 0
    @State private var named = false
    @State private var sweep: CGFloat = -1
    @State private var leaving = false

    private static let hold = 1.9
    private static let leave = 0.5

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            RadialGradient(colors: [Theme.colors[1].opacity(0.55), Theme.colors[0].opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: 260)
                .scaleEffect(flash ? 1.15 : 0.2)
                .opacity(flash ? 0.9 : 0)
                .ignoresSafeArea()
            VStack(spacing: 22) {
                WaveShape()
                    .trim(from: 0, to: drawn)
                    .stroke(Theme.gradient, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .frame(width: 86, height: 54)
                    .shadow(color: Theme.colors[1].opacity(0.7), radius: 18)
                Text("AURORA")
                    .font(Theme.font(.title2, .heavy)).tracking(8)
                    .foregroundStyle(Theme.gradient)
                    .overlay {
                        GeometryReader { area in
                            LinearGradient(colors: [.clear, .white.opacity(0.85), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: area.size.width * 0.4)
                                .offset(x: sweep * area.size.width)
                        }
                        .mask(Text("AURORA").font(Theme.font(.title2, .heavy)).tracking(8))
                    }
                    .opacity(named ? 1 : 0)
                    .offset(y: named || calm ? 0 : 10)
            }
            .scaleEffect(leaving && !calm ? 1.06 : 1)
        }
        .opacity(leaving ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture { finish(after: 0) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Aurora")
        .onAppear(perform: play)
    }

    private func play() {
        if calm {
            drawn = 1
            named = true
            finish(after: 0.8)
            return
        }
        withAnimation(.easeOut(duration: 0.6)) { flash = true }
        withAnimation(.easeInOut(duration: 0.9).delay(0.15)) { drawn = 1 }
        withAnimation(.easeOut(duration: 0.5).delay(0.7)) { named = true }
        withAnimation(.easeInOut(duration: 0.9).delay(1.0)) { sweep = 1.2 }
        finish(after: Self.hold)
    }

    private func finish(after delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard !leaving else { return }
            withAnimation(.easeOut(duration: Self.leave)) { leaving = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.leave) { done() }
        }
    }
}
