import CoreLocation
import Foundation
import UserNotifications

/// Kullanıcının bildirim tercihleri (kalıcı).
enum NotificationSettings {
    private static let defaults = UserDefaults.standard

    static var isEnabled: Bool {
        get { defaults.bool(forKey: "notif.enabled") }
        set { defaults.set(newValue, forKey: "notif.enabled") }
    }

    /// Bildirim sesi ezan mı (varsayılan), kısa sistem sesi mi?
    static var usesAdhan: Bool {
        get { defaults.object(forKey: "notif.adhan") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "notif.adhan") }
    }

    /// Bildirimi kapatılmış vakitler. Güneş bir namaz vakti olmadığından başta kapalıdır.
    static var disabledPrayers: Set<String> {
        get { Set(defaults.stringArray(forKey: "notif.disabled") ?? [Prayer.sunrise.rawValue]) }
        set { defaults.set(Array(newValue), forKey: "notif.disabled") }
    }
}

/// Vakit bildirimlerini cihazda önceden planlar.
///
/// iOS bir uygulamaya en fazla 64 bekleyen bildirim izni verir; bu yüzden
/// yaklaşık 12 gün ileriye plan yapılır ve uygulama her açıldığında plan
/// yenilenir. Uygulama bu süre boyunca hiç açılmazsa son bildirim,
/// kullanıcıdan uygulamayı açmasını ister — bildirimler sessizce kesilmez.
@MainActor
enum NotificationManager {
    private static var lastPlan: (coordinate: CLLocationCoordinate2D, date: Date)?

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func cancelAll() {
        lastPlan = nil
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    /// 1.3 ve öncesi, anahtarın durumunu saklamıyordu. Bekleyen bildirimi olan
    /// kullanıcı bildirimleri açmış demektir; tercihini koru.
    static func migrateIfNeeded() async {
        guard UserDefaults.standard.object(forKey: "notif.enabled") == nil else { return }
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        NotificationSettings.isEnabled = pending.contains { $0.identifier.hasPrefix("ezan-") }
    }

    /// Uygulama öne geldiğinde ve konum değiştiğinde çağrılır; gereksizse iş yapmaz.
    static func refresh(for coordinate: CLLocationCoordinate2D) {
        guard NotificationSettings.isEnabled else { return }
        if let lastPlan,
           Date().timeIntervalSince(lastPlan.date) < 6 * 3600,
           CLLocation(latitude: lastPlan.coordinate.latitude, longitude: lastPlan.coordinate.longitude)
            .distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)) < 5000 {
            return
        }
        reschedule(for: coordinate)
    }

    static func reschedule(for coordinate: CLLocationCoordinate2D) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let disabled = NotificationSettings.disabledPrayers
        let enabledCount = Prayer.allCases.filter { !disabled.contains($0.rawValue) }.count
        lastPlan = (coordinate, Date())
        guard enabledCount > 0 else { return }

        let calendar = Calendar(identifier: .gregorian)
        let now = Date()
        let days = min(14, 60 / enabledCount)
        var lastDate: Date?

        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let times = PrayerTimeCalculator.calculate(for: day, at: coordinate) else { continue }
            for item in times.namedTimes where item.date > now && !disabled.contains(item.prayer.rawValue) {
                schedule(prayer: item.prayer, at: item.date, center: center)
                lastDate = item.date
            }
        }

        if let lastDate {
            let content = UNMutableNotificationContent()
            content.title = NSLocalizedString("notification.title", comment: "")
            content.body = NSLocalizedString("notification.reopen", comment: "")
            content.sound = .default
            add(content, id: "yenile", at: lastDate.addingTimeInterval(3600), center: center)
        }
    }

    private static func schedule(prayer: Prayer, at date: Date, center: UNUserNotificationCenter) {
        let content = UNMutableNotificationContent()
        content.title = NSLocalizedString("notification.title", comment: "")
        content.body = String(format: NSLocalizedString("notification.body", comment: ""), prayer.localizedName)

        // Güneş doğarken ezan okunmaz.
        let adhan = NotificationSettings.usesAdhan && prayer != .sunrise
        content.sound = adhan
            ? UNNotificationSound(named: UNNotificationSoundName(AdhanPlayer.notificationSoundFile))
            : .default
        content.userInfo = ["adhan": adhan]
        add(content, id: "ezan-\(prayer.rawValue)-\(Int(date.timeIntervalSince1970))", at: date, center: center)
    }

    private static func add(_ content: UNNotificationContent, id: String, at date: Date, center: UNUserNotificationCenter) {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
