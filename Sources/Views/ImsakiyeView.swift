import CoreLocation
import SwiftUI

/// Ramazan 2027 imsakiyesi: 81 il için Diyanet takvimi, Türkiye dışında
/// konuma göre hesap; iftar/imsak geri sayımı ve paylaşılabilir görsel.
struct ImsakiyeView: View {
    @EnvironmentObject private var locationManager: LocationManager

    /// Seçilen ilin adı; "@konum" = bulunduğum konum; boş = otomatik.
    @AppStorage("imsakiye.place") private var placeRaw = ""
    @State private var isPickingCity = false
    @State private var shareURL: URL?

    static let currentLocationKey = "@konum"

    enum Place: Equatable {
        case city(RamadanCity)
        case current(CLLocationCoordinate2D)

        static func == (lhs: Place, rhs: Place) -> Bool { lhs.key == rhs.key }

        var key: String {
            switch self {
            case .city(let city): return city.ad
            case .current(let c): return String(format: "%.2f,%.2f", c.latitude, c.longitude)
            }
        }
        var title: String {
            switch self {
            case .city(let city): return city.ad
            case .current: return NSLocalizedString("imsakiye.current_location", comment: "")
            }
        }
        var timeZone: TimeZone {
            if case .city = self { return RamadanCalendar.turkeyTimeZone }
            return .current
        }
        var days: [RamadanDay] {
            switch self {
            case .city(let city): return RamadanCalendar.days(for: city)
            case .current(let coordinate): return RamadanCalendar.days(at: coordinate)
            }
        }
        var isOfficial: Bool { if case .city = self { return true } else { return false } }
    }

    private var place: Place? {
        if let city = RamadanCalendar.cities.first(where: { $0.ad == placeRaw }) { return .city(city) }
        if let location = locationManager.location {
            if placeRaw != Self.currentLocationKey,
               let nearest = RamadanCalendar.nearestCity(to: location), nearest.km <= 60 {
                return .city(nearest.city)
            }
            return .current(location)
        }
        return RamadanCalendar.cities.first { $0.ad == "İstanbul" }.map(Place.city)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let place {
                    content(place, days: place.days)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(Text("imsakiye.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let shareURL {
                        ShareLink(item: shareURL) { Label("imsakiye.share", systemImage: "square.and.arrow.up") }
                    }
                }
            }
            .sheet(isPresented: $isPickingCity) {
                CityPicker(selection: $placeRaw, currentCity: place?.title)
            }
            .task(id: place?.key) { shareURL = place.flatMap(renderImage) }
        }
    }

    private func content(_ place: Place, days: [RamadanDay]) -> some View {
        List {
            Section {
                Button { isPickingCity = true } label: {
                    HStack {
                        Label(place.title, systemImage: "mappin.and.ellipse")
                            .font(.headline)
                        Spacer()
                        Text("imsakiye.change").font(.subheadline)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                    }
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    CountdownCard(status: RamadanStatus(now: context.date, days: days, timeZone: place.timeZone), timeZone: place.timeZone)
                }
            }

            Section {
                ImsakiyeTable(days: days, timeZone: place.timeZone, highlightsToday: true)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            } footer: {
                Text(place.isOfficial ? "imsakiye.source_official" : "imsakiye.source_calculated")
            }
        }
    }

    @MainActor
    private func renderImage(_ place: Place) -> URL? {
        let view = VStack(spacing: 14) {
            Text("imsakiye.title").font(.title2.bold())
            Text(verbatim: "\(place.title) · 2027 / 1448").font(.headline)
            ImsakiyeTable(days: place.days, timeZone: place.timeZone, highlightsToday: false)
            Text(verbatim: "Kıble Bul").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 430)
        .background(Color.white)
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .large)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Ramazan-Imsakiyesi-2027.png")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

/// Şu an Ramazan'ın neresindeyiz?
enum RamadanStatus: Equatable {
    case daysLeft(Int)
    case untilImsak(Date)
    case untilIftar(Date)
    case ended

    init(now: Date, days: [RamadanDay], timeZone: TimeZone) {
        guard let first = days.first else { self = .ended; return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let left = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: first.date)
        ).day ?? 0
        if left > 0 { self = .daysLeft(left); return }
        for day in days {
            if now < day.times.fajr { self = .untilImsak(day.times.fajr); return }
            if now < day.times.maghrib { self = .untilIftar(day.times.maghrib); return }
        }
        self = .ended
    }
}

private struct CountdownCard: View {
    let status: RamadanStatus
    let timeZone: TimeZone

