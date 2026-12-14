import SwiftUI
import WebKit

/// Показывает движок открытой вкладки. Сам движок живёт во вкладке и переживает переключения.
struct WebContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ host: UIView, context: Context) {
        guard webView.superview !== host else { return }
        host.subviews.forEach { $0.removeFromSuperview() }
        webView.frame = host.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(webView)
    }
}

struct PageView: View {
    @ObservedObject var browser: Browser
    @ObservedObject var tab: Tab
    let search: () -> Void
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            Theme.background
            if tab.url == nil {
                NewTabView(browser: browser, isPrivate: tab.isPrivate, search: search)
            } else {
                if let webView = tab.webView { WebContainer(webView: webView).opacity(tab.problem == nil ? 1 : 0) }
                if tab.isOpening, tab.problem == nil {
                    OpeningView(url: tab.url).transition(calm ? .opacity : .opacity.combined(with: .scale(scale: 1.06)))
                }
                if let problem = tab.problem { ProblemView(problem: problem, url: tab.url, retry: tab.reload) }
            }
        }
        .clipped()
        .animation(.easeOut(duration: 0.35), value: tab.isOpening)
    }
}

struct ProblemView: View {
    let problem: PageProblem
    let url: URL?
    let retry: () -> Void
    @State private var drawn: CGFloat = 0

    var body: some View {
        VStack(spacing: 10) {
            // Дуга не доходит до конца, как и страница.
            Wave(size: 72, drawn: drawn).padding(.bottom, 20).onAppear { withAnimation(.easeOut(duration: 0.9)) { drawn = 0.72 } }
            Text(problem.title).font(Theme.font(.title2, .heavy)).tracking(-0.5).foregroundColor(Theme.text)
            Text(problem.advice).font(Theme.font(.subheadline)).foregroundColor(Theme.secondary)
            Text(Address.host(url)).font(Theme.font(.footnote)).foregroundColor(Theme.tertiary).lineLimit(1)
            Button(action: retry) { PrimaryLabel(title: "Открыть снова") }.buttonStyle(PressStyle()).padding(.top, 18)
        }
        .multilineTextAlignment(.center)
        .padding(32)
        .arrive()
        .frame(maxWidth: 460, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background(Theme.background)
    }
}
