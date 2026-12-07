import UIKit
import WebKit

class ViewController: UIViewController, WKNavigationDelegate {
    private static let startURL = "https://house-listing-87842.app.workbuddy.host/?sharecode=JEJNFY5DUA"

    private var webView: WKWebView!

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptEnabled = true
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        if let url = URL(string: Self.startURL) {
            webView.load(URLRequest(url: url))
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let alert = UIAlertController(
            title: "加载失败",
            message: error.localizedDescription,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "重试", style: .default) { [weak self] _ in
            guard let self = self, let url = URL(string: Self.startURL) else { return }
            self.webView.load(URLRequest(url: url))
        })
        present(alert, animated: true)
    }
}