    var body: some View {
        Group {
            switch status {
            case .daysLeft(let count):
                Text(String(format: NSLocalizedString("imsakiye.days_left", comment: ""), count))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.tint)
            case .untilImsak(let date):
                timer("imsakiye.until_imsak", date)
            case .untilIftar(let date):
                timer("imsakiye.until_iftar", date)
            case .ended:
                Text("imsakiye.ended").font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private func timer(_ title: LocalizedStringKey, _ date: Date) -> some View {
        let left = max(0, Int(date.timeIntervalSinceNow.rounded(.up)))
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(ImsakiyeTable.time(date, timeZone)).font(.headline).monospacedDigit()
            }
            Text(verbatim: String(format: "%02d:%02d:%02d", left / 3600, left % 3600 / 60, left % 60))
                .font(.system(size: 38, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.tint)
        }
    }
}

/// 29 günlük tablo. İmsak ve akşam (iftar) sütunları vurgulu.
struct ImsakiyeTable: View {
    let days: [RamadanDay]
    let timeZone: TimeZone
    let highlightsToday: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Text("imsakiye.day").frame(maxWidth: .infinity, alignment: .leading)
                ForEach(Prayer.allCases, id: \.self) { prayer in
                    Text(prayer == .sunrise ? NSLocalizedString("prayer.sunrise_short", comment: "") : prayer.localizedName)
                        .foregroundStyle(isKey(prayer) ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        .frame(maxWidth: .infinity)
                }
            }
            .font(.caption2.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.vertical, 6)

            ForEach(days) { day in
                Divider()
                row(day)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func row(_ day: RamadanDay) -> some View {
        HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "\(day.number)").font(.caption.weight(.bold))
                Text(Self.day(day.date, timeZone)).font(.system(size: 9.5)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(day.times.namedTimes, id: \.prayer) { item in
                Text(Self.time(item.date, timeZone))
                    .fontWeight(isKey(item.prayer) ? .bold : .regular)
                    .foregroundStyle(isKey(item.prayer) ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    .frame(maxWidth: .infinity)
            }
        }
        .font(.caption)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.vertical, 5)
        .background(isToday(day) ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .combine)
    }

    private func isKey(_ prayer: Prayer) -> Bool { prayer == .fajr || prayer == .maghrib }

    private func isToday(_ day: RamadanDay) -> Bool {
        guard highlightsToday else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.isDate(day.date, inSameDayAs: Date())
    }

    private static var cache: [String: DateFormatter] = [:]

    private static func formatter(_ template: String, _ timeZone: TimeZone, fixed: Bool) -> DateFormatter {
        let key = template + timeZone.identifier
        if let cached = cache[key] { return cached }
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        if fixed { formatter.dateFormat = template } else { formatter.setLocalizedDateFormatFromTemplate(template) }
        cache[key] = formatter
        return formatter
    }

    static func time(_ date: Date, _ timeZone: TimeZone) -> String {
        formatter("HH:mm", timeZone, fixed: true).string(from: date)
    }

    static func day(_ date: Date, _ timeZone: TimeZone) -> String {
        formatter("d MMM EEE", timeZone, fixed: true).string(from: date)
    }
}

private struct CityPicker: View {
    @Binding var selection: String
    let currentCity: String?
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var cities: [RamadanCity] {
        let turkish = Locale(identifier: "tr")
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return RamadanCalendar.cities }
        // "ı" aksan sayılmaz; "isparta" ve "ısparta" aynı sonucu versin.
        func plain(_ s: String) -> String { s.replacingOccurrences(of: "ı", with: "i").replacingOccurrences(of: "I", with: "i") }
        return RamadanCalendar.cities.filter {
            plain($0.ad).range(of: plain(text), options: options, locale: turkish) != nil
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    row(NSLocalizedString("imsakiye.current_location", comment: ""), key: ImsakiyeView.currentLocationKey, icon: "location.fill")
                }
                ForEach(cities) { row($0.ad, key: $0.ad, icon: nil) }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("imsakiye.search"))
            .autocorrectionDisabled()
            .navigationTitle(Text("imsakiye.choose_city"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.close") { dismiss() } }
            }
        }
    }

    private func row(_ title: String, key: String, icon: String?) -> some View {
        Button {
            selection = key
            dismiss()
        } label: {
            HStack {
                if let icon { Image(systemName: icon) }
                Text(title).foregroundStyle(Color.primary)
                Spacer()
                if title == currentCity { Image(systemName: "checkmark") }
            }
        }
    }
}

#Preview {
    ImsakiyeView().environmentObject(LocationManager())
}
