import Foundation

public struct ActiveWorkoutDraft: Codable, Equatable, Sendable {
    public var title: String
    public var startedAt: Date
    public var exercises: [WorkoutExerciseLog]
    public var restEndDate: Date?
    public var restTotalSec: Int?
    public var restExerciseName: String?
    public var programId: String?
    public var programDayId: String?
    public var routineId: String?
    public var estimatedMinutes: Int?

    // Phase B mid-workout coaching telemetry (all backward-compatible / local-only)
    public var lastSetCompletedAt: Date?
    public var lastRestExpiredAt: Date?
    public var restOverrunCount: Int
    public var highEffortEarlyCount: Int
    public var easyPaceCount: Int
    public var dismissedCoachPromptIDs: [String]
    public var midWorkoutAdjustmentKind: MidWorkoutCoachAdjustmentKind?
    public var countedHighEffortSetIDs: [String]

    // Smart Focus Mode & adaptive recommendation state (backward-compatible / local-only)
    public var collapsedExerciseIDs: [String]
    public var manuallyEditedSetIDs: [String]
    public var recommendationHintsByExerciseID: [String: String]

    // Warm-up & Cool-down phase metadata (backward-compatible / local-only)
    public var exercisePhasesByLogID: [String: WorkoutPhase]
    public var targetHoldSecByLogID: [String: Int]

    // Auto-swapped injury tracking: log.id -> original exerciseId (backward-compatible / local-only)
    public var injurySwapOriginByLogID: [String: String]

    public init(
        title: String,
        startedAt: Date = Date(),
        exercises: [WorkoutExerciseLog] = [],
        restEndDate: Date? = nil,
        restTotalSec: Int? = nil,
        restExerciseName: String? = nil,
        programId: String? = nil,
        programDayId: String? = nil,
        routineId: String? = nil,
        estimatedMinutes: Int? = nil,
        lastSetCompletedAt: Date? = nil,
        lastRestExpiredAt: Date? = nil,
        restOverrunCount: Int = 0,
        highEffortEarlyCount: Int = 0,
        easyPaceCount: Int = 0,
        dismissedCoachPromptIDs: [String] = [],
        midWorkoutAdjustmentKind: MidWorkoutCoachAdjustmentKind? = nil,
        countedHighEffortSetIDs: [String] = [],
        collapsedExerciseIDs: [String] = [],
        manuallyEditedSetIDs: [String] = [],
        recommendationHintsByExerciseID: [String: String] = [:],
        exercisePhasesByLogID: [String: WorkoutPhase] = [:],
        targetHoldSecByLogID: [String: Int] = [:],
        injurySwapOriginByLogID: [String: String] = [:]
    ) {
        self.title = title
        self.startedAt = startedAt
        self.exercises = exercises
        self.restEndDate = restEndDate
        self.restTotalSec = restTotalSec
        self.restExerciseName = restExerciseName
        self.programId = programId
        self.programDayId = programDayId
        self.routineId = routineId
        self.estimatedMinutes = estimatedMinutes
        self.lastSetCompletedAt = lastSetCompletedAt
        self.lastRestExpiredAt = lastRestExpiredAt
        self.restOverrunCount = restOverrunCount
        self.highEffortEarlyCount = highEffortEarlyCount
        self.easyPaceCount = easyPaceCount
        self.dismissedCoachPromptIDs = dismissedCoachPromptIDs
        self.midWorkoutAdjustmentKind = midWorkoutAdjustmentKind
        self.countedHighEffortSetIDs = countedHighEffortSetIDs
        self.collapsedExerciseIDs = collapsedExerciseIDs
        self.manuallyEditedSetIDs = manuallyEditedSetIDs
        self.recommendationHintsByExerciseID = recommendationHintsByExerciseID
        self.exercisePhasesByLogID = exercisePhasesByLogID
        self.targetHoldSecByLogID = targetHoldSecByLogID
        self.injurySwapOriginByLogID = injurySwapOriginByLogID
    }

