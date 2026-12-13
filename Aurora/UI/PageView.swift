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

    var body: some View {
        ZStack {
            Theme.background
            if tab.url == nil {
                NewTabView(browser: browser, isPrivate: tab.isPrivate, search: search)
            } else {
                if let webView = tab.webView { WebContainer(webView: webView).opacity(tab.problem == nil ? 1 : 0) }
                if let problem = tab.problem { ProblemView(problem: problem, url: tab.url, retry: tab.reload) }
            }
        }
    }
}

struct ProblemView: View {
    let problem: PageProblem
    let url: URL?
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Wave(size: 72, drawn: 0.72).padding(.bottom, 20)
            Text(problem.title).font(.title2.weight(.semibold)).foregroundColor(Theme.text)
            Text(problem.advice).font(.subheadline).foregroundColor(Theme.secondary)
            Text(Address.host(url)).font(.footnote).foregroundColor(Theme.tertiary).lineLimit(1)
            Button(action: retry) { PrimaryLabel(title: "Открыть снова") }.buttonStyle(PressStyle()).padding(.top, 18)
        }
        .multilineTextAlignment(.center)
        .padding(32)
        .frame(maxWidth: 460, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background(Theme.background)
    }
}
