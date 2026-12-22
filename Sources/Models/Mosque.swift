import CoreLocation
import Foundation
import MapKit

/// OpenStreetMap Overpass API'sinden gelen bir cami kaydı.
struct Mosque: Identifiable, Equatable {
    let id: Int64
    let name: String
    let coordinate: CLLocationCoordinate2D
    var distanceKm: Double = 0

    static func == (lhs: Mosque, rhs: Mosque) -> Bool { lhs.id == rhs.id }
}

/// Yakındaki camileri Overpass API (OpenStreetMap) üzerinden çeken servis.
///
/// Herkese açık ve ücretsizdir; hesap veya API anahtarı gerekmez. Sunucu zaman
/// zaman yanıt vermediği için o durumda Apple Haritalar aramasına geçilir.
enum OverpassMosqueService {

    private static let endpoint = URL(string: "https://overpass-api.de/api/interpreter")!

    static func fetchNearbyMosques(center: CLLocationCoordinate2D) async throws -> [Mosque] {
        do {
            return try await fetchFromOverpass(center: center)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return try await fetchFromAppleMaps(center: center)
        }
    }

    private static func fetchFromAppleMaps(center: CLLocationCoordinate2D) async throws -> [Mosque] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = Locale.current.language.languageCode == .turkish ? "cami" : "mosque"
        request.resultTypes = .pointOfInterest
        request.region = MKCoordinateRegion(center: center, latitudinalMeters: 8000, longitudinalMeters: 8000)
        let origin = CLLocation(latitude: center.latitude, longitude: center.longitude)
        let items = try await MKLocalSearch(request: request).start().mapItems
        return items.enumerated().compactMap { index, item -> Mosque? in
            let coordinate = item.placemark.coordinate
            let distance = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                .distance(from: origin) / 1000
            guard distance <= 10 else { return nil }
            let name = item.name ?? NSLocalizedString("mosque.unnamed", comment: "İsimsiz Cami")
            return Mosque(id: Int64(-1 - index), name: name, coordinate: coordinate, distanceKm: distance)
        }
        .sorted { $0.distanceKm < $1.distanceKm }
    }

    /// `center` etrafında `radiusMeters` yarıçapında dinî bina (cami) arar.
    private static func fetchFromOverpass(
        center: CLLocationCoordinate2D,
        radiusMeters: Int = 5000
    ) async throws -> [Mosque] {
        let query = """
        [out:json][timeout:12];
        (
          node["amenity"="place_of_worship"]["religion"="muslim"](around:\(radiusMeters),\(center.latitude),\(center.longitude));
          way["amenity"="place_of_worship"]["religion"="muslim"](around:\(radiusMeters),\(center.latitude),\(center.longitude));
        );
        out center;
        """

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 14
        request.httpBody = "data=\(query)".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).map { Data($0.utf8) }
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let (data, http) = try await URLSession.shared.data(for: request)
        guard (http as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let response = try JSONDecoder().decode(OverpassResponse.self, from: data)

        // Sunucu hata verdiğinde de 200 ile "remark" içeren boş liste dönebiliyor.
        if response.elements.isEmpty, response.remark != nil { throw URLError(.badServerResponse) }

        let centerLocation = CLLocation(latitude: center.latitude, longitude: center.longitude)

        let mosques: [Mosque] = response.elements.compactMap { element in
            guard let lat = element.lat ?? element.center?.lat,
                  let lon = element.lon ?? element.center?.lon else { return nil }
            let coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            let name = element.tags?["name"] ?? NSLocalizedString("mosque.unnamed", comment: "İsimsiz Cami")
            let distance = CLLocation(latitude: lat, longitude: lon).distance(from: centerLocation) / 1000.0
            return Mosque(id: element.id, name: name, coordinate: coordinate, distanceKm: distance)
        }

        // En yakın 60 cami (sınır sorguda olsaydı rastgele 60 gelirdi).
        return Array(mosques.sorted { $0.distanceKm < $1.distanceKm }.prefix(60))
    }
}

// MARK: - Overpass JSON şeması

private struct OverpassResponse: Decodable {
    let elements: [OverpassElement]
    let remark: String?
}

private struct OverpassElement: Decodable {
    let id: Int64
    let lat: Double?
    let lon: Double?
    let center: OverpassCenter?
    let tags: [String: String]?
}

private struct OverpassCenter: Decodable {
    let lat: Double
    let lon: Double
}
