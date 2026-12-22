import CoreLocation
import Foundation

/// İmsakiyedeki bir il. `t`: 29 gün × 6 vakit, gece yarısından itibaren dakika
/// (imsak, güneş, öğle, ikindi, akşam, yatsı) — Türkiye saatiyle.
struct RamadanCity: Decodable, Identifiable, Hashable {
    let ad: String
    let lat: Double
    let lon: Double
    let t: [Int]

    var id: String { ad }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }

    static func == (lhs: RamadanCity, rhs: RamadanCity) -> Bool { lhs.ad == rhs.ad }
    func hash(into hasher: inout Hasher) { hasher.combine(ad) }
}

struct RamadanDay: Identifiable {
    /// Ramazan'ın kaçıncı günü (1...29).
    let number: Int
    /// Günün öğle anı — tarih yazdırmak için.
    let date: Date
    let times: PrayerTimeCalculator.DailyTimes
    var id: Int { number }
}

/// Ramazan 2027 (1448): 8 Şubat – 8 Mart 2027, 29 gün. İl merkezlerinin
/// saatleri Diyanet İşleri Başkanlığı'nın 2027 takvimiyle aynıdır.
enum RamadanCalendar {
    static let year = 2027
    static let dayCount = 29
    static let turkeyTimeZone = TimeZone(identifier: "Europe/Istanbul")!

    private struct File: Decodable { let iller: [RamadanCity] }

    static let cities: [RamadanCity] = {
        guard let url = Bundle.main.url(forResource: "ramazan2027", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return file.iller.filter { $0.t.count == dayCount * 6 }
    }()

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// `index`. günün (0 tabanlı) öğle anı.
    private static func noon(_ index: Int, _ timeZone: TimeZone) -> Date {
        calendar(timeZone).date(from: DateComponents(year: year, month: 2, day: 8 + index, hour: 12))!
    }

    static func officialTimes(for city: RamadanCity, dayIndex: Int) -> PrayerTimeCalculator.DailyTimes {
        let cal = calendar(turkeyTimeZone)
        func at(_ column: Int) -> Date {
            let minutes = city.t[dayIndex * 6 + column]
            return cal.date(from: DateComponents(
                year: year, month: 2, day: 8 + dayIndex, hour: minutes / 60, minute: minutes % 60
            ))!
        }
        return .init(fajr: at(0), sunrise: at(1), dhuhr: at(2), asr: at(3), maghrib: at(4), isha: at(5))
    }

    /// Bir il merkezine 10 km'den yakınsa ve gün Ramazan 2027 içindeyse resmî saatler.
    static func officialTimes(for date: Date, near coordinate: CLLocationCoordinate2D) -> PrayerTimeCalculator.DailyTimes? {
        let cal = Calendar(identifier: .gregorian)
        let day = cal.dateComponents([.year, .month, .day], from: date)
        guard day.year == year, let month = day.month, let dayOfMonth = day.day else { return nil }
        let index: Int
        switch month {
        case 2 where dayOfMonth >= 8: index = dayOfMonth - 8
        case 3 where dayOfMonth <= 8: index = 20 + dayOfMonth
        default: return nil
        }
        guard let nearest = nearestCity(to: coordinate), nearest.km <= 10 else { return nil }
        return officialTimes(for: nearest.city, dayIndex: index)
    }

    static func nearestCity(to coordinate: CLLocationCoordinate2D) -> (city: RamadanCity, km: Double)? {
        let here = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return cities
            .map { ($0, CLLocation(latitude: $0.lat, longitude: $0.lon).distance(from: here) / 1000) }
            .min { $0.1 < $1.1 }
            .map { (city: $0.0, km: $0.1) }
    }

    static func days(for city: RamadanCity) -> [RamadanDay] {
        (0..<dayCount).map {
            RamadanDay(number: $0 + 1, date: noon($0, turkeyTimeZone), times: officialTimes(for: city, dayIndex: $0))
        }
    }

    /// Türkiye dışı (ya da il seçmeyen) kullanıcılar için konuma göre hesaplanan tablo.
    static func days(at coordinate: CLLocationCoordinate2D) -> [RamadanDay] {
        (0..<dayCount).compactMap { index in
            let date = noon(index, .current)
            guard let times = PrayerTimeCalculator.calculate(for: date, at: coordinate) else { return nil }
            return RamadanDay(number: index + 1, date: date, times: times)
        }
    }
}
