import Adhan
import CoreLocation
import Foundation

/// Bir günün namaz vakti isimlerini temsil eder.
///
/// `rawValue` sabittir ve bildirim kimliklerinde (identifier) kullanılır —
/// dile göre değişmez. Ekranda gösterilecek isim için `localizedName`
/// kullanılır; bu, `Localizable.strings` üzerinden 9 dilde çevrilmiştir.
enum Prayer: String, CaseIterable {
    case fajr
    case sunrise
    case dhuhr
    case asr
    case maghrib
    case isha

    var localizedName: String {
        switch self {
        case .fajr: return NSLocalizedString("prayer.fajr", comment: "İmsak")
        case .sunrise: return NSLocalizedString("prayer.sunrise", comment: "Güneş")
        case .dhuhr: return NSLocalizedString("prayer.dhuhr", comment: "Öğle")
        case .asr: return NSLocalizedString("prayer.asr", comment: "İkindi")
        case .maghrib: return NSLocalizedString("prayer.maghrib", comment: "Akşam")
        case .isha: return NSLocalizedString("prayer.isha", comment: "Yatsı")
        }
    }
}

/// Ezan vakitlerini hesaplar.
///
/// Kendi astronomik formülümüzü yazmak yerine, yaygın olarak kullanılan ve
/// iyi test edilmiş açık kaynak "Adhan" kütüphanesini (batoulapps/Adhan)
/// kullanıyoruz. Hesaplama yöntemi olarak Türkiye/Diyanet parametreleri
/// (.turkey) seçildi. Bu hesaplama
/// yöntemi, uygulama dili ne olursa olsun (bkz. Localizable.strings)
/// değişmez — sadece vakit isimlerinin gösterildiği dil değişir.
enum PrayerTimeCalculator {

    struct NamedTime {
        let prayer: Prayer
        let date: Date
    }

    struct DailyTimes {
        let fajr: Date
        let sunrise: Date
        let dhuhr: Date
        let asr: Date
        let maghrib: Date
        let isha: Date

        /// Bildirim planlamak ve listelemek için vakit → tarih eşlemesi.
        var namedTimes: [NamedTime] {
            [
                NamedTime(prayer: .fajr, date: fajr),
                NamedTime(prayer: .sunrise, date: sunrise),
                NamedTime(prayer: .dhuhr, date: dhuhr),
                NamedTime(prayer: .asr, date: asr),
                NamedTime(prayer: .maghrib, date: maghrib),
                NamedTime(prayer: .isha, date: isha),
            ]
        }
    }

    /// Verilen günün vakitleri. Ramazan 2027 boyunca, bir il merkezinin
    /// yakınındaysa imsakiyedeki resmî saatler kullanılır; böylece Vakitler,
    /// İmsakiye, bildirimler ve widget hep aynı saati gösterir.
    static func calculate(for date: Date, at coordinate: CLLocationCoordinate2D) -> DailyTimes? {
        if let official = RamadanCalendar.officialTimes(for: date, near: coordinate) {
            return official
        }
        return astronomical(for: date, at: coordinate)
    }

    /// Yalnızca astronomik hesap (cihazda, internetsiz).
    static func astronomical(for date: Date, at coordinate: CLLocationCoordinate2D) -> DailyTimes? {
        let coordinates = Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let components = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)

        // Diyanet takvimi ikindide asr-ı evveli esas alır; Adhan'da bunun
        // karşılığı `.shafi` gölge oranıdır. `.hanafi` (asr-ı sânî) ikindiyi
        // 35-60 dakika geç gösterir. -1 dakikalık ince ayar, 81 ilin Diyanet
        // tablosuyla karşılaştırılarak bulundu (bkz. Tests).
        var params = CalculationMethod.turkey.params
        params.madhab = .shafi
        params.adjustments.asr = -1

        guard let times = PrayerTimes(coordinates: coordinates, date: components, calculationParameters: params) else {
            return nil
        }
        return DailyTimes(
            fajr: times.fajr,
            sunrise: times.sunrise,
            dhuhr: times.dhuhr,
            asr: times.asr,
            maghrib: times.maghrib,
            isha: times.isha
        )
    }
}
