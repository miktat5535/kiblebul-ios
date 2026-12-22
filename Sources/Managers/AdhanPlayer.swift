import AVFoundation
import Foundation

/// Ezanı çalar (uygulama açıkken tamamı). Uygulama kapalıyken bildirimin
/// kendi sesi olarak ilk 27 saniyesi çalar — iOS bildirim sesini 30 saniyeyle sınırlar.
///
/// Kayıt: Aaqib Azeez, "The Adhan - Muslim Call to Prayer", Wikimedia Commons, CC0
/// (kamu malı; ticari kullanım serbest).
@MainActor
final class AdhanPlayer: NSObject, ObservableObject {
    static let shared = AdhanPlayer()
    nonisolated static let notificationSoundFile = "adhan_notification.caf"

    @Published private(set) var isPlaying = false
    private var player: AVAudioPlayer?

    /// - Parameter preview: Ayarlar'daki "Ezanı dinle" sessiz modda da duyulur;
    ///   vakit girince kendiliğinden çalan ezan ise sessiz anahtarına uyar.
    func play(preview: Bool) {
        guard let url = Bundle.main.url(forResource: "adhan_full", withExtension: "m4a") else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(preview ? .playback : .soloAmbient, mode: .default)
            try session.setActive(true)
            let newPlayer = try AVAudioPlayer(contentsOf: url)
            newPlayer.delegate = self
            player = newPlayer
            isPlaying = newPlayer.play()
        } catch {
            stop()
        }
    }

    func stop() {
        player?.stop()
        player = nil
        isPlaying = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

extension AdhanPlayer: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}
