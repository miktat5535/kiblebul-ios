import SwiftUI
import UserNotifications

/// Kıble Bul — iOS uygulamasının giriş noktası.
/// Kıble pusulası, namaz vakitleri, Ramazan imsakiyesi, yakındaki camiler ve
/// ezan bildirimleri. Ücretsiz ve reklamsız; Kıble Pro widget ve temaları açar.
@main
struct KibleBulApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var storeManager = StoreManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(storeManager)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// Uygulama açıkken vakit girerse: bildirim yine görünür, ezan seçiliyse tamamı okunur.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let adhan = notification.request.content.userInfo["adhan"] as? Bool ?? false
        if adhan {
            Task { @MainActor in AdhanPlayer.shared.play(preview: false) }
            completionHandler([.banner, .list])
        } else {
            completionHandler([.banner, .list, .sound])
        }
    }
}
