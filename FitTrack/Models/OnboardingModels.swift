import Foundation

public enum TrainingEnvironment: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case fullGym = "full_gym"
    case homeDumbbells = "home_dumbbells"
    case bodyweightOnly = "bodyweight_only"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .fullGym: return "building.2.fill"
        case .homeDumbbells: return "dumbbell.fill"
        case .bodyweightOnly: return "figure.strengthtraining.functional"
        }
    }

    public func supports(required: TrainingEnvironment) -> Bool {
        switch self {
        case .fullGym:
            return true
        case .homeDumbbells:
            return required != .fullGym
        case .bodyweightOnly:
            return required == .bodyweightOnly
        }
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .fullGym: return L10n.string("Full Gym", locale: locale)
        case .homeDumbbells: return L10n.string("Home Dumbbells & Bench", locale: locale)
        case .bodyweightOnly: return L10n.string("Bodyweight Only", locale: locale)
        }
    }

    public func localizedSubtitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .fullGym: return L10n.string("Barbells, cables, machines, and dumbbells", locale: locale)
        case .homeDumbbells: return L10n.string("Adjustable dumbbells and a workout bench", locale: locale)
        case .bodyweightOnly: return L10n.string("Train anywhere with zero weights", locale: locale)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = TrainingEnvironment(rawValue: raw) ?? .fullGym
    }
}

public enum OnboardingFocusArea: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case fullBody = "full_body"
    case upperBody = "upper_body"
    case lowerAndGlutes = "lower_glutes"
    case armsAndShoulders = "arms_shoulders"
    case coreAndConditioning = "core_conditioning"

    public var id: String { rawValue }

    public var mappedMuscleGroups: [MuscleGroup] {
        switch self {
        case .fullBody:
            return [.chest, .lats, .upperBack, .quadriceps, .hamstrings, .glutes, .abs]
        case .upperBody:
            return [.chest, .lats, .upperBack, .frontDelts, .middleDelts, .rearDelts]
        case .lowerAndGlutes:
            return [.glutes, .quadriceps, .hamstrings, .abductors, .adductors, .calves]
        case .armsAndShoulders:
            return [.biceps, .triceps, .frontDelts, .middleDelts, .rearDelts]
        case .coreAndConditioning:
            return [.abs, .cardio, .fullBody]
        }
    }

    public var iconName: String {
        switch self {
        case .fullBody: return "figure.core.training"
        case .upperBody: return "figure.strengthtraining.traditional"
        case .lowerAndGlutes: return "sparkles"
        case .armsAndShoulders: return "dumbbell.fill"
        case .coreAndConditioning: return "flame.fill"
        }
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .fullBody: return L10n.string("Balanced Full Body", locale: locale)
        case .upperBody: return L10n.string("Upper Body & Back", locale: locale)
        case .lowerAndGlutes: return L10n.string("Glutes & Lower Body", locale: locale)
        case .armsAndShoulders: return L10n.string("Arms & Shoulders", locale: locale)
        case .coreAndConditioning: return L10n.string("Core & Conditioning", locale: locale)
        }
    }

    public func localizedSubtitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .fullBody: return L10n.string("Even strength and muscle across every major muscle group", locale: locale)
        case .upperBody: return L10n.string("Chest, lats, mid-back, and shoulder posture", locale: locale)
        case .lowerAndGlutes: return L10n.string("Glutes, quads, hamstrings, and hip strength", locale: locale)
        case .armsAndShoulders: return L10n.string("Biceps, triceps, and 3D deltoid definition", locale: locale)
        case .coreAndConditioning: return L10n.string("Deep core stability, stamina, and calorie burn", locale: locale)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = OnboardingFocusArea(rawValue: raw) ?? .fullBody
    }
}

public enum OnboardingCompletionMode: String, Codable, CaseIterable, Sendable {
    case freshStart
    case demoData
    case retake
}

public struct OnboardingSurveyInput: Codable, Equatable, Hashable, Sendable {
    public var language: AppLanguage
    public var units: UnitPreferences
    public var gender: BiologicalSexOption
    public var primaryGoal: ProgramGoal
    public var focusAreas: [OnboardingFocusArea]
    public var focusMuscles: [MuscleGroup]
    public var experienceLevel: ProgramLevel
    public var daysPerWeek: Int
    public var minutesPerSession: Int
    public var equipment: TrainingEnvironment
    public var ageYears: Int?
    public var dateOfBirth: Date?
    public var heightCm: Double?
    public var currentWeightKg: Double?
    public var targetWeightKg: Double?
    public var activityLevel: ActivityLevel
    public var injuryProfile: InjuryProfile
    public var includeWarmupAndCooldown: Bool

    public static let `default` = OnboardingSurveyInput()

