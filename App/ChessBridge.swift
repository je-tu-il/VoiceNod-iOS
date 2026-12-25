import SwiftUI
import WebKit

/// Relie MetaChess (page web embarquée) au micro et à la voix natifs.
@MainActor
final class ChessBridge: NSObject, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
    weak var model: AppModel?

    static let hints: [String] = {
        let pieces = ["cavalier", "fou", "tour", "dame", "roi", "pion"]
        let squares = "abcdefgh".flatMap { f in (1...8).map { "\(f)\($0)" } }
        return pieces + ["petit roque", "grand roque", "prend"] + squares
    }()

    private(set) lazy var webView: WKWebView = {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(BundleSchemeHandler(), forURLScheme: "metachess")
        config.allowsInlineMediaPlayback = true
        config.userContentController.addUserScript(
            WKUserScript(source: Self.shim, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController.add(self, name: "voicenod")
        let v = WKWebView(frame: .zero, configuration: config)
        v.uiDelegate = self
        v.navigationDelegate = self
        v.isOpaque = false
        v.backgroundColor = UIColor(red: 0.043, green: 0.071, blue: 0.125, alpha: 1)
        v.load(URLRequest(url: URL(string: "metachess://app/index.html")!))
        return v
    }()

    /// Remplace les API vocales de Safari, absentes ou peu fiables dans une app.
    private static let shim = """
    (() => {
      const post = m => webkit.messageHandlers.voicenod.postMessage(m);
      try { delete Navigator.prototype.mediaSession; } catch (e) {}
      let current = null;
      class Recognition {
        start() { current = this; post({ type: 'listen' }); }
        stop() { post({ type: 'stop' }); }
        abort() { post({ type: 'stop' }); }
      }
      window.SpeechRecognition = window.webkitSpeechRecognition = Recognition;
      window.__voicenodResult = alts => {
        const r = current; current = null;
        if (!r) return;
        if (alts.length) {
          const res = alts.map(t => ({ transcript: t })); res.isFinal = true;
          r.onresult && r.onresult({ results: [res], resultIndex: 0 });
        } else r.onerror && r.onerror({ error: "rien n'a été entendu" });
        r.onend && r.onend();
      };
      Object.defineProperty(window, 'speechSynthesis', { configurable: true, value: {
        speak: u => post({ type: 'say', text: u.text }), cancel: () => post({ type: 'hush' }) } });
      const click = HTMLAnchorElement.prototype.click;
      HTMLAnchorElement.prototype.click = function () {
        if (!this.download) return click.call(this);
        fetch(this.href).then(r => r.text()).then(text => post({ type: 'share', name: this.download, text }));
      };
    })();
    """

    func pressVoice() {
        webView.evaluateJavaScript("document.querySelector('#tab-play.on') && document.getElementById('voiceBtn').click(); null")
    }

    func deliver(_ alternatives: [String]) {
        Task {
            _ = try? await webView.callAsyncJavaScript("window.__voicenodResult(alts)", arguments: ["alts": alternatives],
                                                       in: nil, contentWorld: .page)
        }
    }

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String, let model else { return }
        switch type {
        case "listen": model.begin(chess: true)
        case "stop": model.stopListening()
        case "say": if let t = body["text"] as? String, !t.isEmpty { model.speaker.say(t) }
        case "hush": model.speaker.hush()
        case "share":
            guard let text = body["text"] as? String else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("metachess-parties.pgn")
            if (try? Data(text.utf8).write(to: url)) != nil { model.share = SharePayload(items: [url]) }
        default: break
        }
    }

    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame f: WKFrameInfo, completionHandler done: @escaping (Bool) -> Void) {
        guard let host = w.window?.rootViewController, host.presentedViewController == nil else { done(false); return }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Annuler", style: .cancel) { _ in done(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .destructive) { _ in done(true) })
        host.present(alert, animated: true)
    }

    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.reload() }
}

/// Sert la page depuis l'app : les modules JS et le WebAssembly refusent `file://`.
private final class BundleSchemeHandler: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, let base = Bundle.main.resourceURL?.appendingPathComponent("ChessWeb") else {
            task.didFailWithError(URLError(.badURL)); return
        }
        let file = base.appendingPathComponent(url.path).standardizedFileURL
        guard file.path.hasPrefix(base.standardizedFileURL.path), let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let types = ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8", "wasm": "application/wasm"]
        let headers = ["Content-Type": types[file.pathExtension] ?? "application/octet-stream", "Content-Length": "\(data.count)"]
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!)
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

struct ChessView: UIViewRepresentable {
    let bridge: ChessBridge
    func makeUIView(context: Context) -> WKWebView { bridge.webView }
    func updateUIView(_ v: WKWebView, context: Context) {}
}
