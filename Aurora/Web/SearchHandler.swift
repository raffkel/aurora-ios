import Foundation
import WebKit

/// Отдаёт движку страницы `aurora://search`. Для WebKit это обычные страницы, поэтому «Назад», жесты и сохранение вкладок работают сами.
@MainActor
final class SearchHandler: NSObject, WKURLSchemeHandler {
    static let shared = SearchHandler()
    private static let freshness: TimeInterval = 600
    private static let cacheLimit = 40

    private struct Saved {
        let date: Date
        let items: [SearchItem]
        let answer: SearchAnswer?
    }

    /// Выдача по запросу: возврат с сайта не должен искать заново. Живёт только в памяти.
    private var cache: [String: Saved] = [:]
    private var running: [ObjectIdentifier: Task<Void, Never>] = [:]

    /// Картинки последней выдачи по запросу — для просмотра, даже если она уже устарела.
    func images(for query: SearchQuery) -> [SearchItem] {
        cache[SearchScope.images.rawValue + " " + query.text]?.items ?? []
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        // Чужой сайт не может встроить поиск в себя: отвечаем только своей странице.
        guard let url = task.request.url, task.request.mainDocumentURL?.scheme == SearchQuery.scheme else {
            task.didFailWithError(URLError(.noPermissionsToReadFile))
            return
        }
        if let font = SearchStyle.fonts.first(where: { url.lastPathComponent == $0 + ".ttf" }) {
            sendFont(font, url, task)
        } else if let query = SearchQuery(url) {
            let key = ObjectIdentifier(task)
            running[key] = Task { [weak self] in await self?.answer(query, url, task, key) }
        } else {
            task.didFailWithError(URLError(.badURL))
        }
    }

    /// После этого обращаться к задаче нельзя: WebKit закроет программу.
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {
        running.removeValue(forKey: ObjectIdentifier(task))?.cancel()
    }

    private func answer(_ query: SearchQuery, _ url: URL, _ task: WKURLSchemeTask, _ key: ObjectIdentifier) async {
        guard running[key] != nil else { return }
        send(head: "text/html; charset=utf-8", url, task)
        task.didReceive(Data(SearchPage.head(query).utf8))
        let refresh = task.request.cachePolicy == .reloadIgnoringLocalCacheData
        let body = await results(query, refresh: refresh)
        guard running.removeValue(forKey: key) != nil else { return }
        task.didReceive(Data(body.utf8))
        task.didFinish()
    }

    private func results(_ query: SearchQuery, refresh: Bool) async -> String {
        let key = query.scope.rawValue + " " + query.text
        if !refresh, let saved = cache[key], -saved.date.timeIntervalSinceNow < Self.freshness {
            return SearchPage.results(query, saved.items, answer: saved.answer)
        }
        do {
            // Ответ из Википедии ищется одновременно с выдачей и только во «Всём».
            async let answer = Self.answer(for: query)
            let items = try await Search.find(query)
            let found = await answer
            if cache.count >= Self.cacheLimit { cache = [:] }
            if !items.isEmpty { cache[key] = Saved(date: Date(), items: items, answer: found) }
            return SearchPage.results(query, items, answer: found)
        } catch {
            return SearchPage.failure(query, error as? SearchProblem ?? .unreadable)
        }
    }

    private static func answer(for query: SearchQuery) async -> SearchAnswer? {
        guard query.scope == .web, !query.isPanel else { return nil }
        return await Answers.find(query.text, load: Search.fetch)
    }

    private func sendFont(_ name: String, _ url: URL, _ task: WKURLSchemeTask) {
        guard let file = Bundle.main.url(forResource: name, withExtension: "ttf"), let data = try? Data(contentsOf: file) else {
            log.error("нет шрифта \(name, privacy: .public)")
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        send(head: "font/ttf", url, task)
        task.didReceive(data)
        task.didFinish()
    }

    private func send(head type: String, _ url: URL, _ task: WKURLSchemeTask) {
        let fields = ["Content-Type": type, "Cache-Control": "no-store", "Access-Control-Allow-Origin": "*"]
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: fields)
        task.didReceive(response ?? URLResponse(url: url, mimeType: nil, expectedContentLength: -1, textEncodingName: "utf-8"))
    }
}
