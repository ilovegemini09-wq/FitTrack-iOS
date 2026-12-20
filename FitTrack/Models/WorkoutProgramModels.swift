import Foundation
import SwiftUI

public enum ProgramGoal: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case muscleBuilding = "Muscle Building"
    case glutesAndToning = "Glutes & Toning"
    case fatLossRecomp = "Fat Loss & Recomp"

    public var id: String { rawValue }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(rawValue, locale: locale)
    }

    public func localizedShortBadge(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .muscleBuilding: return L10n.string("Muscle", locale: locale)
        case .glutesAndToning: return L10n.string("Glutes", locale: locale)
        case .fatLossRecomp: return L10n.string("Fat Loss", locale: locale)
        }
    }

    public var iconName: String {
        switch self {
        case .muscleBuilding: return "dumbbell.fill"
        case .glutesAndToning: return "sparkles"
        case .fatLossRecomp: return "flame.fill"
        }
    }

    public var accentColor: Color {
        switch self {
        case .muscleBuilding: return AppTheme.electricBlue
        case .glutesAndToning: return Color(hex: 0xEC4899)
        case .fatLossRecomp: return AppTheme.coralOrange
        }
    }
}

public enum ProgramLevel: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case beginner = "Beginner"
    case intermediate = "Intermediate"
    case allLevels = "All Levels"

    public var id: String { rawValue }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(rawValue, locale: locale)
    }
}

public enum WorkoutPhase: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case warmup
    case main
    case cooldown

    public var id: String { rawValue }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .warmup: return L10n.string("Warm-Up", locale: locale)
        case .main: return L10n.string("Main Workout", locale: locale)
        case .cooldown: return L10n.string("Cool-Down & Stretch", locale: locale)
        }
    }

    public var iconName: String {
        switch self {
        case .warmup: return "flame.fill"
        case .main: return "dumbbell.fill"
        case .cooldown: return "wind"
        }
    }

    public var accentColor: Color {
        switch self {
        case .warmup: return Color(hex: 0xF59E0B)
        case .main: return AppTheme.electricBlue
        case .cooldown: return AppTheme.tealCyan
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = WorkoutPhase(rawValue: raw) ?? .main
    }
}

public struct ProgramExercisePrescription: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var exerciseId: String
    public var sets: Int
    public var repRange: String
    public var restSec: Int
    public var targetRPE: Double?
    public var targetDurationMin: Int?
    public var noteKey: String?
    public var phase: WorkoutPhase?
    public var targetHoldSec: Int?

    public init(
        id: String? = nil,
        exerciseId: String,
        sets: Int,
        repRange: String,
        restSec: Int,
        targetRPE: Double? = nil,
        targetDurationMin: Int? = nil,
        noteKey: String? = nil,
        phase: WorkoutPhase? = nil,
        targetHoldSec: Int? = nil
    ) {
        self.id = id ?? "\(exerciseId)-\(sets)-\(repRange)"
        self.exerciseId = exerciseId
        self.sets = sets
        self.repRange = repRange
        self.restSec = restSec
        self.targetRPE = targetRPE
        self.targetDurationMin = targetDurationMin
        self.noteKey = noteKey
        self.phase = phase
        self.targetHoldSec = targetHoldSec
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case exerciseId
        case sets
        case repRange
        case restSec
        case targetRPE
        case targetDurationMin
        case noteKey
        case phase
        case targetHoldSec
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let exerciseId = try c.decode(String.self, forKey: .exerciseId)
        let sets = try c.decode(Int.self, forKey: .sets)
        let repRange = try c.decode(String.self, forKey: .repRange)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? "\(exerciseId)-\(sets)-\(repRange)"
        self.exerciseId = exerciseId
        self.sets = sets
        self.repRange = repRange
        self.restSec = try c.decode(Int.self, forKey: .restSec)
        self.targetRPE = try c.decodeIfPresent(Double.self, forKey: .targetRPE)
        self.targetDurationMin = try c.decodeIfPresent(Int.self, forKey: .targetDurationMin)
        self.noteKey = try c.decodeIfPresent(String.self, forKey: .noteKey)
        self.phase = try c.decodeIfPresent(WorkoutPhase.self, forKey: .phase)
        self.targetHoldSec = try c.decodeIfPresent(Int.self, forKey: .targetHoldSec)
    }

    public var resolvedPhase: WorkoutPhase { phase ?? .main }

    public var defaultRepsValue: Int {
        let digits = repRange.prefix(while: { $0.isNumber })
        if let parsed = Int(digits), parsed > 0 {
            return parsed
        }
        return 10
    }

    public func localizedRepRange(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(repRange, locale: locale)
    }

    public func localizedNote(locale: Locale = AppLocalization.currentLocale) -> String? {
        noteKey.map { L10n.string($0, locale: locale) }
    }

    public func formattedSummary(locale: Locale = AppLocalization.currentLocale) -> String {
        let repDisplay = localizedRepRange(locale: locale)
        var base = "\(sets) × \(repDisplay)"
        if let targetRPE, resolvedPhase == .main {
            base += " · RPE \(UnitConverter.formatNumber(targetRPE))"
        }
        return base
    }

    public func formattedRest(locale: Locale = AppLocalization.currentLocale) -> String {
        guard restSec > 0 else { return L10n.string("No rest", locale: locale) }
        if restSec % 60 == 0 {
            return L10n.format("%lldm rest", locale: locale, restSec / 60)
        }
        return L10n.format("%llds rest", locale: locale, restSec)
    }

    public func workoutLogNote(locale: Locale = AppLocalization.currentLocale) -> String {
        let targetPrefix = L10n.format("Target: %@", locale: locale, formattedSummary(locale: locale))
        if let cue = localizedNote(locale: locale), !cue.isEmpty {
            return "\(targetPrefix) · \(cue)"
        }
        return targetPrefix
    }
}

