import Combine
import UIKit
import WebKit

/// Одна вкладка. Движок создаётся, только когда вкладку открывают, и его можно выгрузить.
@MainActor
final class Tab: NSObject, ObservableObject, Identifiable {
    let id = UUID()
    let isPrivate: Bool
    weak var browser: Browser?

    /// `nil` — новая вкладка с сиянием.
    @Published var url: URL?
    @Published var title = ""
    @Published var progress = 0.0
    @Published var isLoading = false
    /// Сайт ещё ничего не прислал: вместо него заставка.
    @Published private(set) var isOpening = false
    /// Номер перехода, для которого показана заставка.
    private var opening = 0
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var problem: PageProblem?
    @Published var snapshot: UIImage?
    @Published private(set) var webView: WKWebView?
    /// Перевод страницы на русский: выключен, идёт или готов.
    @Published var translation: Translation = .off
    /// Номер текущего перевода: ответ для прежней страницы отбрасывается.
    var translationRun = 0

    private var watchers: Set<AnyCancellable> = []

    init(url: URL? = nil, title: String = "", isPrivate: Bool = false) {
        self.url = url
        self.title = title
        self.isPrivate = isPrivate
    }

    var displayTitle: String {
        guard let url else { return "Новая вкладка" }
        if let search { return search.text }
        return title.isEmpty ? Address.host(url) : title
    }

    /// Запрос, если открыта страница поиска Aurora.
    var search: SearchQuery? { SearchQuery(url) }

    /// Что стоит в адресной строке, когда её открывают.
    var editText: String { search?.text ?? url?.absoluteString ?? "" }

    // MARK: Переходы

    func open(_ target: URL) {
        problem = nil
        url = target
        title = ""
        snapshot = nil
        opening += 1
        isOpening = SearchQuery(target) == nil
        load(target)
    }

    /// Загружает страницу, которая была сохранена или выгружена.
    func wake() {
        guard webView == nil, let url else { return }
        opening += 1
        isOpening = search == nil
        load(url)
    }

    /// Скачивает файл по адресу так же, как ссылку со страницы: с карточкой и просмотром.
    func download(_ target: URL) {
        guard let webView, let browser else { return }
        webView.startDownload(using: URLRequest(url: target)) { $0.delegate = browser }
    }

    private func load(_ target: URL) {
        let view = ensureWebView()
        if target.isFileURL { view.loadFileURL(target, allowingReadAccessTo: target.deletingLastPathComponent()) } else { view.load(URLRequest(url: target)) }
    }

    func reload() {
        guard let url else { return }
        // После ошибки у движка нет страницы, которую можно обновить.
        if problem != nil || webView?.url == nil { open(url) } else { webView?.reload() }
    }

    /// За страницей ошибки ждёт прежний сайт: движок с него и не уходил.
    var hidesPage: Bool { problem != nil && webView?.url != nil }

    func goBack() {
        if hidesPage {
            url = webView?.url
            title = webView?.title ?? ""
            problem = nil
        } else {
            webView?.goBack()
        }
    }

    func goForward() {
        problem = nil
        webView?.goForward()
    }

    func unload() {
        guard webView != nil, !isLoading else { return }
        drop()
    }

    func close() {
        webView?.stopLoading()
        drop()
    }

    private func drop() {
        watchers = []
        webView?.navigationDelegate = nil
        webView?.uiDelegate = nil
        webView?.removeFromSuperview()
        webView = nil
        isLoading = false
        isOpening = false
        canGoBack = false
        canGoForward = false
    }

    func takeSnapshot() {
        guard let webView, url != nil, problem == nil, webView.bounds.width > 0 else { return }
        let settings = WKSnapshotConfiguration()
        settings.snapshotWidth = 360
        webView.takeSnapshot(with: settings) { [weak self] image, _ in
            if let image { self?.snapshot = image }
        }
    }

    // MARK: Движок

    /// Окну, которое открыла страница, нужны настройки от самой страницы.
    func adopt(_ configuration: WKWebViewConfiguration) -> WKWebView {
        // Иначе правила блокировки были бы общими с вкладкой, которая открыла окно.
        configuration.userContentController = WKUserContentController()
        return makeWebView(configuration)
    }

