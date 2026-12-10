import Foundation

public enum BiologicalSexOption: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case male
    case female
    case other
    case notSpecified

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .male: return L10n.string("Male")
        case .female: return L10n.string("Female")
        case .other: return L10n.string("Other")
        case .notSpecified: return L10n.string("Not Specified")
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = BiologicalSexOption(rawValue: raw) ?? .notSpecified
    }
}

public enum ActivityLevel: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case sedentary
    case lightlyActive
    case moderatelyActive
    case veryActive
    case extraActive

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sedentary: return L10n.string("Sedentary")
        case .lightlyActive: return L10n.string("Lightly Active")
        case .moderatelyActive: return L10n.string("Moderately Active")
        case .veryActive: return L10n.string("Very Active")
        case .extraActive: return L10n.string("Extra Active")
        }
    }

    public var subtitle: String {
        switch self {
        case .sedentary: return L10n.string("Little to no structured exercise")
        case .lightlyActive: return L10n.string("Light training 1–3 days/week")
        case .moderatelyActive: return L10n.string("Moderate training 3–5 days/week")
        case .veryActive: return L10n.string("Hard training 6–7 days/week")
        case .extraActive: return L10n.string("Intense daily training or physical job")
        }
    }

    public var multiplier: Double {
        switch self {
        case .sedentary: return 1.2
        case .lightlyActive: return 1.375
        case .moderatelyActive: return 1.55
        case .veryActive: return 1.725
        case .extraActive: return 1.9
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ActivityLevel(rawValue: raw) ?? .moderatelyActive
    }
}

/// Future-ready avatar descriptor so custom/funny avatar generation can plug in cleanly.
public struct AvatarConfig: Codable, Equatable, Hashable, Sendable {
    public enum Style: String, Codable, CaseIterable, Sendable {
        case initials
        case symbol
        case customImage

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            self = Style(rawValue: raw) ?? .initials
        }
    }

    public var style: Style
    public var symbolName: String
    public var accentHex: UInt32
    public var customImageFilename: String?

    public static let `default` = AvatarConfig(
        style: .initials,
        symbolName: "figure.strengthtraining.traditional",
        accentHex: 0x0066CC,
        customImageFilename: nil
    )

    public init(
        style: Style = .initials,
        symbolName: String = "figure.strengthtraining.traditional",
        accentHex: UInt32 = 0x0066CC,
        customImageFilename: String? = nil
    ) {
        self.style = style
        self.symbolName = symbolName
        self.accentHex = accentHex
        self.customImageFilename = customImageFilename
    }
}

public struct UserProfileOverrides: Codable, Equatable, Hashable, Sendable {
    public var genderOverridden: Bool
    public var dateOfBirthOverridden: Bool
    public var heightOverridden: Bool
    public var weightOverridden: Bool

    public init(
        genderOverridden: Bool = false,
        dateOfBirthOverridden: Bool = false,
        heightOverridden: Bool = false,
        weightOverridden: Bool = false
    ) {
        self.genderOverridden = genderOverridden
        self.dateOfBirthOverridden = dateOfBirthOverridden
        self.heightOverridden = heightOverridden
        self.weightOverridden = weightOverridden
    }
}

public struct UserProfile: Codable, Equatable, Hashable, Sendable {
    public var displayName: String
    public var avatar: AvatarConfig
    public var gender: BiologicalSexOption
    public var dateOfBirth: Date?
    public var manualAgeYears: Int?
    public var heightCm: Double?
    public var currentWeightKg: Double?
    public var activityLevel: ActivityLevel
    public var overrides: UserProfileOverrides

    public static let `default` = UserProfile()

    public init(
        displayName: String = "",
        avatar: AvatarConfig = .default,
        gender: BiologicalSexOption = .notSpecified,
        dateOfBirth: Date? = nil,
        manualAgeYears: Int? = nil,
        heightCm: Double? = nil,
        currentWeightKg: Double? = nil,
        activityLevel: ActivityLevel = .moderatelyActive,
        overrides: UserProfileOverrides = UserProfileOverrides()
    ) {
        self.displayName = displayName
        self.avatar = avatar
        self.gender = gender
        self.dateOfBirth = dateOfBirth
        self.manualAgeYears = manualAgeYears
        self.heightCm = heightCm
        self.currentWeightKg = currentWeightKg
        self.activityLevel = activityLevel
        self.overrides = overrides
    }

    public func effectiveAge(asOf referenceDate: Date = Date()) -> Int? {
        if let dateOfBirth {
            let cal = Calendar(identifier: .gregorian)
            let years = cal.dateComponents([.year], from: dateOfBirth, to: referenceDate).year ?? 0
            return max(10, min(120, years))
        }
        if let manualAgeYears {
            return max(10, min(120, manualAgeYears))
        }
        return nil
    }

    public func resolvedDisplayName(email: String?) -> String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        if let email, !email.isEmpty {
            let local = email.split(separator: "@").first.map(String.init) ?? email
            if !local.isEmpty {
                return local
            }
        }
        return L10n.string("Athlete")
    }

    public func initials(email: String?) -> String {
        let name = resolvedDisplayName(email: email)
        let parts = name.split(whereSeparator: { $0.isWhitespace || $0 == "." || $0 == "_" || $0 == "-" })
        if parts.count >= 2,
           let first = parts[0].first,
           let second = parts[1].first {
            return String([first, second]).uppercased()
        }
        let letters = name.filter { $0.isLetter || $0.isNumber }
        if letters.count >= 2 {
            return String(letters.prefix(2)).uppercased()
        }
        if let first = letters.first {
            return String(first).uppercased()
        }
        return "FT"
    }
}
