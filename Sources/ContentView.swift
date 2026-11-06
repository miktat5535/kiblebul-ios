import StoreKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var storeManager: StoreManager
    @EnvironmentObject private var adsManager: AdsManager
    @StateObject private var locationManager = LocationManager()

    @State private var didShowLaunchInterstitial = false
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        // ÖNEMLİ: Banner reklam, TabView'in ÜZERİNE bindirilmez.
        //
        // Daha önce `.safeAreaInset(edge: .bottom)` ile TabView'e ekleniyordu.
        // SwiftUI bu durumda banner'ı sekme çubuğunun tam üstüne, onu
        // kaplayacak şekilde yerleştiriyor; reklam hiç yüklenmese bile
        // (boş bir UIView olarak) sekme çubuğuna gelen tüm dokunuşları
        // yutuyordu. Sonuç: yalnızca ilk sekme (Pusula) görünüyor, hiçbir
        // sekmeye basılamıyordu. Banner'ı VStack ile sekme çubuğunun ALTINA
        // alarak bu çakışma tamamen ortadan kalkar.
        VStack(spacing: 0) {
            // Pusula, Namaz Vakitleri, Kamera (AR) ve Camiler sekmeleri
            // ücretsiz kullanıcılar için ortak bir günlük kullanım hakkı
            // havuzunu paylaşır (bkz. `UsageGatedContainer`,
            // `DailyUsageLimiter`). Ayarlar sekmesi bu sınıra dahil değildir
            // — abone olma/geri yükleme her zaman erişilebilir olmalı.
            TabView {
                UsageGatedContainer { CompassView() }
                    .tabItem { Label("tab.compass", systemImage: "location.north.circle") }

                UsageGatedContainer { PrayerTimesView() }
                    .tabItem { Label("tab.prayer_times", systemImage: "clock") }

                UsageGatedContainer { CameraARView() }
                    .tabItem { Label("tab.camera", systemImage: "camera") }

                UsageGatedContainer { MosqueMapView() }
                    .tabItem { Label("tab.mosques", systemImage: "map") }

                SettingsView()
                    .tabItem { Label("tab.settings", systemImage: "gearshape") }
            }

            BannerAdView(show: !storeManager.isProActive)
        }
        .environmentObject(locationManager)
        .onAppear {
            locationManager.requestPermission()
            showLaunchInterstitialOnce()
            askForReviewIfAppropriate()
        }
        .onChange(of: storeManager.isProActive) { _, isPro in
            adsManager.updateProStatus(isPro)
        }
    }

    /// Uygulamayı en az 3 farklı günde açmış kullanıcıdan, sürüm başına en
    /// fazla bir kez App Store değerlendirmesi ister (Apple ayrıca yılda 3
    /// gösterimle sınırlar). Mağazada değerlendirme sayısı görünürlüğü artırır.
    private func askForReviewIfAppropriate() {
        let defaults = UserDefaults.standard
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let today = formatter.string(from: Date())

        var days = Set(defaults.stringArray(forKey: "review.openDays") ?? [])
        days.insert(today)
        defaults.set(Array(days.sorted().suffix(10)), forKey: "review.openDays")

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard days.count >= 3, defaults.string(forKey: "review.askedVersion") != version else { return }
        defaults.set(version, forKey: "review.askedVersion")

        // Açılış reklamıyla çakışmasın diye biraz geç gösterilir.
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
            requestReview()
        }
    }

    /// Kullanıcı isteği: açılışta AdMob geçiş (interstitial) reklamı.
    /// Aynı oturumda yalnızca bir kez tetiklenir; `AdsManager` içindeki
    /// sıklık sınırı (varsayılan 4 saat) ayrıca açılışlar arasında da uygulanır.
    private func showLaunchInterstitialOnce() {
        guard !didShowLaunchInterstitial else { return }
        didShowLaunchInterstitial = true

        // Reklamın, ilk ekran tamamen göründükten hemen sonra çıkması için
        // kısa bir gecikme — aniden üstüne binmesin diye.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            let rootViewController = UIApplication.shared.connectedScenes
                .compactMap { ($0 as? UIWindowScene)?.keyWindow }
                .first?.rootViewController
            adsManager.showInterstitialIfAppropriate(from: rootViewController)
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(StoreManager())
        .environmentObject(AdsManager())
        .environmentObject(DailyUsageLimiter())
}
