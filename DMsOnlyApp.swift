import SwiftUI
import WebKit

// MARK: - App entry

@main
struct DMsOnlyApp: App {
    var body: some Scene {
        WindowGroup {
            InstagramDMView()
                .ignoresSafeArea(.container, edges: .bottom)
        }
    }
}

// MARK: - WebView wrapper locked to Instagram DMs

struct InstagramDMView: UIViewRepresentable {
    static let inboxURL = URL(string: "https://www.instagram.com/direct/inbox/")!

    // Instagram paths we allow (DMs + login/security flows). Everything else bounces to the inbox.
    static let allowedPrefixes = [
        "/direct", "/accounts", "/challenge", "/login", "/two_factor",
        "/consent", "/auth_platform", "/oauth", "/api", "/graphql", "/ajax", "/web"
    ]

    static func isInstagramHost(_ host: String?) -> Bool {
        guard let h = host?.lowercased() else { return false }
        return h == "instagram.com" || h.hasSuffix(".instagram.com")
    }

    static func isLoginHelperHost(_ host: String?) -> Bool {
        guard let h = host?.lowercased() else { return false }
        return h == "facebook.com" || h.hasSuffix(".facebook.com")
            || h == "meta.com" || h.hasSuffix(".meta.com")
    }

    static func isAllowedInstagramURL(_ url: URL) -> Bool {
        let path = url.path
        return allowedPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    // Best-effort: hide Home / Reels / Explore links in the mobile web nav bar.
    static let hideNavCSS = """
    (function() {
      var css = 'a[href="/"], a[href^="/reels"], a[href^="/explore"] { display: none !important; }';
      var s = document.createElement('style');
      s.textContent = css;
      (document.head || document.documentElement).appendChild(s);
    })();
    """

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()            // persistent: stays logged in
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = .all

        let script = WKUserScript(source: Self.hideNavCSS,
                                  injectionTime: .atDocumentEnd,
                                  forMainFrameOnly: true)
        config.userContentController.addUserScript(script)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent =
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic

        // Pull to refresh
        let refresh = UIRefreshControl()
        refresh.addTarget(context.coordinator,
                          action: #selector(Coordinator.handleRefresh(_:)),
                          for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        context.coordinator.webView = webView

        // Instagram is a single-page app: tapping nav items changes the URL
        // without a real navigation, so watch the URL and bounce back to the inbox.
        context.coordinator.urlObservation = webView.observe(\.url, options: [.new]) { wv, _ in
            guard let url = wv.url, InstagramDMView.isInstagramHost(url.host) else { return }
            if !InstagramDMView.isAllowedInstagramURL(url) {
                wv.load(URLRequest(url: InstagramDMView.inboxURL))
            }
        }

        webView.load(URLRequest(url: Self.inboxURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    // MARK: Coordinator

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var webView: WKWebView?
        var urlObservation: NSKeyValueObservation?

        @objc func handleRefresh(_ sender: UIRefreshControl) {
            webView?.reload()
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            // Subframes (embedded stuff, captchas) are fine.
            if navigationAction.targetFrame?.isMainFrame == false {
                decisionHandler(.allow)
                return
            }

            let host = url.host

            if InstagramDMView.isInstagramHost(host) {
                if InstagramDMView.isAllowedInstagramURL(url) {
                    decisionHandler(.allow)
                } else {
                    // Feed, reels, explore, profiles, etc. -> back to inbox
                    decisionHandler(.cancel)
                    webView.load(URLRequest(url: InstagramDMView.inboxURL))
                }
                return
            }

            // Needed for "Log in with Facebook" flows
            if InstagramDMView.isLoginHelperHost(host) {
                decisionHandler(.allow)
                return
            }

            // Anything else (links people send you) opens in Safari
            if url.scheme == "http" || url.scheme == "https" {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
        }

        // target="_blank" links: route through the same rules in this webview
        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                if InstagramDMView.isInstagramHost(url.host),
                   InstagramDMView.isAllowedInstagramURL(url) {
                    webView.load(navigationAction.request)
                } else if !InstagramDMView.isInstagramHost(url.host),
                          url.scheme == "http" || url.scheme == "https" {
                    UIApplication.shared.open(url)
                }
            }
            return nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.scrollView.refreshControl?.endRefreshing()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            webView.scrollView.refreshControl?.endRefreshing()
        }

        func webView(_ webView: WKWebView,
                     didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            webView.scrollView.refreshControl?.endRefreshing()
        }
    }
}
