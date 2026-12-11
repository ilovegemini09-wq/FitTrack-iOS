import Foundation
import SwiftUI

enum WidgetPalette {
    static let electricBlue = Color(widgetHex: 0x0066CC)
    static let skyAccent = Color(widgetHex: 0x38BDF8)
    static let tealCyan = Color(widgetHex: 0x00B4A6)
    static let coralOrange = Color(widgetHex: 0xFF5E2B)
    static let deepNavy = Color(widgetHex: 0x071D49)
    static let liveGreen = Color(widgetHex: 0x22C55E)
}

private extension Color {
    init(widgetHex hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

enum WidgetL10n {
    private static func bundle(languageCode: String) -> Bundle {
        let code = languageCode.lowercased().hasPrefix("vi") ? "vi" : "en"
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let localized = Bundle(path: path) {
            return localized
        }
        return .main
    }

    static func string(_ key: String, languageCode: String) -> String {
        bundle(languageCode: languageCode).localizedString(forKey: key, value: key, table: nil)
    }

    static func format(_ key: String, languageCode: String, _ args: CVarArg...) -> String {
        let locale = Locale(identifier: languageCode.lowercased().hasPrefix("vi") ? "vi" : "en")
        let template = string(key, languageCode: languageCode)
        return String(format: template, locale: locale, arguments: args)
    }

    static func formatInteger(_ value: Int, languageCode: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: languageCode.lowercased().hasPrefix("vi") ? "vi_VN" : "en_US")
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func formatCompactSteps(_ steps: Int) -> String {
        if steps >= 1000 {
            let thousands = Double(steps) / 1000.0
            return String(format: "%.1fk", thousands)
        }
        return "\(steps)"
    }
}
