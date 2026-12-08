import UIKit
import WebKit

class ViewController: UIViewController, WKNavigationDelegate {
    private static let startURL = "https://house-listing-87842.app.workbuddy.host/?sharecode=JEJNFY5DUA"

    private var webView: WKWebView!
    private var didStartRemoteLoad = false
    private var pendingExternalURL: String?

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptEnabled = true
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let nativeFlag = WKUserScript(
            source: "window.__houseappNative = true;",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        configuration.userContentController.addUserScript(nativeFlag)

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.backgroundColor = UIColor(red: 0.96, green: 0.97, blue: 0.98, alpha: 1.0)
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        showLocalPage(title: "房源信息", message: "正在加载，请稍候…", isError: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self = self else { return }
            if let pending = self.pendingExternalURL {
                self.pendingExternalURL = nil
                self.loadExternalURL(pending)
            } else {
                self.loadRemote()
            }
        }
    }

    func loadExternalURL(_ urlString: String) {
        guard !urlString.isEmpty else { return }
        guard isViewLoaded else {
            pendingExternalURL = urlString
            return
        }
        guard let url = URL(string: urlString) else { return }
        didStartRemoteLoad = true
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
    }

    private func loadRemote() {
        didStartRemoteLoad = true
        guard let url = URL(string: Self.startURL) else {
            showLocalPage(title: "地址无效", message: "房源地址配置有误，请联系制作方。", isError: true)
            return
        }
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
    }

    private func showLocalPage(title: String, message: String, isError: Bool) {
        let retry = isError ? "<button onclick=\"location.href='houseapp://reload'\">重新加载</button>" : ""
        let html = """
        <!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        body{margin:0;background:#f5f7fa;color:#1f2329;font-family:-apple-system,"PingFang SC","Microsoft YaHei",sans-serif}
        .wrap{min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px}
        .card{background:#fff;border-radius:16px;padding:36px 28px;max-width:420px;width:100%;text-align:center;box-shadow:0 6px 22px rgba(31,35,41,.06)}
        h1{font-size:22px;margin:0 0 12px}p{color:#86909c;font-size:14px;line-height:1.7;margin:0 0 20px}
        button{background:#1677ff;color:#fff;border:none;border-radius:10px;padding:12px 26px;font-size:15px}
        .spin{width:32px;height:32px;border:4px solid #e5e6eb;border-top-color:#1677ff;border-radius:50%;margin:0 auto 18px;animation:s .8s linear infinite}
        @keyframes s{to{transform:rotate(360deg)}}
        </style></head><body><div class="wrap"><div class="card">
        \(isError ? "" : "<div class=\"spin\"></div>")
        <h1>\(title)</h1><p>\(message)</p>\(retry)
        </div></div></body></html>
        """
        webView.loadHTMLString(html, baseURL: nil)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        if url.scheme == "houseapp" {
            decisionHandler(.cancel)
            handleHouseAppURL(url)
            return
        }

        if url.scheme == "tel" {
            decisionHandler(.cancel)
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return
        }

        decisionHandler(.allow)
    }

    private func handleHouseAppURL(_ url: URL) {
        switch url.host {
        case "reload":
            loadRemote()
        case "call":
            guard let phone = queryValue(from: url, key: "phone"), !phone.isEmpty,
                  let telURL = URL(string: "tel:\(phone)") else { return }
            UIApplication.shared.open(telURL, options: [:], completionHandler: nil)
        case "share":
            let title = queryValue(from: url, key: "title") ?? "房源信息"
            let link = queryValue(from: url, key: "url") ?? Self.startURL
            share(title: title, link: link)
        case "callback":
            if let target = queryValue(from: url, key: "url") {
                loadExternalURL(target)
            }
        case "clearcache":
            clearWebCache()
        default:
            break
        }
    }

    private func clearWebCache() {
        let dataStore = WKWebsiteDataStore.default()
        dataStore.removeData(ofTypes: [WKWebsiteDataTypeDiskCache,
                                       WKWebsiteDataTypeMemoryCache,
                                       WKWebsiteDataTypeCookies,
                                       WKWebsiteDataTypeLocalStorage,
                                       WKWebsiteDataTypeSessionStorage,
                                       WKWebsiteDataTypeWebSQLDatabases,
                                       WKWebsiteDataTypeIndexedDBDatabases],
                             modifiedSince: Date(timeIntervalSince1970: 0)) { [weak self] in
            DispatchQueue.main.async {
                self?.loadRemote()
            }
        }
    }

    private func queryValue(from url: URL, key: String) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        return components.queryItems?.first(where: { $0.name == key })?.value
    }

    private func share(title: String, link: String) {
        var items: [Any] = [title]
        if let url = URL(string: link) {
            items.append(url)
        } else {
            items.append(link)
        }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        present(controller, animated: true, completion: nil)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showLocalPage(title: "加载失败", message: "无法连接房源服务，请检查网络后重试。\(error.localizedDescription)", isError: true)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showLocalPage(title: "加载失败", message: "房源页面加载失败，请检查网络后重试。", isError: true)
    }
}
