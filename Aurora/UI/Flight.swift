import SwiftUI
import UIKit

/// Путь страницы в карточку: 0 — во весь экран, 1 — на месте карточки.
struct FlightPath: Equatable {
    let page: CGRect
    let card: CGRect

    static let corner: CGFloat = 18

    func scale(_ progress: CGFloat) -> CGFloat {
        page.width > 0 ? Self.mix(1, card.width / page.width, progress) : 1
    }

    func frame(_ progress: CGFloat) -> CGRect {
        CGRect(
            x: Self.mix(page.minX, card.minX, progress), y: Self.mix(page.minY, card.minY, progress),
            width: page.width * scale(progress), height: Self.mix(page.height, card.height, progress))
    }

    private static func mix(_ from: CGFloat, _ to: CGFloat, _ progress: CGFloat) -> CGFloat { from + (to - from) * progress }
}

/// Снимок страницы, который летит между экраном и карточкой вкладки.
struct Flight: View, Animatable {
    let image: UIImage
    let path: FlightPath
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let scale = path.scale(progress)
        let frame = path.frame(progress)
        let corner = FlightPath.corner * max(0, min(1, progress)) / scale
        Image(uiImage: image).resizable().scaledToFill()
            .frame(width: path.page.width, height: path.page.height, alignment: .top)
            .frame(height: frame.height / scale, alignment: .top)
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: corner, bottomTrailingRadius: corner, style: .continuous))
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: frame.minX, y: frame.minY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Где сейчас лежат карточки. Обычный класс, чтобы прокрутка не перерисовывала сетку.
final class CardFrames {
    var all: [UUID: CGRect] = [:]
}

struct CardFramesKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

@MainActor
enum ScreenShot {
    #if targetEnvironment(macCatalyst)
    private static let cardWidth: CGFloat = 640
    #else
    private static let cardWidth: CGFloat = 360
    #endif

    /// Часть окна, какой её видит человек: вместе с сайтом или новой вкладкой.
    static func take(_ area: CGRect) -> UIImage? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard area.width > 0, area.height > 0, let window = windows.first(where: \.isKeyWindow) else { return nil }
        return UIGraphicsImageRenderer(size: area.size).image { _ in
            window.drawHierarchy(in: window.bounds.offsetBy(dx: -area.minX, dy: -area.minY), afterScreenUpdates: false)
        }
    }

    /// Уменьшенный снимок для карточки: полный занял бы около 10 МБ на каждую вкладку.
    static func small(_ image: UIImage) -> UIImage? {
        guard image.size.width > 0 else { return nil }
        return image.preparingThumbnail(of: CGSize(width: cardWidth, height: image.size.height * cardWidth / image.size.width))
    }
}
