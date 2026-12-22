import CoreLocation
import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var storeManager: StoreManager
    @EnvironmentObject private var locationManager: LocationManager
    @ObservedObject private var adhanPlayer = AdhanPlayer.shared

    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.emerald.rawValue
    @State private var notificationsEnabled = NotificationSettings.isEnabled
    @State private var usesAdhan = NotificationSettings.usesAdhan
    @State private var disabledPrayers = NotificationSettings.disabledPrayers
    @State private var notificationMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                notificationSection
                proSection
                themeSection
                Section("tip.section") { TipJarView() }
                aboutSection
            }
            .navigationTitle(Text("settings.title"))
            .task {
                await NotificationManager.migrateIfNeeded()
                notificationsEnabled = NotificationSettings.isEnabled
                await warnIfPermissionRevoked()
            }
        }
    }

    // MARK: - Bildirimler

    private var notificationSection: some View {
        Section {
            Toggle("settings.notifications.toggle", isOn: Binding(
                get: { notificationsEnabled },
                set: { setNotifications($0) }
            ))

            if let notificationMessage {
                Text(notificationMessage).font(.footnote).foregroundStyle(.orange)
            }

            if notificationsEnabled {
                Picker("settings.notifications.sound", selection: $usesAdhan) {
                    Text("settings.notifications.sound_adhan").tag(true)
                    Text("settings.notifications.sound_short").tag(false)
                }
                .onChange(of: usesAdhan) { _, value in
                    NotificationSettings.usesAdhan = value
                    reschedule()
                }

                if usesAdhan {
                    Button {
                        if adhanPlayer.isPlaying { adhanPlayer.stop() } else { adhanPlayer.play(preview: true) }
                    } label: {
                        Label(
                            adhanPlayer.isPlaying ? "common.stop" : "settings.notifications.preview",
                            systemImage: adhanPlayer.isPlaying ? "stop.fill" : "play.fill"
                        )
                    }
                }

                DisclosureGroup("settings.notifications.prayers") {
                    ForEach(Prayer.allCases, id: \.self) { prayer in
                        Toggle(prayer.localizedName, isOn: Binding(
                            get: { !disabledPrayers.contains(prayer.rawValue) },
                            set: { isOn in
                                if isOn { disabledPrayers.remove(prayer.rawValue) } else { disabledPrayers.insert(prayer.rawValue) }
                                NotificationSettings.disabledPrayers = disabledPrayers
                                reschedule()
                            }
                        ))
                    }
                }
            }
        } header: {
            Text("settings.notifications.section")
        } footer: {
            Text(notificationsEnabled && usesAdhan ? "settings.notifications.sound_note" : "settings.notifications.privacy_note")
        }
    }

    private func setNotifications(_ isOn: Bool) {
        notificationMessage = nil
        guard isOn else {
            notificationsEnabled = false
            NotificationSettings.isEnabled = false
            NotificationManager.cancelAll()
            return
        }
        notificationsEnabled = true
        Task { @MainActor in
            guard await NotificationManager.requestPermission() else {
                notificationsEnabled = false
                notificationMessage = NSLocalizedString("settings.notifications.permission_denied", comment: "")
                return
            }
            NotificationSettings.isEnabled = true
            if locationManager.location == nil {
                // Konum gelince ContentView planı kendisi kurar.
                notificationMessage = NSLocalizedString("settings.notifications.location_pending", comment: "")
            } else {
                reschedule()
            }
        }
    }

    private func reschedule() {
        guard NotificationSettings.isEnabled, let location = locationManager.location else { return }
        NotificationManager.reschedule(for: location)
    }

    private func warnIfPermissionRevoked() async {
        guard notificationsEnabled else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        if settings.authorizationStatus == .denied {
            notificationMessage = NSLocalizedString("settings.notifications.permission_denied", comment: "")
        }
    }

    // MARK: - Kıble Pro

    private var proSection: some View {
        Section("settings.pro.section") {
            if storeManager.isProActive {
                Label(
                    storeManager.hasLifetime ? "settings.pro.active_lifetime" : "settings.pro.active",
                    systemImage: "checkmark.seal.fill"
                )
                .foregroundStyle(.green)
                Text("settings.pro.widget_howto").font(.footnote).foregroundStyle(.secondary)
                if !storeManager.hasLifetime {
                    Text("settings.pro.manage").font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                ProOfferView()
            }
        }
    }

    private var themeSection: some View {
        Section("theme.section") {
            ForEach(AppTheme.allCases) { theme in
                let locked = !theme.isFree && !storeManager.isProActive
                Button {
                    themeRaw = theme.rawValue
                } label: {
                    HStack {
                        Circle().fill(theme.color).frame(width: 24, height: 24)
                        Text(theme.name).foregroundStyle(Color.primary)
                        Spacer()
                        if locked {
                            Text("Pro").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                            Image(systemName: "lock.fill").foregroundStyle(.secondary)
                        } else if theme == .active(raw: themeRaw, isPro: storeManager.isProActive) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                .disabled(locked)
            }
        }
    }

    // MARK: - Hakkında

    private var aboutSection: some View {
        Section("settings.about.section") {
            LabeledContent("settings.about.version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
            Link("settings.about.privacy", destination: URL(string: "https://miktat5535.github.io/kiblebul-privacy-policy/")!)
            Link("settings.pro.eula", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            Text("settings.about.adhan_credit").font(.footnote).foregroundStyle(.secondary)
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(StoreManager())
        .environmentObject(LocationManager())
}
