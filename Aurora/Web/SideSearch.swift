import Combine
import UIKit
import WebKit

/// Поиск сбоку: своя выдача, которая остаётся на месте, пока открываются сайты.
@MainActor
final class SideSearch: NSObject, ObservableObject {
    @Published var isOpen = false
    @Published var text = ""
    @Published private(set) var hasResults = false
    weak var browser: Browser?

    private(set) lazy var webView: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(SearchHandler.shared, forURLScheme: SearchQuery.scheme)
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.isOpaque = false
        view.backgroundColor = .clear
        return view
    }()

    func search(_ input: String) {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        if let url = Address.url(from: query) {
            open(url)
            return
        }
        text = query
        hasResults = true
        // Новый запрос остаётся в том же разделе.
        let scope = SearchQuery(webView.url)?.scope ?? .web
        if let url = SearchQuery(text: query, scope: scope, isPanel: true).url { webView.load(URLRequest(url: url)) }
    }

    private func open(_ url: URL) {
        isOpen = false
        browser?.open(url)
    }
}

extension SideSearch: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let target = action.request.url else { return .cancel }
        if SearchQuery(target) != nil { return .allow }
        if action.navigationType == .linkActivated, ["http", "https"].contains(target.scheme?.lowercased()) { open(target) }
        return .cancel
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }
}
