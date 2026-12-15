import SwiftUI

/// Картинки из выдачи и та, с которой начали смотреть.
struct Gallery: Identifiable, Equatable {
    let id = UUID()
    var items: [SearchItem]
    var start: Int
}

extension Browser {
    func showImages(_ items: [SearchItem], at index: Int) {
        guard items.indices.contains(index) else { return }
        gallery = Gallery(items: items, start: index)
    }

    /// Уходит на сайт картинки в той же вкладке, как на компьютере.
    func visitImage(_ item: SearchItem) {
        gallery = nil
        open(item.url)
    }

    func downloadImage(_ item: SearchItem) {
        guard let file = item.full ?? item.image else { return }
        (active ?? newTab()).download(file)
    }
}

/// Просмотр картинки: большая картинка, листание вбок, «Скачать» и «Перейти на сайт».
struct ImageViewer: View {
    @ObservedObject var browser: Browser
    let gallery: Gallery
    @State private var index: Int
    @Environment(\.accessibilityReduceMotion) private var calm

    init(browser: Browser, gallery: Gallery) {
        self.browser = browser
        self.gallery = gallery
        _index = State(initialValue: gallery.start)
    }

    private var item: SearchItem { gallery.items[min(index, gallery.items.count - 1)] }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(gallery.items.indices, id: \.self) { number in
                    Picture(item: gallery.items[number]).tag(number)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            VStack(spacing: 0) {
                top
                Spacer()
                bottom
            }
        }
        .overlay(alignment: .top) { DownloadCardView(browser: browser).padding(.top, 60) }
        .sheet(item: $browser.preview) { FilePreview(file: $0.url).ignoresSafeArea() }
        .preferredColorScheme(.dark)
        .animation(calm ? nil : Motion.quick, value: index)
    }

    private var top: some View {
        HStack {
            Button { browser.gallery = nil } label: { Image(systemName: "xmark") }
                .font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                .frame(width: 44, height: 44).background(.ultraThinMaterial, in: Circle())
                .accessibilityLabel("Закрыть")
            Spacer()
            Text("\(index + 1) из \(gallery.items.count)").font(Theme.font(.subheadline, .semibold)).monospacedDigit()
                .foregroundColor(.white).padding(.horizontal, 14).frame(height: 36).background(.ultraThinMaterial, in: Capsule())
        }
        .padding(.horizontal, 16).padding(.top, 8)
    }

    private var bottom: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(Theme.font(.headline)).foregroundColor(.white).lineLimit(2)
                Text(Address.host(item.url)).font(Theme.font(.footnote)).foregroundColor(.white.opacity(0.7)).lineLimit(1)
            }
            .id(index)
            .transition(.opacity)
            HStack(spacing: 10) {
                Button { browser.downloadImage(item) } label: { Label("Скачать", systemImage: "arrow.down.to.line") }
                    .buttonStyle(ViewerButton(main: false))
                Button { browser.visitImage(item) } label: { Label("Перейти на сайт", systemImage: "arrow.up.right") }
                    .buttonStyle(ViewerButton(main: true))
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 12).padding(.bottom, 8)
    }
}

/// Одна картинка: сначала превью из выдачи, затем — целиком, когда загрузится.
private struct Picture: View {
    let item: SearchItem

    var body: some View {
        AsyncImage(url: Self.large(item), transaction: Transaction(animation: Motion.quick)) { phase in
            switch phase {
            case .success(let image): image.resizable().scaledToFit()
            default:
                AsyncImage(url: item.image) { thumb in thumb.resizable().scaledToFit() } placeholder: { ProgressView().tint(.white) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(item.title)
    }

    /// Оригинал на Викискладе весит мегабайты: для экрана берём то же превью в 1280 точек.
    static func large(_ item: SearchItem) -> URL? {
        guard let thumb = item.image?.absoluteString, thumb.contains("/480px-") else { return item.full ?? item.image }
        return URL(string: thumb.replacingOccurrences(of: "/480px-", with: "/1280px-"))
    }
}

private struct ViewerButton: ButtonStyle {
    let main: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(.subheadline, .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(main ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color.white.opacity(0.14)), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
