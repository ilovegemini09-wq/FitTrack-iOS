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
        let code = AppLocalization.isVietnamese(locale) ? "vi" : "en"
        if let override = ContentBundleStore.shared.localizedOverride(forKey: key, languageCode: code) {
            return override
        }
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
        "dip-bodyweight": "Chống đẩy xà kép",
        "dip-weighted": "Chống đẩy xà kép (Đeo tạ)",
        "sit-up": "Gập bụng",
        "reverse-abs-crunch": "Gập bụng ngược",
        "hanging-leg-raise": "Treo xà nâng chân",
        "standing-calf-raise": "Đứng nhón bắp chân",
        "outdoor-running": "Chạy bộ",
        "zone2-cycling": "Đạp xe Zone 2",
        "walk": "Đi bộ",
        "seated-calf-raise": "Ngồi nhón bắp chân",
        "glute-bridge-barbell": "Nâng hông Glute Bridge (Tạ đòn)",
        "glute-bridge-dumbbell": "Nâng hông Glute Bridge (Tạ đơn)",
        "cable-glute-kickback": "Đá mông dây cáp",
        "hip-abduction-machine": "Mở đùi ngoài (Máy)",
        "hip-adduction-machine": "Khép đùi trong (Máy)",
        "step-up-dumbbell": "Bước lên bục (Tạ đơn)",
        "reverse-lunge-dumbbell": "Lunge lùi (Tạ đơn)",
        "shrugs-dumbbell": "Nhún vai (Tạ đơn)",
        "ab-wheel-rollout": "Tập bụng với con lăn",
        "side-plank": "Plank nghiêng",
        "incline-treadmill-walk": "Đi bộ leo dốc (Máy chạy)",
        "stair-climber": "Leo cầu thang (Máy)",
        "rowing-machine": "Chèo thuyền (Máy)",
        "elliptical": "Xe trượt tuyết Elliptical",
        "jump-rope": "Nhảy dây",
        // Warm-Up & Mobility
        "arm-circles": "Xoay tay & vai",
        "band-pull-apart": "Kéo dây kháng lực ngang",
        "band-shoulder-dislocates": "Xoay vai với dây kháng lực",
        "wall-slides": "Trượt tay áp tường (Scapular)",
        "scapular-push-up": "Chống đẩy bả vai",
        "cat-cow": "Giãn cột sống (kiểu Mèo-Bò)",
        "thoracic-open-book": "Xoay ngực kiểu mở sách",
        "worlds-greatest-stretch": "Giãn cơ toàn thân (World's Greatest)",
        "leg-swings": "Đá lăng chân khởi động",
        "ninety-ninety-hip-switches": "Đảo khớp hông 90/90",
        "bodyweight-squat-to-stand": "Gập người ngồi Squat đứng lên",
        "inchworm-walkout": "Bò kiểu sâu đo",
        "glute-bridge-activation": "Gồng mông Glute Bridge",
        // Cool-Down & Stretching
        "doorway-chest-stretch": "Giãn ngực khung cửa",
        "cross-body-shoulder-stretch": "Giãn vai ngang ngực",
        "overhead-tricep-stretch": "Giãn tay sau qua đầu",
        "bicep-wall-stretch": "Đứng giãn tay trước áp tường",
        "childs-pose-lat-stretch": "Giãn xô tư thế em bé",
        "thread-the-needle": "Giãn lưng trên kiểu xâu kim",
        "kneeling-hip-flexor-stretch": "Quỳ giãn cơ gập hông",
        "standing-quad-stretch": "Đứng giãn đùi trước",
        "seated-hamstring-stretch": "Ngồi giãn đùi sau",
        "supine-figure-four-stretch": "Nằm giãn mông tư thế số 4",
        "standing-calf-wall-stretch": "Đứng giãn bắp chân áp tường",
        "cobra-abs-stretch": "Giãn bụng tư thế rắn hổ mang",
    ]

    public static let searchAliasesByID: [String: [String]] = [
        "arm-circles": ["warm up", "warmup", "khoi dong", "shoulder circles", "xoay vai", "mobility"],
        "band-pull-apart": ["warm up", "warmup", "khoi dong", "resistance band", "rear delt activation", "mobility"],
        "band-shoulder-dislocates": ["warm up", "warmup", "khoi dong", "shoulder pass through", "mobility"],
        "wall-slides": ["warm up", "warmup", "khoi dong", "wall angel", "posture", "mobility"],
        "scapular-push-up": ["warm up", "warmup", "khoi dong", "serratus", "shoulder stability", "mobility"],
        "cat-cow": ["warm up", "warmup", "khoi dong", "stretch", "gian co", "spine mobility", "meo bo"],
        "thoracic-open-book": ["warm up", "warmup", "khoi dong", "t-spine", "thoracic", "mobility"],
        "worlds-greatest-stretch": ["warm up", "warmup", "khoi dong", "stretch", "gian co", "wgs", "mobility"],
        "leg-swings": ["warm up", "warmup", "khoi dong", "hip mobility", "da chan"],
        "ninety-ninety-hip-switches": ["warm up", "warmup", "khoi dong", "90 90", "hip mobility", "khop hong"],
        "bodyweight-squat-to-stand": ["warm up", "warmup", "khoi dong", "squat warmup", "mobility"],
        "inchworm-walkout": ["warm up", "warmup", "khoi dong", "walkout", "sau do", "mobility"],
        "glute-bridge-activation": ["warm up", "warmup", "khoi dong", "glute activation", "kich hoat mong"],
        "doorway-chest-stretch": ["stretch", "gian co", "cool down", "cooldown", "pec stretch", "gian nguc"],
        "cross-body-shoulder-stretch": ["stretch", "gian co", "cool down", "cooldown", "gian vai"],
        "overhead-tricep-stretch": ["stretch", "gian co", "cool down", "cooldown", "gian tay sau"],
        "bicep-wall-stretch": ["stretch", "gian co", "cool down", "cooldown", "gian tay truoc"],
        "childs-pose-lat-stretch": ["stretch", "gian co", "cool down", "cooldown", "tu the em be", "gian xo"],
        "thread-the-needle": ["stretch", "gian co", "cool down", "cooldown", "upper back stretch", "xo kim"],
        "kneeling-hip-flexor-stretch": ["stretch", "gian co", "cool down", "cooldown", "hip flexor", "gap hong"],
        "standing-quad-stretch": ["stretch", "gian co", "cool down", "cooldown", "gian dui truoc"],
        "seated-hamstring-stretch": ["stretch", "gian co", "cool down", "cooldown", "gian dui sau"],
        "supine-figure-four-stretch": ["stretch", "gian co", "cool down", "cooldown", "figure 4", "glute stretch", "piriformis"],
        "standing-calf-wall-stretch": ["stretch", "gian co", "cool down", "cooldown", "gian bap chan"],
        "cobra-abs-stretch": ["stretch", "gian co", "cool down", "cooldown", "ran ho mang", "gian bung"],
        "hammer-curl-cable": ["Rope Hammer Curl", "Rope Curl", "Cuốn tạ dây thừng", "Búa dây cáp"],
        "pec-deck": ["Butterfly", "Chest Fly Machine", "Ép ngực máy"],
        "reverse-pec-deck": ["Rear Delt Machine", "Reverse Fly", "Ép vai sau máy"],
        "chest-supported-row": ["Seal Row", "Machine Row", "Kéo lưng tựa ngực"],
        "t-bar-row": ["Landmine Row", "Kéo T-Bar"],
        "straight-arm-pulldown": ["Lat Pushdown", "Kéo xô thẳng tay"],
        "preacher-curl": ["Scott Curl", "Cuốn tay ghế dốc"],
        "concentration-curl": ["Cuốn tay tập trung"],
        "hammer-curl-dumbbell": ["Cuốn tạ búa tạ đơn"],
        "close-grip-bench-press": ["CGBP", "Đẩy ngực hẹp tay"],
        "tricep-kickback-dumbbell": ["Đá tay sau tạ đơn"],
        "shrugs-dumbbell": ["Trap Shrugs", "Cầu vai"],
        "cable-glute-kickback": ["Glute Kickback", "Cable Kickback", "Đá mông"],
        "hip-abduction-machine": ["Abductor", "Banh đùi", "Mở hông"],
        "hip-adduction-machine": ["Adductor", "Khép đùi", "Khép hông"],
        "hack-squat-machine": ["Hack Squat", "Squat máy trượt"],
        "sumo-deadlift-barbell": ["Sumo Deadlift", "Deadlift chân rộng"],
        "seated-leg-curl": ["Cuốn đùi sau ngồi"],
        "cable-pull-through": ["Kéo cáp qua háng", "Pull Through"],
        "ab-wheel-rollout": ["Ab Roller", "Lăn bụng"],
        "pallof-press": ["Anti-Rotation", "Ép cáp chống xoay"],
        "russian-twist": ["Xoay eo Nga", "Vặn bụng"],
        "dead-bug": ["Bọ chết", "Ổn định lõi"],
        "incline-treadmill-walk": ["12-3-30", "Treadmill Incline", "Đi bộ máy dốc"],
        "stair-climber": ["StairMaster", "StepMill", "Leo bậc thang"],
        "rowing-machine": ["Concept2", "Erg", "Máy chèo thuyền"],
        "elliptical": ["Cross Trainer", "Máy đi bộ trên không"],
        "jump-rope": ["Skipping", "Nhảy dây đốt mỡ"],
        "burpees": ["Bật nhảy chống đẩy", "HIIT Burpee"],
    ]

    /// Resolves the localized Vietnamese display name for an exercise ID.
    /// Precedence: OTA ContentBundle (`exercise_names_vi.json`) → compiled fallback (`vietnameseNamesByID`).
    /// Centralized here so future display modes (e.g. Simple Mode) can plug in without modifying call sites.
    public static func resolveVietnameseName(
        forExerciseId exerciseId: String,
        store: ContentBundleStore = .shared
    ) -> String? {
        if let ota = store.exerciseNamesVI?[exerciseId], !ota.isEmpty {
            return ota
        }
        return vietnameseNamesByID[exerciseId]
    }

    public static func localizedName(
        for exercise: ExerciseDefinition,
        locale: Locale = AppLocalization.currentLocale
    ) -> String {
        if AppLocalization.isVietnamese(locale),
           let vi = resolveVietnameseName(forExerciseId: exercise.id) {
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
           let vi = resolveVietnameseName(forExerciseId: exerciseId) {
            return vi
        }
        return fallbackName
    }

    private static let equipmentVietnameseMap: [String: String] = [
        "barbell": "Tạ đòn",
        "dumbbell": "Tạ đơn",
        "cable": "Dây cáp",
        "machine": "Máy tập",
        "bodyweight": "Trọng lượng cơ thể",
        "ez bar": "Thanh EZ",
        "kettlebell": "Tạ chuông",
        "smith machine": "Máy Smith",
        "resistance band": "Dây kháng lực",
        "cardio machine": "Máy Cardio",
        "outdoor / treadmill": "Ngoài trời / Máy chạy",
        "stationary bike": "Xe đạp tại chỗ",
        "gym": "Phòng tập",
        "treadmill": "Máy chạy bộ",
        "stair climber": "Máy leo cầu thang",
        "rowing machine": "Máy chèo thuyền",
        "elliptical": "Máy Elliptical",
        "jump rope": "Dây nhảy",
        "suspension straps": "Dây TRX",
        "weight plate": "Tạ bánh",
        "medicine ball": "Bóng tạ",
        "battle ropes": "Dây thừng nặng",
        "sled": "Xe đẩy tạ",
        "slider": "Đĩa trượt",
        "stability ball": "Bóng tập",
        "foam roller": "Ống lăn",
        "wrist roller": "Con lăn cổ tay",
        "backpack": "Balo tạ",
        "towel": "Khăn tập",
        "dowel": "Gậy tập",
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
            resolveVietnameseName(forExerciseId: exercise.id) ?? "",
            vietnameseNamesByID[exercise.id] ?? "",
            exercise.muscleGroup.rawValue,
            exercise.muscleGroup.localizedName(locale: viLocale),
            exercise.muscleGroup.localizedName(locale: enLocale),
            exercise.equipment,
            localizedEquipment(exercise.equipment, locale: viLocale),
            exercise.id,
        ] + (searchAliasesByID[exercise.id] ?? []) + (ContentBundleStore.shared.exerciseAliases?[exercise.id] ?? [])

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