    private func ensureWebView() -> WKWebView {
        if let webView { return webView }
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = true
        configuration.websiteDataStore = isPrivate ? Browser.privateData : .default()
        #if targetEnvironment(macCatalyst)
        // Без этого сайты принимают движок за неизвестный и показывают урезанные страницы.
        configuration.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15"
        configuration.preferences.isElementFullscreenEnabled = true
        #endif
        configuration.setURLSchemeHandler(SearchHandler.shared, forURLScheme: SearchQuery.scheme)
        return makeWebView(configuration)
    }

    private func makeWebView(_ configuration: WKWebViewConfiguration) -> WKWebView {
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = true
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isFindInteractionEnabled = true
        // На Mac страницу не тянут пальцем, а сам UIRefreshControl там роняет программу.
        #if !targetEnvironment(macCatalyst)
        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(pulled(_:)), for: .valueChanged)
        view.scrollView.refreshControl = refresh
        #endif
        watch(view)
        webView = view
        applyRules(for: url)
        return view
    }

    // MARK: Масштаб и поиск по странице

    private static let zooms: ClosedRange<CGFloat> = 0.5...3

    /// `nil` возвращает обычный размер.
    func zoom(by factor: CGFloat?) {
        guard let webView else { return }
        webView.pageZoom = factor.map { min(max(webView.pageZoom * $0, Self.zooms.lowerBound), Self.zooms.upperBound) } ?? 1
    }

    func findOnPage() { webView?.findInteraction?.presentFindNavigator(showingReplace: false) }

    @objc private func pulled(_ control: UIRefreshControl) {
        reload()
        control.endRefreshing()
    }

    private func watch(_ view: WKWebView) {
        view.publisher(for: \.title).sink { [weak self] title in
            guard let self, let title, !title.isEmpty else { return }
            self.title = title
            self.browser?.titleChanged(self)
        }.store(in: &watchers)
        view.publisher(for: \.url).sink { [weak self] url in
            guard let self, let url, self.problem == nil, url.scheme != "about" else { return }
            self.url = url
        }.store(in: &watchers)
        view.publisher(for: \.estimatedProgress).sink { [weak self] in self?.progress = $0 }.store(in: &watchers)
        view.publisher(for: \.isLoading).sink { [weak self] in self?.isLoading = $0 }.store(in: &watchers)
        view.publisher(for: \.canGoBack).sink { [weak self] in self?.canGoBack = $0 }.store(in: &watchers)
        view.publisher(for: \.canGoForward).sink { [weak self] in self?.canGoForward = $0 }.store(in: &watchers)
    }

    /// Правила блокировки включаются и выключаются для каждого сайта отдельно.
    func applyRules(for target: URL?) {
        guard let webView, let browser else { return }
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        controller.removeAllUserScripts()
        guard browser.isGuarded(target) else { return }
        for rules in browser.blocker.rules { controller.add(rules) }
        controller.addUserScript(AdScripts.youtube)
    }
}

// MARK: - Навигация

