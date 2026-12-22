import CoreLocation
import Foundation

/// Uygulama ile ana ekran aracının (widget) ortak kullandığı küçük veri:
/// son konum ve Kıble Pro durumu. Cihazdan dışarı çıkmaz.
enum SharedStore {
    static let suiteName = "group.com.miktat55.kiblebul"
    private static let defaults = UserDefaults(suiteName: suiteName) ?? .standard

    static var isPro: Bool {
        get { defaults.bool(forKey: "isPro") }
        set { defaults.set(newValue, forKey: "isPro") }
    }

    static var location: CLLocationCoordinate2D? {
        get {
            guard let lat = defaults.object(forKey: "lat") as? Double,
                  let lon = defaults.object(forKey: "lon") as? Double else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        set {
            defaults.set(newValue?.latitude, forKey: "lat")
            defaults.set(newValue?.longitude, forKey: "lon")
        }
    }
}
