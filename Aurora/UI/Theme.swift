import SwiftUI
import UIKit

/// Те же цвета, что у Aurora для Windows.
enum Theme {
    static let background = dynamic(dark: 0x07050F, light: 0xF8F6FD)
    static let chrome = dynamic(dark: 0x0C0917, light: 0xFFFFFF)
    static let panel = dynamic(dark: 0x120E22, light: 0xFFFFFF)
    static let text = dynamic(dark: 0xF5F2FD, light: 0x0E0F14)
    static let secondary = dynamic(dark: 0xB7AFCF, light: 0x5C6272)
    static let tertiary = dynamic(dark: 0x9289AE, light: 0x666C7B)
    static let accent = dynamic(dark: 0x9D78FF, light: 0x6D3BF0)
    static let mint = dynamic(dark: 0x4FE3B0, light: 0x087A52)
    static let danger = dynamic(dark: 0xFF6B63, light: 0xC9343A)
    static let fill = tint(dark: 0.065, light: 0.05)
    static let fillStrong = tint(dark: 0.11, light: 0.085)
    static let line = tint(dark: 0.10, light: 0.09)

    static let colors: [Color] = [0xA55CFF, 0x6F55FF, 0x3E7BFF, 0x4FA8FF, 0x4FE3B0].map { Color(UIColor(hex: $0)) }
    static let gradient = LinearGradient(colors: [colors[0], colors[2], colors[4]], startPoint: .leading, endPoint: .trailing)
    /// Белый текст на полной «авроре» не читается, поэтому кнопка берёт её тёмную часть.
    static let button = LinearGradient(
        colors: [Color(UIColor(hex: 0x7442F5)), Color(UIColor(hex: 0x5A28DB))], startPoint: .top, endPoint: .bottom)

    /// Onest: крупные заголовки — heavy, заголовки — bold, названия и кнопки — semibold, подписи — medium, текст — regular.
    /// Растёт вместе с размером текста в «Настройках».
    static func font(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .custom(face(weight), size: size(style), relativeTo: style)
    }

    /// Буквы внутри значков: им расти некуда.
    static func badge(_ size: CGFloat) -> Font { .custom(face(.bold), fixedSize: size) }

    static func face(_ weight: Font.Weight) -> String {
        switch weight {
        case .heavy: return "Onest-ExtraBold"
        case .bold: return "Onest-Bold"
        case .semibold: return "Onest-SemiBold"
        case .medium: return "Onest-Medium"
        default: return "Onest-Regular"
        }
    }

    private static func size(_ style: Font.TextStyle) -> CGFloat {
        #if targetEnvironment(macCatalyst)
        switch style {
        case .largeTitle: return 40
        case .title2: return 25
        case .title3: return 19
        case .headline: return 15
        case .subheadline: return 13
        case .footnote: return 12
        case .caption: return 11
        default: return 14
        }
        #else
        switch style {
        case .largeTitle: return 36
        case .title2: return 25
        case .title3: return 20
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        default: return 17
        }
        #endif
    }

    private static func dynamic(dark: UInt32, light: UInt32) -> Color {
        Color(UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) })
    }

    private static func tint(dark: CGFloat, light: CGFloat) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0xA892FF).withAlphaComponent(dark * 1.25) : UIColor(hex: 0x101117).withAlphaComponent(light) })
    }
}

extension ThemeMode {
    var scheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Motion {
    static let quick = Animation.easeOut(duration: 0.15)
    static let panel = Animation.spring(response: 0.36, dampingFraction: 0.86)
    /// Полёт страницы в карточку и листание вкладок: без отскока, иначе видны края.
    static let zoom = Animation.spring(response: zoomTime, dampingFraction: 1)
    static let zoomTime = 0.4
    static let swap = Animation.spring(response: 0.3, dampingFraction: 1)
}

private struct Soften: ViewModifier {
    let scale: CGFloat
    let blur: CGFloat
    let opacity: Double

    func body(content: Content) -> some View { content.scaleEffect(scale).blur(radius: blur).opacity(opacity) }
}

/// Значок, который меняется на месте: старый растворяется, новый вырастает.
struct SwapIcon: View {
    let name: String
    @Environment(\.accessibilityReduceMotion) private var calm

    private static let morph = AnyTransition.modifier(
        active: Soften(scale: 0.25, blur: 4, opacity: 0), identity: Soften(scale: 1, blur: 0, opacity: 1))

    var body: some View {
        ZStack { Image(systemName: name).id(name).transition(calm ? .opacity : Self.morph) }
            .animation(Motion.swap, value: name)
    }
}

/// Страница уже была на экране и вернулась: появляться заново ей незачем.
private struct SettledKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isSettled: Bool {
        get { self[SettledKey.self] }
        set { self[SettledKey.self] = newValue }
    }
}

extension Motion {
    /// Появление экрана. `instantly` показывает его сразу готовым, даже если вокруг идёт другая анимация.
    static func enter(instantly: Bool, _ animation: Animation, _ change: () -> Void) {
        guard instantly else { return withAnimation(animation, change) }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still, change)
    }
}

/// Появление по очереди: блок всплывает и становится резким.
private struct Arrive: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.isSettled) private var isSettled
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: shown || calm ? 0 : 4)
            .offset(y: shown || calm ? 0 : 12)
            .onAppear { Motion.enter(instantly: isSettled, .easeOut(duration: 0.4).delay(calm ? 0 : delay)) { shown = true } }
    }
}

extension View {
    func arrive(after delay: Double = 0) -> some View { modifier(Arrive(delay: delay)) }
}

/// Нажатие одинаково во всей программе.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var calm

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !calm ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

struct PrimaryLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(Theme.font(.body, .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .frame(minHeight: 46)
            .background(Theme.button, in: Capsule())
            .shadow(color: Theme.colors[0].opacity(0.35), radius: 14, y: 6)
    }
}

/// Знак Aurora — дуга северного сияния.
struct WaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
        var path = Path()
        path.move(to: point(0, 1))
        path.addCurve(to: point(0.5, 0), control1: point(0.263, 1), control2: point(0.289, 0))
        path.addCurve(to: point(1, 1), control1: point(0.711, 0), control2: point(0.737, 1))
        return path
    }
}

struct Wave: View {
    var size: CGFloat = 22
    var drawn: CGFloat = 1

    var body: some View {
        WaveShape()
            .trim(from: 0, to: drawn)
            .stroke(Theme.gradient, style: StrokeStyle(lineWidth: size * 0.12, lineCap: .round))
            .frame(width: size, height: size * 0.63)
            .accessibilityHidden(true)
    }
}

/// Сайт узнают по букве: цвет закреплён за именем.
struct SiteBadge: View {
    let host: String
    var size: CGFloat = 44
    /// У плиток буква и цвет свои: соседние не должны совпадать.
    var letter: String?
    var tint: Int?

    static let palette: [(UInt32, UInt32)] = [
        (0xFF8DC0, 0xC93A70), (0xF0A04A, 0xB5600B), (0x8A7BFF, 0x5B45F2), (0x3FAEEA, 0x0F6FB0), (0x35BD96, 0x0E7A63), (0x6F7690, 0x3C4152),
    ]

    private var colors: [Color] {
        let sum = host.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let pair = Self.palette[(tint ?? sum) % Self.palette.count]
        return [Color(UIColor(hex: pair.0)), Color(UIColor(hex: pair.1))]
    }

    var body: some View {
        Text((letter ?? String(host.prefix(1))).uppercased())
            .font(Theme.badge(size * 0.42))
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}
