import UIKit
import UserNotifications

@main
class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var window: UIWindow?
    private var rootViewController: ViewController?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // 聊天提醒：申请通知权限（锁屏/后台收到顾问回复时弹通知并响铃）
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }

        let window = UIWindow(frame: UIScreen.main.bounds)
        let controller = ViewController()
        rootViewController = controller
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        return true
    }

    // App 在前台时由网页自己弹横幅 + 提示音，系统通知不重复弹
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([])
    }

    // 切到后台：开始轮询新消息（网页 JS 在后台会被系统挂起，改由原生补齐）
    func applicationDidEnterBackground(_ application: UIApplication) {
        ChatPoller.shared.start()
    }

    // 回到前台：停止轮询并清掉图标角标（网页会立刻补拉并提示）
    func applicationWillEnterForeground(_ application: UIApplication) {
        ChatPoller.shared.stop()
        if #available(iOS 16.0, *) {
            UNUserNotificationCenter.current().setBadgeCount(0)
        } else {
            UIApplication.shared.applicationIconBadgeNumber = 0
        }
    }

    func application(
        _ application: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        guard url.scheme == "houseapp" else { return false }
        if url.host == "callback" {
            let target = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "url" })?.value
            if let target = target {
                rootViewController?.loadExternalURL(target)
            }
        }
        return true
    }
}
