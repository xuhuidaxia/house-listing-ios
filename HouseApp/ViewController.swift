import UIKit
import WebKit

class ViewController: UIViewController, WKNavigationDelegate {
    private static let startURL = "https://house-listing-87842.app.workbuddy.host/?sharecode=JEJNFY5DUA"

    private var webView: WKWebView!
    private var didStartRemoteLoad = false

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptEnabled = true
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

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
            self?.loadRemote()
        }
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
        if navigationAction.request.url?.scheme == "houseapp" {
            decisionHandler(.cancel)
            loadRemote()
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showLocalPage(title: "加载失败", message: "无法连接房源服务，请检查网络后重试。\(error.localizedDescription)", isError: true)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showLocalPage(title: "加载失败", message: "房源页面加载失败，请检查网络后重试。", isError: true)
    }
}
