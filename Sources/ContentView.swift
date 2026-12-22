import StoreKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var storeManager: StoreManager
    @StateObject private var locationManager = LocationManager()
    @ObservedObject private var adhanPlayer = AdhanPlayer.shared

    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.emerald.rawValue
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @State private var selectedTab = ContentView.initialTab

    private static var initialTab: Int {
        #if DEBUG
        return DemoMode.tab
        #else
        return 0
        #endif
    }

    private var theme: AppTheme { .active(raw: themeRaw, isPro: storeManager.isProActive) }

    var body: some View {
        VStack(spacing: 0) {
            if adhanPlayer.isPlaying { adhanBar }

            TabView(selection: $selectedTab) {
                CompassView()
                    .tabItem { Label("tab.compass", systemImage: "location.north.circle") }.tag(0)
                PrayerTimesView()
                    .tabItem { Label("tab.prayer_times", systemImage: "clock") }.tag(1)
                ImsakiyeView()
                    .tabItem { Label("tab.imsakiye", systemImage: "moon.stars") }.tag(2)
                MosqueMapView()
                    .tabItem { Label("tab.mosques", systemImage: "map") }.tag(3)
                SettingsView()
                    .tabItem { Label("tab.settings", systemImage: "gearshape") }.tag(4)
            }
        }
        .tint(theme.color)
        .environmentObject(locationManager)
        .task {
            await NotificationManager.migrateIfNeeded()
            refreshNotifications()
        }
        .onAppear {
            locationManager.requestPermission()
            askForReviewIfAppropriate()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshNotifications() }
        }
        .onChange(of: locationManager.location?.latitude) { _, _ in refreshNotifications() }
    }

    private var adhanBar: some View {
        HStack {
            Label("adhan.playing", systemImage: "speaker.wave.2.fill")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Button("common.stop") { adhanPlayer.stop() }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.regularMaterial)
    }

    private func refreshNotifications() {
        guard let location = locationManager.location else { return }
        NotificationManager.refresh(for: location)
    }

    /// Uygulamayı en az 3 farklı günde açmış kullanıcıdan, sürüm başına en
    /// fazla bir kez App Store değerlendirmesi ister.
    private func askForReviewIfAppropriate() {
        #if DEBUG
        if DemoMode.isOn { return }
        #endif
        let defaults = UserDefaults.standard
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        var days = Set(defaults.stringArray(forKey: "review.openDays") ?? [])
        days.insert(formatter.string(from: Date()))
        defaults.set(Array(days.sorted().suffix(10)), forKey: "review.openDays")

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard days.count >= 3, defaults.string(forKey: "review.askedVersion") != version else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
            guard !AdhanPlayer.shared.isPlaying else { return }
            defaults.set(version, forKey: "review.askedVersion")
            requestReview()
        }
    }
}

#Preview {
    ContentView().environmentObject(StoreManager())
}