extension Tab: WKNavigationDelegate {
    private static let pageSchemes: Set<String> = ["http", "https", "about", "data", "blob"]

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let target = action.request.url else { return .cancel }
        if action.shouldPerformDownload { return .download }
        let scheme = target.scheme?.lowercased() ?? ""
        if scheme == SearchQuery.scheme {
            // Строка запроса на странице поиска открывает адресную строку программы.
            if target.absoluteString == SearchPage.editURL, SearchQuery(webView.url) != nil { browser?.editRequests.send() }
            if let index = SearchPage.imageIndex(target), let query = SearchQuery(webView.url) {
                browser?.showImages(SearchHandler.shared.images(for: query), at: index)
            }
            return SearchQuery(target) != nil && action.targetFrame?.isMainFrame == true ? .allow : .cancel
        }
        // Файл с диска открывает только сам человек, сайту он недоступен.
        if target.isFileURL { return url?.isFileURL == true ? .allow : .cancel }
        guard Self.pageSchemes.contains(scheme) else {
            // Звонок, почта или чужая программа — только если человек сам нажал на ссылку.
            if action.navigationType == .linkActivated { _ = await UIApplication.shared.open(target) }
            return .cancel
        }
        if action.targetFrame?.isMainFrame == true { applyRules(for: target) }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        response.canShowMIMEType ? .allow : .download
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = browser
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = browser
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        problem = nil
        translationRun += 1
        translation = .off
        if isOpening { revealWhenPainted(webView) }
        if let committed = webView.url, committed.scheme != "about" { url = committed }
    }

    /// Первый ответ сайта — ещё не картинка. Заставка ждёт, пока на странице что-то появится, но не дольше трёх секунд.
    private func revealWhenPainted(_ webView: WKWebView) {
        let current = opening
        webView.callAsyncJavaScript(Self.waitForPaint, in: nil, in: .defaultClient) { [weak self] result in
            // Ошибка — страницу сменила другая: ждём её или конца срока.
            guard case .success = result, let self, let view = self.webView else { return }
            // Снимок готов, только когда страница дошла до экрана, а не просто нарисована внутри движка.
            let settings = WKSnapshotConfiguration()
            settings.snapshotWidth = 360
            view.takeSnapshot(with: settings) { [weak self] image, _ in
                guard let self, current == self.opening else { return }
                if let image { self.snapshot = image }
                self.reveal(current)
            }
        }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.paintLimit)
            self?.reveal(current)
        }
    }

    /// Заставку нового перехода старая страница не трогает.
    private func reveal(_ number: Int) {
        if number == opening { isOpening = false }
    }

    private static let paintLimit: UInt64 = 3_000_000_000
    private static let waitForPaint = """
        await new Promise(done => {
            const painted = () => performance.getEntriesByName('first-contentful-paint').length > 0;
            const check = () => painted() ? done() : setTimeout(check, 50);
            check();
        });
        return true;
        """

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        browser?.visited(self)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        fail(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fail(error)
    }

    private func fail(_ error: Error) {
        // Отменённый переход не убирает заставку, если следом уже начался другой.
        if webView?.isLoading != true { isOpening = false }
        guard let found = PageProblem(error) else { return }
        let failed = (error as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL
        problem = found
        if let failed { url = failed }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Системе не хватило памяти. Открытую страницу возвращаем сразу, остальные — когда понадобятся.
        if browser?.activeID == id { webView.reload() } else { drop() }
    }
}

// MARK: - Окна и вопросы страниц

extension Tab: WKUIDelegate {
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        browser?.openPopup(from: self, configuration: configuration, url: action.request.url)
    }

    func webViewDidClose(_ webView: WKWebView) {
        browser?.close(self)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        _ = await ask(message, frame: frame, cancel: false)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await ask(message, frame: frame, cancel: true) != nil
    }

    func webView(
        _ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo
    ) async -> String? {
        await ask(prompt, frame: frame, cancel: true, field: defaultText ?? "")
    }

    /// Ответ человека; `nil` — отказ. Страница обязана получить ответ, даже если окно показать негде.
    private func ask(_ message: String, frame: WKFrameInfo, cancel: Bool, field: String? = nil) async -> String? {
        guard browser?.activeID == id, let presenter = UIApplication.shared.topController else { return nil }
        return await withCheckedContinuation { continuation in
            let host = frame.securityOrigin.host
            let alert = UIAlertController(title: host.isEmpty ? "Сообщение страницы" : host, message: message, preferredStyle: .alert)
            if let field { alert.addTextField { $0.text = field } }
            if cancel {
                alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in continuation.resume(returning: nil) })
            }
            alert.addAction(UIAlertAction(title: "ОК", style: .default) { [weak alert] _ in
                continuation.resume(returning: alert?.textFields?.first?.text ?? "")
            })
            presenter.present(alert, animated: true)
        }
    }
}

extension UIApplication {
    /// Экран, поверх которого сейчас можно показать окно.
    var topController: UIViewController? {
        let scene = connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top is UIAlertController ? nil : top
    }
}
