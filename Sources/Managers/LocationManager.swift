import CoreLocation
import Foundation
import WidgetKit

/// Cihazın konumunu ve pusula (manyetik + gerçek kuzey) yönünü yayınlayan
/// tek kaynak. Tüm hesaplamalar cihazda yapılır; konum hiçbir sunucuya
/// gönderilmez (yalnızca cami arama için Overpass API'sine enlem/boylam
/// gönderilir — bkz. Mosque.swift).
@MainActor
final class LocationManager: NSObject, ObservableObject {

    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var location: CLLocationCoordinate2D?
    /// Cihazın yönü, derece. 359° → 1° geçişinde ok tam tur dönmesin diye
    /// kesintisiz biriktirilir (0–360 aralığını aşabilir).
    @Published var heading: CLLocationDirection = 0
    @Published var headingAccuracy: CLLocationDirection = -1

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.headingFilter = 1
        manager.distanceFilter = 50
        authorizationStatus = manager.authorizationStatus
        #if DEBUG
        if DemoMode.isOn {
            manager.delegate = nil
            authorizationStatus = .authorizedWhenInUse
            location = CLLocationCoordinate2D(latitude: 41.0082, longitude: 28.9784)
            heading = DemoMode.heading
            headingAccuracy = 5
        }
        #endif
    }

    func requestPermission() {
        #if DEBUG
        if DemoMode.isOn { return }
        #endif
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            // İzin daha önce verilmişse `locationManagerDidChangeAuthorization`
            // tekrar tetiklenmeyebilir; güncellemeleri burada elle başlatıyoruz.
            start()
        default:
            break
        }
    }

    func start() {
        #if DEBUG
        if DemoMode.isOn { return }
        #endif
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        }
    }

    /// Widget'ın kullandığı konumu yalnızca kayda değer (2 km) değişimde günceller.
    private func shareWithWidget(_ coordinate: CLLocationCoordinate2D) {
        if let old = SharedStore.location,
           CLLocation(latitude: old.latitude, longitude: old.longitude)
            .distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)) < 2000 {
            return
        }
        SharedStore.location = coordinate
        WidgetCenter.shared.reloadAllTimelines()
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
    }
}

extension LocationManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.start()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        Task { @MainActor in
            self.location = coordinate
            self.shareWithWidget(coordinate)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        // trueHeading, konum servisleri açık ve doğruysa gerçek kuzeye göre;
        // değilse manyetik kuzeye göre yönü kullanır.
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor in
            let step = (value - self.heading).truncatingRemainder(dividingBy: 360)
            self.heading += step > 180 ? step - 360 : (step < -180 ? step + 360 : step)
            self.headingAccuracy = newHeading.headingAccuracy
        }
    }

    /// Pusula sapmışsa iOS'un kendi "8 çizin" kalibrasyon ekranını göster.
    nonisolated func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { true }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Sessizce yut — konum alınamazsa ekran kullanıcıya izin/GPS uyarısı gösterir.
    }
}