    public init(
        language: AppLanguage = .system,
        units: UnitPreferences = .default,
        gender: BiologicalSexOption = .notSpecified,
        primaryGoal: ProgramGoal = .muscleBuilding,
        focusAreas: [OnboardingFocusArea] = [],
        focusMuscles: [MuscleGroup] = [],
        experienceLevel: ProgramLevel = .beginner,
        daysPerWeek: Int = 3,
        minutesPerSession: Int = 45,
        equipment: TrainingEnvironment = .fullGym,
        ageYears: Int? = nil,
        dateOfBirth: Date? = nil,
        heightCm: Double? = nil,
        currentWeightKg: Double? = nil,
        targetWeightKg: Double? = nil,
        activityLevel: ActivityLevel = .moderatelyActive,
        injuryProfile: InjuryProfile = .none,
        includeWarmupAndCooldown: Bool = true
    ) {
        self.language = language
        self.units = units
        self.gender = gender
        self.primaryGoal = primaryGoal
        self.focusAreas = focusAreas
        self.focusMuscles = focusMuscles
        self.experienceLevel = experienceLevel
        self.daysPerWeek = max(1, min(7, daysPerWeek))
        self.minutesPerSession = max(15, min(120, minutesPerSession))
        self.equipment = equipment
        self.ageYears = ageYears
        self.dateOfBirth = dateOfBirth
        self.heightCm = heightCm
        self.currentWeightKg = currentWeightKg
        self.targetWeightKg = targetWeightKg
        self.activityLevel = activityLevel
        self.injuryProfile = injuryProfile
        self.includeWarmupAndCooldown = includeWarmupAndCooldown
    }

    private enum CodingKeys: String, CodingKey {
        case language
        case units
        case gender
        case primaryGoal
        case focusAreas
        case focusMuscles
        case experienceLevel
        case daysPerWeek
        case minutesPerSession
        case equipment
        case ageYears
        case dateOfBirth
        case heightCm
        case currentWeightKg
        case targetWeightKg
        case activityLevel
        case injuryProfile
        case includeWarmupAndCooldown
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            language: try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system,
            units: try c.decodeIfPresent(UnitPreferences.self, forKey: .units) ?? .default,
            gender: try c.decodeIfPresent(BiologicalSexOption.self, forKey: .gender) ?? .notSpecified,
            primaryGoal: try c.decodeIfPresent(ProgramGoal.self, forKey: .primaryGoal) ?? .muscleBuilding,
            focusAreas: try c.decodeIfPresent([OnboardingFocusArea].self, forKey: .focusAreas) ?? [],
            focusMuscles: try c.decodeIfPresent([MuscleGroup].self, forKey: .focusMuscles) ?? [],
            experienceLevel: try c.decodeIfPresent(ProgramLevel.self, forKey: .experienceLevel) ?? .beginner,
            daysPerWeek: try c.decodeIfPresent(Int.self, forKey: .daysPerWeek) ?? 3,
            minutesPerSession: try c.decodeIfPresent(Int.self, forKey: .minutesPerSession) ?? 45,
            equipment: try c.decodeIfPresent(TrainingEnvironment.self, forKey: .equipment) ?? .fullGym,
            ageYears: try c.decodeIfPresent(Int.self, forKey: .ageYears),
            dateOfBirth: try c.decodeIfPresent(Date.self, forKey: .dateOfBirth),
            heightCm: try c.decodeIfPresent(Double.self, forKey: .heightCm),
            currentWeightKg: try c.decodeIfPresent(Double.self, forKey: .currentWeightKg),
            targetWeightKg: try c.decodeIfPresent(Double.self, forKey: .targetWeightKg),
            activityLevel: try c.decodeIfPresent(ActivityLevel.self, forKey: .activityLevel) ?? .moderatelyActive,
            injuryProfile: try c.decodeIfPresent(InjuryProfile.self, forKey: .injuryProfile) ?? .none,
            includeWarmupAndCooldown: try c.decodeIfPresent(Bool.self, forKey: .includeWarmupAndCooldown) ?? true
        )
    }

    public var effectiveFocusMuscles: Set<MuscleGroup> {
        var muscles = Set(focusMuscles)
        for area in focusAreas {
            muscles.formUnion(area.mappedMuscleGroups)
        }
        return muscles
    }

    public func effectiveAge(asOf referenceDate: Date = Date()) -> Int {
        if let dateOfBirth {
            let cal = Calendar(identifier: .gregorian)
            let years = cal.dateComponents([.year], from: dateOfBirth, to: referenceDate).year ?? 30
            return max(10, min(120, years))
        }
        if let ageYears {
            return max(10, min(120, ageYears))
        }
        return 30
    }

    public func toBiometricProfileInput(asOf referenceDate: Date = Date()) -> BiometricProfileInput {
        let resolvedHeight: Double = {
            if let heightCm, heightCm.isFinite, heightCm > 0 {
                return heightCm
            }
            return 172.0
        }()
        let resolvedWeight: Double = {
            if let currentWeightKg, currentWeightKg.isFinite, currentWeightKg > 0 {
                return currentWeightKg
            }
            return 75.0
        }()
        return BiometricProfileInput(
            gender: gender,
            ageYears: effectiveAge(asOf: referenceDate),
            heightCm: resolvedHeight,
            weightKg: resolvedWeight,
            activityLevel: activityLevel
        )
    }

    public func toUserProfile(existing: UserProfile = .default) -> UserProfile {
        var next = existing
        if gender != .notSpecified {
            next.gender = gender
            next.overrides.genderOverridden = true
        }
        if let dateOfBirth {
            next.dateOfBirth = dateOfBirth
            next.manualAgeYears = nil
            next.overrides.dateOfBirthOverridden = true
        } else if let ageYears {
            next.dateOfBirth = nil
            next.manualAgeYears = max(10, min(120, ageYears))
            next.overrides.dateOfBirthOverridden = true
        }
        if let heightCm, heightCm.isFinite, heightCm > 0 {
            next.heightCm = heightCm
            next.overrides.heightOverridden = true
        }
        if let currentWeightKg, currentWeightKg.isFinite, currentWeightKg > 0 {
            next.currentWeightKg = currentWeightKg
            next.overrides.weightOverridden = true
        }
        next.activityLevel = activityLevel
        return next
    }
}