public struct ProgramDay: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var dayNumber: Int
    public var titleKey: String
    public var focusKey: String
    public var estimatedMinutes: Int
    public var prescriptions: [ProgramExercisePrescription]

    public init(
        id: String,
        dayNumber: Int,
        titleKey: String,
        focusKey: String,
        estimatedMinutes: Int,
        prescriptions: [ProgramExercisePrescription]
    ) {
        self.id = id
        self.dayNumber = dayNumber
        self.titleKey = titleKey
        self.focusKey = focusKey
        self.estimatedMinutes = estimatedMinutes
        self.prescriptions = prescriptions
    }

    public var exerciseIDs: [String] {
        prescriptions.map(\.exerciseId)
    }

    public var totalSets: Int {
        prescriptions.reduce(0) { $0 + $1.sets }
    }

    public var warmupPrescriptions: [ProgramExercisePrescription] {
        prescriptions.filter { $0.resolvedPhase == .warmup }
    }

    public var mainPrescriptions: [ProgramExercisePrescription] {
        prescriptions.filter { $0.resolvedPhase == .main }
    }

    public var cooldownPrescriptions: [ProgramExercisePrescription] {
        prescriptions.filter { $0.resolvedPhase == .cooldown }
    }

    public var mainTotalSets: Int {
        mainPrescriptions.reduce(0) { $0 + $1.sets }
    }

    public var hasMobilityPhases: Bool {
        !warmupPrescriptions.isEmpty || !cooldownPrescriptions.isEmpty
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(titleKey, locale: locale)
    }

    public func localizedFocus(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(focusKey, locale: locale)
    }
}

