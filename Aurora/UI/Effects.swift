import SwiftUI

/// Искры цветов «авроры». Каждое новое значение `trigger` запускает одну вспышку.
struct Burst: View {
    let trigger: Int
    var reach: CGFloat = 46

    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var flown = true
    private static let count = 14

    var body: some View {
        ZStack {
            ForEach(0..<Self.count, id: \.self) { index in
                let angle = Double(index) / Double(Self.count) * 2 * .pi + Double(index % 3) * 0.11
                let distance = reach * (index.isMultiple(of: 2) ? 1 : 0.7)
                Capsule()
                    .fill(Theme.colors[index % Theme.colors.count])
                    .frame(width: 9, height: 4)
                    .rotationEffect(.radians(angle))
                    .scaleEffect(flown ? 0.1 : 1)
                    .offset(x: flown ? cos(angle) * distance : 0, y: flown ? sin(angle) * distance : 0)
            }
        }
        .opacity(flown ? 0 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _ in play() }
    }

    private func play() {
        guard !calm else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { flown = false }
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.55)) { flown = true }
        }
    }
}

/// Сияние новой вкладки: разгорается один раз и замирает, чтобы не тратить заряд.
struct AuroraGlow: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isSettled) private var isSettled
    @State private var lit = false

    var body: some View {
        GeometryReader { area in
            let width = area.size.width
            ZStack {
                Theme.background
                blob(Theme.colors[0], 0.42, size: width * 1.5).position(x: width * 0.18, y: width * 0.02)
                blob(Theme.colors[2], 0.24, size: width * 1.2).position(x: width * 0.92, y: width * 0.06)
                blob(Theme.colors[4], 0.24, size: width * 1.1).position(x: width * 0.70, y: width * 0.22)
            }
            .frame(width: width, height: area.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onAppear {
            Motion.enter(instantly: calm || isSettled, .easeOut(duration: 1.4)) { lit = true }
        }
    }

    private func blob(_ color: Color, _ strength: Double, size: CGFloat) -> some View {
        let alpha = scheme == .dark ? strength : strength * 0.6
        return RadialGradient(
            colors: [color.opacity(alpha), color.opacity(alpha * 0.4), .clear], center: .center, startRadius: 0, endRadius: size / 2
        )
        .frame(width: size, height: size)
        .scaleEffect(lit ? 1 : 0.7)
        .opacity(lit ? 1 : 0)
        .offset(y: lit ? 0 : -80)
    }
}
