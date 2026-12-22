import AVFoundation
import XCTest
@testable import KibleBul

final class KibleBulTests: XCTestCase {
    private func minutes(_ date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = RamadanCalendar.turkeyTimeZone
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return c.hour! * 60 + c.minute!
    }

    func testOfficialTable() throws {
        XCTAssertEqual(RamadanCalendar.cities.count, 81)
        let istanbul = try XCTUnwrap(RamadanCalendar.cities.first { $0.ad == "İstanbul" })
        let days = RamadanCalendar.days(for: istanbul)
        XCTAssertEqual(days.count, 29)
        // namazvakitleri.diyanet.gov.tr — 8 Şubat ve 8 Mart 2027, İstanbul
        XCTAssertEqual(days[0].times.namedTimes.map { minutes($0.date) }, [395, 481, 803, 969, 1116, 1197])
        XCTAssertEqual(days[28].times.namedTimes.map { minutes($0.date) }, [357, 441, 800, 993, 1149, 1228])
        for (a, b) in zip(days, days.dropFirst()) {
            XCTAssertEqual(b.times.dhuhr.timeIntervalSince(a.times.dhuhr), 86400, accuracy: 120)
        }
    }

    /// Hesap, 81 ilde 29 gün boyunca Diyanet'ten en fazla 1 dakika sapmalı.
    func testCalculationMatchesDiyanet() throws {
        var worst = 0
        for city in RamadanCalendar.cities {
            for day in RamadanCalendar.days(for: city) {
                let calculated = try XCTUnwrap(PrayerTimeCalculator.astronomical(for: day.date, at: city.coordinate))
                for (a, b) in zip(calculated.namedTimes, day.times.namedTimes) {
                    let diff = abs(minutes(a.date) - minutes(b.date))
                    worst = max(worst, diff)
                    XCTAssertLessThanOrEqual(diff, 1, "\(city.ad) \(day.number) \(a.prayer)")
                }
            }
        }
        print("EN BUYUK FARK \(worst) dk")
    }

    func testStatus() throws {
        let city = try XCTUnwrap(RamadanCalendar.cities.first { $0.ad == "Ankara" })
        let days = RamadanCalendar.days(for: city), tz = RamadanCalendar.turkeyTimeZone
        func status(_ date: Date) -> RamadanStatus { RamadanStatus(now: date, days: days, timeZone: tz) }
        XCTAssertEqual(status(days[0].date.addingTimeInterval(-48 * 86400)), .daysLeft(48))
        XCTAssertEqual(status(days[0].times.fajr.addingTimeInterval(-60)), .untilImsak(days[0].times.fajr))
        XCTAssertEqual(status(days[0].date), .untilIftar(days[0].times.maghrib))
        XCTAssertEqual(status(days[0].times.maghrib), .untilImsak(days[1].times.fajr))
        XCTAssertEqual(status(days[28].times.maghrib), .ended)
    }

    func testSounds() throws {
        let short = try XCTUnwrap(Bundle.main.url(forResource: "adhan_notification", withExtension: "caf"))
        XCTAssertLessThan(try AVAudioPlayer(contentsOf: short).duration, 30)
        let full = try XCTUnwrap(Bundle.main.url(forResource: "adhan_full", withExtension: "m4a"))
        XCTAssertGreaterThan(try AVAudioPlayer(contentsOf: full).duration, 80)
    }

    @MainActor
    func testNotificationPlanStaysUnderLimit() async {
        NotificationSettings.disabledPrayers = []
        NotificationManager.reschedule(for: .init(latitude: 41.0082, longitude: 28.9784))
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        XCTAssertLessThanOrEqual(pending.count, 64)
        NotificationSettings.disabledPrayers = ["sunrise"]
        NotificationManager.cancelAll()
    }
}