public struct WorkoutProgram: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var titleKey: String
    public var subtitleKey: String
    public var overviewKey: String
    public var goal: ProgramGoal
    public var level: ProgramLevel
    public var daysPerWeek: Int
    public var scheduleBadgeKey: String
    public var durationWeeks: Int
    public var minutesPerSession: Int
    public var audienceTagKey: String
    public var iconName: String
    public var requiredEquipment: TrainingEnvironment
    public var supportedDayCounts: [Int]
    public var targetFocusAreas: [OnboardingFocusArea]
    public var targetMuscles: [MuscleGroup]
    public var recommendedGenderAffinity: BiologicalSexOption?
    public var days: [ProgramDay]

    public init(
        id: String,
        titleKey: String,
        subtitleKey: String,
        overviewKey: String,
        goal: ProgramGoal,
        level: ProgramLevel,
        daysPerWeek: Int,
        scheduleBadgeKey: String,
        durationWeeks: Int,
        minutesPerSession: Int,
        audienceTagKey: String,
        iconName: String,
        requiredEquipment: TrainingEnvironment = .fullGym,
        supportedDayCounts: [Int]? = nil,
        targetFocusAreas: [OnboardingFocusArea] = [.fullBody],
        targetMuscles: [MuscleGroup] = [],
        recommendedGenderAffinity: BiologicalSexOption? = nil,
        days: [ProgramDay]
    ) {
        self.id = id
        self.titleKey = titleKey
        self.subtitleKey = subtitleKey
        self.overviewKey = overviewKey
        self.goal = goal
        self.level = level
        self.daysPerWeek = daysPerWeek
        self.scheduleBadgeKey = scheduleBadgeKey
        self.durationWeeks = durationWeeks
        self.minutesPerSession = minutesPerSession
        self.audienceTagKey = audienceTagKey
        self.iconName = iconName
        self.requiredEquipment = requiredEquipment
        self.supportedDayCounts = (supportedDayCounts?.isEmpty == false) ? supportedDayCounts! : [daysPerWeek]
        self.targetFocusAreas = targetFocusAreas
        self.targetMuscles = targetMuscles
        self.recommendedGenderAffinity = recommendedGenderAffinity
        self.days = days
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case titleKey
        case subtitleKey
        case overviewKey
        case goal
        case level
        case daysPerWeek
        case scheduleBadgeKey
        case durationWeeks
        case minutesPerSession
        case audienceTagKey
        case iconName
        case requiredEquipment
        case supportedDayCounts
        case targetFocusAreas
        case targetMuscles
        case recommendedGenderAffinity
        case days
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let daysPerWeek = try c.decode(Int.self, forKey: .daysPerWeek)
        let decodedDayCounts = try c.decodeIfPresent([Int].self, forKey: .supportedDayCounts)

        self.id = try c.decode(String.self, forKey: .id)
        self.titleKey = try c.decode(String.self, forKey: .titleKey)
        self.subtitleKey = try c.decode(String.self, forKey: .subtitleKey)
        self.overviewKey = try c.decode(String.self, forKey: .overviewKey)
        self.goal = try c.decode(ProgramGoal.self, forKey: .goal)
        self.level = try c.decode(ProgramLevel.self, forKey: .level)
        self.daysPerWeek = daysPerWeek
        self.scheduleBadgeKey = try c.decode(String.self, forKey: .scheduleBadgeKey)
        self.durationWeeks = try c.decode(Int.self, forKey: .durationWeeks)
        self.minutesPerSession = try c.decode(Int.self, forKey: .minutesPerSession)
        self.audienceTagKey = try c.decode(String.self, forKey: .audienceTagKey)
        self.iconName = try c.decode(String.self, forKey: .iconName)
        self.requiredEquipment = try c.decodeIfPresent(TrainingEnvironment.self, forKey: .requiredEquipment) ?? .fullGym
        self.supportedDayCounts = (decodedDayCounts?.isEmpty == false) ? decodedDayCounts! : [daysPerWeek]
        self.targetFocusAreas = try c.decodeIfPresent([OnboardingFocusArea].self, forKey: .targetFocusAreas) ?? [.fullBody]
        self.targetMuscles = try c.decodeIfPresent([MuscleGroup].self, forKey: .targetMuscles) ?? []
        self.recommendedGenderAffinity = try c.decodeIfPresent(BiologicalSexOption.self, forKey: .recommendedGenderAffinity)
        self.days = try c.decode([ProgramDay].self, forKey: .days)
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(titleKey, locale: locale)
    }

    public func localizedSubtitle(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(subtitleKey, locale: locale)
    }

    public func localizedOverview(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(overviewKey, locale: locale)
    }

    public func localizedScheduleBadge(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(scheduleBadgeKey, locale: locale)
    }

    public func localizedAudienceTag(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(audienceTagKey, locale: locale)
    }
}

public struct ActiveProgramState: Codable, Equatable, Hashable, Sendable {
    public var programId: String
    public var completedDayIDs: [String]
    public var completedCycles: Int
    public var startedAt: Date
    public var appliedSurvey: OnboardingSurveyInput?

    public init(
        programId: String,
        completedDayIDs: [String] = [],
        completedCycles: Int = 0,
        startedAt: Date = Date(),
        appliedSurvey: OnboardingSurveyInput? = nil
    ) {
        self.programId = programId
        self.completedDayIDs = completedDayIDs
        self.completedCycles = completedCycles
        self.startedAt = startedAt
        self.appliedSurvey = appliedSurvey
    }

    private enum CodingKeys: String, CodingKey {
        case programId
        case completedDayIDs
        case completedCycles
        case startedAt
        case appliedSurvey
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.programId = try c.decode(String.self, forKey: .programId)
        self.completedDayIDs = try c.decodeIfPresent([String].self, forKey: .completedDayIDs) ?? []
        self.completedCycles = try c.decodeIfPresent(Int.self, forKey: .completedCycles) ?? 0
        self.startedAt = try c.decodeIfPresent(Date.self, forKey: .startedAt) ?? Date()
        self.appliedSurvey = try c.decodeIfPresent(OnboardingSurveyInput.self, forKey: .appliedSurvey)
    }

    public func nextDay(in program: WorkoutProgram) -> ProgramDay? {
        let completedSet = Set(completedDayIDs)
        return program.days.first { !completedSet.contains($0.id) } ?? program.days.first
    }
}
