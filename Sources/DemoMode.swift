#if DEBUG
import Foundation

/// Yalnızca simülatörde ekran görüntüsü ve denetim için (yayın derlemesinde yoktur):
/// `-demo -sekme 2 -yon 151 -pro`
enum DemoMode {
    private static let args = ProcessInfo.processInfo.arguments
    static let isOn = args.contains("-demo")
    static let isPro = args.contains("-pro")
    static let showCamera = args.contains("-kamera")
    static let tab = Int(value("-sekme") ?? "") ?? 0
    static let heading = Double(value("-yon") ?? "") ?? 0

    static func value(_ key: String) -> String? {
        guard let index = args.firstIndex(of: key), index + 1 < args.count else { return nil }
        return args[index + 1]
    }
}
#endif