    private enum CodingKeys: String, CodingKey {
        case title
        case startedAt
        case exercises
        case restEndDate
        case restTotalSec
        case restExerciseName
        case programId
        case programDayId
        case routineId
        case estimatedMinutes
        case lastSetCompletedAt
        case lastRestExpiredAt
        case restOverrunCount
        case highEffortEarlyCount
        case easyPaceCount
        case dismissedCoachPromptIDs
        case midWorkoutAdjustmentKind
        case countedHighEffortSetIDs
        case collapsedExerciseIDs
        case manuallyEditedSetIDs
        case recommendationHintsByExerciseID
        case exercisePhasesByLogID
        case targetHoldSecByLogID
        case injurySwapOriginByLogID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try container.decode(String.self, forKey: .title)
        self.startedAt = try container.decode(Date.self, forKey: .startedAt)
        self.exercises = try container.decodeIfPresent([WorkoutExerciseLog].self, forKey: .exercises) ?? []
        self.restEndDate = try container.decodeIfPresent(Date.self, forKey: .restEndDate)
        self.restTotalSec = try container.decodeIfPresent(Int.self, forKey: .restTotalSec)
        self.restExerciseName = try container.decodeIfPresent(String.self, forKey: .restExerciseName)
        self.programId = try container.decodeIfPresent(String.self, forKey: .programId)
        self.programDayId = try container.decodeIfPresent(String.self, forKey: .programDayId)
        self.routineId = try container.decodeIfPresent(String.self, forKey: .routineId)
        self.estimatedMinutes = try container.decodeIfPresent(Int.self, forKey: .estimatedMinutes)
        self.lastSetCompletedAt = try container.decodeIfPresent(Date.self, forKey: .lastSetCompletedAt)
        self.lastRestExpiredAt = try container.decodeIfPresent(Date.self, forKey: .lastRestExpiredAt)
        self.restOverrunCount = try container.decodeIfPresent(Int.self, forKey: .restOverrunCount) ?? 0
        self.highEffortEarlyCount = try container.decodeIfPresent(Int.self, forKey: .highEffortEarlyCount) ?? 0
        self.easyPaceCount = try container.decodeIfPresent(Int.self, forKey: .easyPaceCount) ?? 0
        self.dismissedCoachPromptIDs = try container.decodeIfPresent([String].self, forKey: .dismissedCoachPromptIDs) ?? []
        self.midWorkoutAdjustmentKind = try container.decodeIfPresent(MidWorkoutCoachAdjustmentKind.self, forKey: .midWorkoutAdjustmentKind)
        self.countedHighEffortSetIDs = try container.decodeIfPresent([String].self, forKey: .countedHighEffortSetIDs) ?? []
        self.collapsedExerciseIDs = try container.decodeIfPresent([String].self, forKey: .collapsedExerciseIDs) ?? []
        self.manuallyEditedSetIDs = try container.decodeIfPresent([String].self, forKey: .manuallyEditedSetIDs) ?? []
        self.recommendationHintsByExerciseID = try container.decodeIfPresent([String: String].self, forKey: .recommendationHintsByExerciseID) ?? [:]
        self.exercisePhasesByLogID = try container.decodeIfPresent([String: WorkoutPhase].self, forKey: .exercisePhasesByLogID) ?? [:]
        self.targetHoldSecByLogID = try container.decodeIfPresent([String: Int].self, forKey: .targetHoldSecByLogID) ?? [:]
        self.injurySwapOriginByLogID = try container.decodeIfPresent([String: String].self, forKey: .injurySwapOriginByLogID) ?? [:]
    }
}

public struct RoutineTemplate: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var ids: [String]
    public var programId: String?
    public var programDayId: String?
    public var prescriptions: [ProgramExercisePrescription]?

    public init(
        id: String,
        title: String,
        subtitle: String,
        ids: [String],
        programId: String? = nil,
        programDayId: String? = nil,
        prescriptions: [ProgramExercisePrescription]? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.ids = ids
        self.programId = programId
        self.programDayId = programDayId
        self.prescriptions = prescriptions
    }

    public static let defaults: [RoutineTemplate] = [
        RoutineTemplate(
            id: "routine-upper-strength",
            title: "Upper Strength",
            subtitle: "Bench, Row, OHP, Laterals",
            ids: ["bench-press-barbell", "barbell-row", "overhead-press", "lateral-raise"]
        ),
        RoutineTemplate(
            id: "routine-lower-power",
            title: "Lower Power",
            subtitle: "Squat, RDL, Split Squat, Core",
            ids: ["back-squat-barbell", "romanian-deadlift", "bulgarian-split-squat", "hanging-leg-raise"]
        ),
        RoutineTemplate(
            id: "routine-posterior-pull",
            title: "Posterior & Pull",
            subtitle: "Deadlift, Incline, Pull-Ups",
            ids: ["deadlift-barbell", "incline-db-press", "pull-up", "ez-bar-curl"]
        ),
        RoutineTemplate(
            id: "routine-run-core",
            title: "Run & Core",
            subtitle: "Outdoor Run, Cable Crunch",
            ids: ["outdoor-running", "cable-crunch"]
        ),
    ]

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        if let match = Self.defaults.first(where: { $0.id == id && $0.title == title }) {
            return L10n.string(match.title, locale: locale)
        }
        if let programId, let programDayId,
           let (_, day) = ProgramCatalog.day(programId: programId, dayId: programDayId),
           day.titleKey == title {
            return day.localizedTitle(locale: locale)
        }
        return L10n.string(title, locale: locale)
    }

    public func localizedSubtitle(locale: Locale = AppLocalization.currentLocale) -> String {
        if let match = Self.defaults.first(where: { $0.id == id && $0.subtitle == subtitle }) {
            return L10n.string(match.subtitle, locale: locale)
        }
        if let programId, let programDayId,
           let (_, day) = ProgramCatalog.day(programId: programId, dayId: programDayId),
           day.focusKey == subtitle {
            return day.localizedFocus(locale: locale)
        }
        return L10n.string(subtitle, locale: locale)
    }
}
