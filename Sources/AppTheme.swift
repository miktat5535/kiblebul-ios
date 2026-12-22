import SwiftUI

/// Uygulamanın vurgu rengi. Zümrüt herkese açık, diğerleri Kıble Pro ile.
enum AppTheme: String, CaseIterable, Identifiable {
    case emerald, night, rose, amber, violet

    static let storageKey = "theme"
    var id: String { rawValue }
    var isFree: Bool { self == .emerald }

    /// Açık ve koyu görünümde okunaklı kalan iki ton.
    var color: Color {
        switch self {
        case .emerald: return Self.dynamic(light: (0.106, 0.478, 0.235), dark: (0.30, 0.74, 0.46))
        case .night: return Self.dynamic(light: (0.11, 0.29, 0.60), dark: (0.45, 0.66, 0.98))
        case .rose: return Self.dynamic(light: (0.70, 0.15, 0.33), dark: (0.97, 0.50, 0.63))
        case .amber: return Self.dynamic(light: (0.60, 0.37, 0.02), dark: (0.94, 0.71, 0.30))
        case .violet: return Self.dynamic(light: (0.40, 0.22, 0.66), dark: (0.73, 0.59, 0.98))
        }
    }

    var name: LocalizedStringKey {
        switch self {
        case .emerald: return "theme.emerald"
        case .night: return "theme.night"
        case .rose: return "theme.rose"
        case .amber: return "theme.amber"
        case .violet: return "theme.violet"
        }
    }

    static func active(raw: String, isPro: Bool) -> AppTheme {
        guard isPro, let theme = AppTheme(rawValue: raw) else { return .emerald }
        return theme
    }

    private static func dynamic(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        Color(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }
}
