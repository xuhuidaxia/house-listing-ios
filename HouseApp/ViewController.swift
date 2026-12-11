import UIKit
import WebKit
import UserNotifications
import AVFoundation

class ViewController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler {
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
        // 网页 → 原生：绑定聊天会话（后台轮询用）与发送通知
        configuration.userContentController.add(self, name: "houseapp")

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
        // 只清页面资源缓存，保留 Cookies / LocalStorage，避免清除缓存后被登出、需要重新登录
        let dataStore = WKWebsiteDataStore.default()
        dataStore.removeData(ofTypes: [WKWebsiteDataTypeDiskCache,
                                       WKWebsiteDataTypeMemoryCache],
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
        // 层级/分级分享统一以微信卡片形式呈现：微信只对「单个纯 URL」抓取页面 og
        // （标题/描述/红色房子封面）。若把 title 作为独立文本项一起传入，微信会当成
        // 纯文本链接，不出卡片。与安卓 EXTRA_TEXT 只发链接的口径保持一致。
        // 卡片上的标题/描述由页面 og 标签提供，无需额外文本项。
        let item: Any
        if let url = URL(string: link), url.scheme != nil {
            item = url
        } else {
            item = link
        }
        let controller = UIActivityViewController(activityItems: [item], applicationActivities: nil)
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

// MARK: - 网页桥：绑定会话 / 后台补通知

extension ViewController {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "houseapp",
              let body = message.body as? [String: Any],
              let cmd = body["cmd"] as? String else { return }

        switch cmd {
        case "bindChat":
            ChatPoller.shared.bind(
                base: body["base"] as? String ?? "",
                sessionId: body["sessionId"] as? String ?? "",
                accessKey: body["accessKey"] as? String ?? "",
                lastId: (body["lastId"] as? NSNumber)?.intValue ?? 0
            )
        case "unbindChat":
            ChatPoller.shared.unbind()
        case "seen":
            ChatPoller.shared.setLastId((body["lastId"] as? NSNumber)?.intValue ?? 0)
        case "notify":
            // 前台由网页自己弹横幅 + 提示音，原生只在后台补一条系统通知
            guard UIApplication.shared.applicationState != .active else { return }
            let title = body["title"] as? String ?? "新消息"
            let text = body["body"] as? String ?? ""
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = String(text.prefix(60))
            content.sound = .default
            UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil),
                withCompletionHandler: nil
            )
        default:
            break
        }
    }
}

// MARK: - 后台轮询：App 切到后台后由原生继续查新回复并发系统通知
// 说明：iOS 只给 App 几十秒后台时间，这段时间内能可靠收到；彻底退出后需 APNs（正式签名 + 服务器推送）。

final class ChatPoller {
    static let shared = ChatPoller()

    private var timer: Timer?
    private var bgTask: UIBackgroundTaskIdentifier = .invalid
    private var base = ""
    private var sessionId = ""
    private var accessKey = ""
    private var lastId = 0
    private var busy = false
    private var badge = 0

    func bind(base: String, sessionId: String, accessKey: String, lastId: Int) {
        self.base = base
        self.sessionId = sessionId
        self.accessKey = accessKey
        if lastId > 0 { self.lastId = max(self.lastId, lastId) }
    }

    func unbind() {
        stop()
        base = ""
        sessionId = ""
        accessKey = ""
    }

    // 网页已读后同步基线，避免切到后台重复推送
    func setLastId(_ id: Int) {
        guard id > 0 else { return }
        lastId = id
    }

    func start() {
        guard !base.isEmpty, !sessionId.isEmpty, !accessKey.isEmpty else { return }
        stop()
        // 静音保活：开着音频后台能力，切到微信/锁屏后进程不会被冻结，才能持续收提醒
        BackgroundKeepAlive.shared.start()
        // 后台续命兜底：万一保活被系统打断，仍有一段时间可查
        bgTask = UIApplication.shared.beginBackgroundTask(withName: "chat-poll") { [weak self] in
            self?.stop()
        }
        let t = Timer(timeInterval: 8, repeats: true) { [weak self] _ in
            self?.poll()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if bgTask != .invalid {
            UIApplication.shared.endBackgroundTask(bgTask)
            bgTask = .invalid
        }
        BackgroundKeepAlive.shared.stop()
        busy = false
    }

    private func poll() {
        guard !busy, !base.isEmpty, !sessionId.isEmpty, !accessKey.isEmpty else { return }
        busy = true
        var comps = URLComponents(string: base + "/.cloud/database/rest/chat_messages")
        comps?.queryItems = [
            URLQueryItem(name: "select", value: "id,content,sender_role,created_at"),
            URLQueryItem(name: "session_id", value: "eq." + sessionId),
            URLQueryItem(name: "sender_role", value: "neq.visitor"),
            URLQueryItem(name: "order", value: "created_at.desc"),
            URLQueryItem(name: "limit", value: "1"),
        ]
        guard let url = comps?.url else { busy = false; return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue(accessKey, forHTTPHeaderField: "x-wb-webapp-access-key")
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self = self else { return }
            self.busy = false
            guard let data = data,
                  let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                  let row = rows.first,
                  let id = (row["id"] as? NSNumber)?.intValue else { return }
            // 第一次只记基线，不把历史消息当新消息推送
            if self.lastId == 0 {
                self.lastId = id
                return
            }
            guard id > self.lastId else { return }
            self.lastId = id
            let body = (row["content"] as? String) ?? "你有一条新消息"
            self.notify(body: body)
        }.resume()
    }

    private func notify(body: String) {
        badge += 1
        let content = UNMutableNotificationContent()
        content.title = "置业顾问回复了你"
        content.body = String(body.prefix(60))
        content.sound = .default
        content.badge = NSNumber(value: badge)
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}

// MARK: - 静音保活
// Info.plist 里声明了 audio 后台能力，这里循环播放一段静音音频，
// 让 App 切到微信/锁屏后仍保持运行，轮询才能继续、通知才能及时弹出。

final class BackgroundKeepAlive {
    static let shared = BackgroundKeepAlive()
    private var player: AVAudioPlayer?

    var isRunning: Bool { return player?.isPlaying ?? false }

    func start() {
        if isRunning { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let p = try AVAudioPlayer(data: Self.silentWav(seconds: 30))
            p.numberOfLoops = -1
            p.volume = 0
            p.prepareToPlay()
            guard p.play() else { return }
            player = p
        } catch {
            // 保活失败不影响通知（只是后台驻留时间变短）
        }
    }

    func stop() {
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    // 现场生成一段 16bit 单声道静音 WAV，不依赖任何音频资源文件
    private static func silentWav(seconds: Int) -> Data {
        let sampleRate = 8000
        let channels = 1
        let bits = 16
        let frames = sampleRate * seconds
        let dataSize = frames * channels * bits / 8
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8))
        u32(UInt32(36 + dataSize))
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8))
        u32(16)
        u16(1)
        u16(UInt16(channels))
        u32(UInt32(sampleRate))
        u32(UInt32(sampleRate * channels * bits / 8))
        u16(UInt16(channels * bits / 8))
        u16(UInt16(bits))
        d.append(contentsOf: Array("data".utf8))
        u32(UInt32(dataSize))
        d.append(Data(count: dataSize))
        return d
    }
}
