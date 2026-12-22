import SwiftUI
import WidgetKit

struct PrayerEntry: TimelineEntry {
    enum State {
        case locked, noLocation
        case ready(next: Prayer, at: Date, today: PrayerTimeCalculator.DailyTimes)
    }
    let date: Date
    let state: State
}

struct PrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry { sample }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        completion(context.isPreview ? sample : entries(from: Date()).first ?? sample)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let list = entries(from: Date())
        // Kilitli/konumsuz durumda uygulama açılınca zaten yenilenir.
        completion(Timeline(entries: list, policy: list.count > 1 ? .atEnd : .after(Date().addingTimeInterval(6 * 3600))))
    }

    /// Şimdi + önümüzdeki 2 günde her vakit girişinde bir kayıt.
    private func entries(from now: Date) -> [PrayerEntry] {
        guard SharedStore.isPro else { return [PrayerEntry(date: now, state: .locked)] }
        guard let location = SharedStore.location else { return [PrayerEntry(date: now, state: .noLocation)] }

        let calendar = Calendar(identifier: .gregorian)
        let days = (0..<4).compactMap { calendar.date(byAdding: .day, value: $0, to: now) }
            .compactMap { PrayerTimeCalculator.calculate(for: $0, at: location) }
        let all = days.flatMap(\.namedTimes)
        let starts = [now] + all.map(\.date).filter { $0 > now }.prefix(12)

        return starts.compactMap { start in
            guard let next = all.first(where: { $0.date > start }),
                  let today = days.first(where: { calendar.isDate($0.dhuhr, inSameDayAs: start) }) else { return nil }
            return PrayerEntry(date: start, state: .ready(next: next.prayer, at: next.date, today: today))
        }
    }

    private var sample: PrayerEntry {
        let now = Date()
        let start = Calendar(identifier: .gregorian).startOfDay(for: now)
        func at(_ h: Double) -> Date { start.addingTimeInterval(h * 3600) }
        let day = PrayerTimeCalculator.DailyTimes(
            fajr: at(6.5), sunrise: at(8), dhuhr: at(13.25), asr: at(16), maghrib: at(18.5), isha: at(20)
        )
        return PrayerEntry(date: now, state: .ready(next: .maghrib, at: now.addingTimeInterval(5400), today: day))
    }
}

struct PrayerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    private static let green = Color(red: 0.05, green: 0.30, blue: 0.17)
    private static let gold = Color(red: 0.96, green: 0.80, blue: 0.42)

    var body: some View {
        content
            .foregroundStyle(.white)
            .containerBackground(
                LinearGradient(colors: [Self.green, Color(red: 0.02, green: 0.16, blue: 0.10)], startPoint: .top, endPoint: .bottom),
                for: .widget
            )
    }

    @ViewBuilder
    private var content: some View {
        switch entry.state {
        case .locked:
            message("widget.locked", icon: "lock.fill")
        case .noLocation:
            message("widget.no_location", icon: "location.fill")
        case .ready(let next, let date, let today):
            if family == .systemMedium {
                HStack(spacing: 14) {
                    nextView(next, date)
                    VStack(spacing: 3) {
                        ForEach(today.namedTimes, id: \.prayer) { item in
                            HStack {
                                Text(item.prayer.localizedName)
                                Spacer(minLength: 4)
                                Text(item.date, format: Self.clock).monospacedDigit()
                            }
                            .font(.caption.weight(item.date == date ? .bold : .regular))
                            .foregroundStyle(item.date == date ? Self.gold : .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        }
                    }
                }
            } else {
                nextView(next, date)
            }
        }
    }

    private static let clock = Date.FormatStyle().hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
        .locale(Locale(identifier: "tr_TR"))

    private func nextView(_ prayer: Prayer, _ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(prayer.localizedName, systemImage: "moon.stars.fill")
                .font(.headline)
                .foregroundStyle(Self.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(date, format: Self.clock)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
            Text(timerInterval: entry.date...max(entry.date, date), countsDown: true)
                .font(.subheadline)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func message(_ text: LocalizedStringKey, icon: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.title2).foregroundStyle(Self.gold)
            Text(text).font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@main
struct KibleBulWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KibleBulWidget", provider: PrayerProvider()) { entry in
            PrayerWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("widget.name"))
        .description(Text("widget.description"))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
