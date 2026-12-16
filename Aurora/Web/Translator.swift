import Foundation
import WebKit

enum Translation: Equatable {
    case off, busy, on
}

/// Перевод страницы на русский, как на компьютере: бесплатный переводчик Google, без ключа.
/// Со страницы берётся только текст, разметка не меняется. Оригинал хранится рядом
/// и возвращается одной кнопкой.
@MainActor
enum Translator {
    private static let batchChars = 4000
    private static let batchPieces = 100
    private static let pauses: [UInt64] = [1_000_000_000, 3_000_000_000, 8_000_000_000]
    private static let endpoint = "https://translate.googleapis.com/translate_a/t?client=gtx&sl=auto&tl=ru"
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    /// «Перевести» на непереведённой странице и «Показать оригинал» на переведённой.
    static func toggle(_ tab: Tab, browser: Browser) {
        guard let view = tab.webView, tab.search == nil else { return }
        if tab.translation != .off {
            tab.translationRun += 1
            tab.translation = .off
            view.evaluateJavaScript("window.__auroraTranslate?.restore()")
            return
        }
        if tab.isPrivate {
            browser.show("В приватной вкладке перевод выключен: текст страницы ушёл бы переводчику Google")
            return
        }
        tab.translationRun += 1
        let run = tab.translationRun
        tab.translation = .busy
        Task { await translate(tab, view, run, browser) }
    }

    private static func translate(_ tab: Tab, _ view: WKWebView, _ run: Int, _ browser: Browser) async {
        let pieces: [[Any]]
        do {
            pieces = try await view.evaluateJavaScript(collect) as? [[Any]] ?? []
        } catch {
            finish(tab, run, "Страницу не получилось перевести", browser)
            return
        }
        let texts = pieces.compactMap { item -> (Int, String)? in
            guard item.count == 2, let index = item[0] as? Int, let text = item[1] as? String else { return nil }
            return (index, text)
        }
        if texts.isEmpty {
            finish(tab, run, "На странице нечего переводить", browser)
            return
        }
        for batch in batches(texts) {
            guard tab.translationRun == run else { return }
            do {
                let done = try await translateBatch(batch.map(\.1))
                guard tab.translationRun == run, done.count == batch.count else { continue }
                let pairs = zip(batch, done).map { [$0.0.0, $0.1] as [Any] }
                guard let json = try? JSONSerialization.data(withJSONObject: pairs), let list = String(data: json, encoding: .utf8) else { continue }
                _ = try? await view.evaluateJavaScript("window.__auroraTranslate?.apply(\(list)); true")
                if tab.translationRun == run { tab.translation = .on }
            } catch {
                finish(tab, run, (error as? TranslateError)?.text ?? "Переводчик не отвечает. Проверьте интернет", browser)
                return
            }
        }
        if tab.translationRun == run { tab.translation = .on }
    }

    private static func finish(_ tab: Tab, _ run: Int, _ problem: String, _ browser: Browser) {
        guard tab.translationRun == run else { return }
        tab.translation = .off
        browser.show(problem)
    }

    private static func batches(_ pieces: [(Int, String)]) -> [[(Int, String)]] {
        var all: [[(Int, String)]] = []
        var batch: [(Int, String)] = []
        var chars = 0
        for piece in pieces {
            if !batch.isEmpty, chars + piece.1.count > batchChars || batch.count >= batchPieces {
                all.append(batch)
                batch = []
                chars = 0
            }
            chars += piece.1.count
            batch.append(piece)
        }
        if !batch.isEmpty { all.append(batch) }
        return all
    }

    private enum TranslateError: Error {
        case busy, unreadable
        var text: String {
            switch self {
            case .busy: return "Переводчик просит подождать. Попробуйте через минуту"
            case .unreadable: return "Переводчик ответил непонятно. Попробуйте ещё раз"
            }
        }
    }

    private static func translateBatch(_ texts: [String]) async throws -> [String] {
        guard let url = URL(string: endpoint) else { throw TranslateError.unreadable }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = texts.map { URLQueryItem(name: "q", value: $0) }
        // В форме «+» значит пробел: сам плюс нужно закодировать.
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        var waits = pauses.makeIterator()
        while true {
            let status: Int
            let data: Data
            do {
                let (body, response) = try await session.data(for: request)
                data = body
                status = (response as? HTTPURLResponse)?.statusCode ?? 0
            } catch {
                guard let wait = waits.next() else { throw error }
                try? await Task.sleep(nanoseconds: wait)
                continue
            }
            if status == 429 || (500...504).contains(status) {
                guard let wait = waits.next() else { throw status == 429 ? TranslateError.busy : URLError(.badServerResponse) }
                try? await Task.sleep(nanoseconds: wait)
                continue
            }
            guard (200..<300).contains(status), let done = parse(data) else { throw TranslateError.unreadable }
            return done
        }
    }

    /// Ответ переводчика: `[["перевод","en"], …]` или `["перевод", …]`.
    static func parse(_ data: Data) -> [String]? {
        guard let list = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else { return nil }
        var out: [String] = []
        for item in list {
            if let text = item as? String {
                out.append(text)
            } else if let parts = item as? [Any], let text = parts.first as? String {
                out.append(text)
            } else {
                return nil
            }
        }
        return out
    }

    /// Собирает непереведённый текст страницы: сначала то, что на экране, потом остальное.
    private static let collect = #"""
    (() => {
    const S = window.__auroraTranslate ??= (() => {
      const s = { nodes: [], orig: [], seen: new WeakSet() };
      const edges = (text) => text.match(/^(\s*)[\s\S]*?(\s*)$/);
      s.apply = (pieces) => {
        for (const [i, text] of pieces) {
          const node = s.nodes[i];
          if (!node || typeof text !== 'string') continue;
          const [, lead, tail] = edges(s.orig[i]);
          node.nodeValue = lead + text + tail;
        }
      };
      s.restore = () => {
        s.nodes.forEach((node, i) => { node.nodeValue = s.orig[i]; });
        Object.assign(s, { nodes: [], orig: [], seen: new WeakSet() });
      };
      return s;
    })();
    const SKIP = 'script,style,noscript,template,code,pre,kbd,samp,var,textarea,svg,math,[translate=no],.notranslate,[contenteditable=""],[contenteditable=true]';
    const walker = document.createTreeWalker(document.body ?? document.documentElement, NodeFilter.SHOW_TEXT, {
      acceptNode: (node) => !S.seen.has(node) && node.nodeValue.trim().length > 1 && /\p{L}/u.test(node.nodeValue)
        && !node.parentElement?.closest(SKIP) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT,
    });
    const near = [], far = [];
    let chars = 0;
    for (let node; chars < 150000 && (node = walker.nextNode());) {
      S.seen.add(node);
      const i = S.nodes.push(node) - 1;
      S.orig.push(node.nodeValue);
      const text = node.nodeValue.trim().replace(/\s+/g, ' ').slice(0, 2000);
      chars += text.length;
      const box = node.parentElement.getBoundingClientRect();
      const visible = box.width > 0 && box.bottom > -300 && box.top < innerHeight * 1.5;
      (visible ? near : far).push([i, text]);
    }
    return near.concat(far);
    })()
    """#
}
