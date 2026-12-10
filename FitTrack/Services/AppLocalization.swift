import Foundation

// MARK: - App Language Preference

public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case system
    case english = "en"
    case vietnamese = "vi"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return L10n.string("System Default")
        case .english: return "English"
        case .vietnamese: return "Tiếng Việt"
        }
    }
}

public enum AppLocalization: Sendable {
    public static var currentLanguage: AppLanguage {
        guard let raw = UserDefaults.standard.string(forKey: StorageKeys.appLanguage),
              let lang = AppLanguage(rawValue: raw) else {
            return .system
        }
        return lang
    }

    public static func setCurrentLanguage(_ language: AppLanguage) {
        UserDefaults.standard.set(language.rawValue, forKey: StorageKeys.appLanguage)
    }

    public static func locale(for language: AppLanguage) -> Locale {
        switch language {
        case .system: return .autoupdatingCurrent
        case .english: return Locale(identifier: "en")
        case .vietnamese: return Locale(identifier: "vi")
        }
    }

    public static var currentLocale: Locale {
        locale(for: currentLanguage)
    }

    public static func effectiveLanguageCode(for language: AppLanguage = currentLanguage) -> String {
        switch language {
        case .english:
            return "en"
        case .vietnamese:
            return "vi"
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? ""
            return preferred.hasPrefix("vi") ? "vi" : "en"
        }
    }

    public static func isVietnamese(_ locale: Locale = currentLocale) -> Bool {
        if let code = locale.language.languageCode?.identifier.lowercased(), code == "vi" {
            return true
        }
        let id = locale.identifier.lowercased()
        if id.hasPrefix("vi") {
            return true
        }
        if locale == .autoupdatingCurrent || locale == .current {
            return effectiveLanguageCode() == "vi"
        }
        return false
    }
}

// MARK: - Reactive Bundle String Lookup

public enum L10n: Sendable {
    private final class BundleToken {}

    private static var resourceBundle: Bundle {
        #if SWIFT_PACKAGE
        return Bundle.module
        #else
        return Bundle(for: BundleToken.self)
        #endif
    }

    private static func bundle(for locale: Locale) -> Bundle {
        let code = AppLocalization.isVietnamese(locale) ? "vi" : "en"
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let localized = Bundle(path: path) {
            return localized
        }
        let fallbackBundle = resourceBundle
        if let path = fallbackBundle.path(forResource: code, ofType: "lproj"),
           let localized = Bundle(path: path) {
            return localized
        }
        return Bundle.main
    }

    public static func string(_ key: String, locale: Locale = AppLocalization.currentLocale) -> String {
        let targetBundle = bundle(for: locale)
        return targetBundle.localizedString(forKey: key, value: key, table: nil)
    }

    public static func format(_ key: String, locale: Locale = AppLocalization.currentLocale, _ args: CVarArg...) -> String {
        let template = string(key, locale: locale)
        return String(format: template, locale: locale, arguments: args)
    }
}

// MARK: - Hybrid Exercise, Equipment & Search Localization

public enum ExerciseLocalization: Sendable {
    public static func foldForSearch(_ text: String) -> String {
        text
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Popular Vietnamese names for obvious built-in exercises (hybrid option A + popular Vietnamese names).
    /// Persisted `ExerciseDefinition.name` remains invariant English for Firestore/JSON parity.
    public static let vietnameseNamesByID: [String: String] = [
        "push-up": "Chống đẩy",
        "pull-up-bodyweight": "Kéo xà đơn",
        "pull-up": "Kéo xà đơn (Đeo tạ)",
        "pull-up-assisted": "Kéo xà đơn (Trợ lực)",
        "chin-up-bodyweight": "Kéo xà ngược tay",
        "chin-up-weighted": "Kéo xà ngược tay (Đeo tạ)",
        "dip-bodyweight": "Xà kép",
        "dip-weighted": "Xà kép (Đeo tạ)",
        "sit-up": "Gập bụng",
        "reverse-abs-crunch": "Gập bụng ngược",
        "hanging-leg-raise": "Treo người nâng chân",
        "standing-calf-raise": "Nhón bắp chân đứng",
        "outdoor-running": "Chạy bộ",
        "zone2-cycling": "Đạp xe Zone 2",
        "walk": "Đi bộ",
    ]

    public static func localizedName(
        for exercise: ExerciseDefinition,
        locale: Locale = AppLocalization.currentLocale
    ) -> String {
        if AppLocalization.isVietnamese(locale),
           let vi = vietnameseNamesByID[exercise.id] {
            return vi
        }
        return exercise.name
    }

    public static func localizedName(
        exerciseId: String,
        fallbackName: String,
        locale: Locale = AppLocalization.currentLocale
    ) -> String {
        if AppLocalization.isVietnamese(locale),
           let vi = vietnameseNamesByID[exerciseId] {
            return vi
        }
        return fallbackName
    }

    private static let equipmentVietnameseMap: [String: String] = [
        "barbell": "Đòn tạ",
        "dumbbell": "Tạ đơn",
        "cable": "Dây cáp",
        "machine": "Máy tập",
        "bodyweight": "Trọng lượng cơ thể",
        "ez bar": "Thanh EZ",
        "kettlebell": "Tạ ấm",
        "smith machine": "Máy Smith",
        "resistance band": "Dây kháng lực",
        "cardio machine": "Máy Cardio",
        "outdoor / treadmill": "Ngoài trời / Máy chạy",
        "stationary bike": "Xe đạp tại chỗ",
        "gym": "Phòng tập",
    ]

    public static func localizedEquipment(
        _ raw: String,
        locale: Locale = AppLocalization.currentLocale
    ) -> String {
        guard AppLocalization.isVietnamese(locale) else { return raw }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return equipmentVietnameseMap[key] ?? raw
    }

    /// Bilingual diacritic-insensitive search across English name, Vietnamese display name,
    /// English/Vietnamese muscle group, and English/Vietnamese equipment.
    public static func matchesSearch(_ exercise: ExerciseDefinition, query: String) -> Bool {
        let foldedQuery = foldForSearch(query)
        guard !foldedQuery.isEmpty else { return true }

        let viLocale = Locale(identifier: "vi")
        let enLocale = Locale(identifier: "en")
        let candidates: [String] = [
            exercise.name,
            vietnameseNamesByID[exercise.id] ?? "",
            exercise.muscleGroup.rawValue,
            exercise.muscleGroup.localizedName(locale: viLocale),
            exercise.muscleGroup.localizedName(locale: enLocale),
            exercise.equipment,
            localizedEquipment(exercise.equipment, locale: viLocale),
            exercise.id,
        ]

        return candidates.contains { candidate in
            !candidate.isEmpty && foldForSearch(candidate).contains(foldedQuery)
        }
    }
}

public extension String {
    var slugifiedForExerciseID: String {
        let folded = ExerciseLocalization.foldForSearch(self).lowercased()
        let dashed = folded.replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
        let trimmed = dashed.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "exercise" : trimmed
    }
}
