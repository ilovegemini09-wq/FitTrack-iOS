import Foundation

public struct ActiveWorkoutDraft: Codable, Equatable, Sendable {
    public var title: String
    public var startedAt: Date
    public var exercises: [WorkoutExerciseLog]
    public var restEndDate: Date?
    public var restTotalSec: Int?
    public var restExerciseName: String?

    public init(
        title: String,
        startedAt: Date = Date(),
        exercises: [WorkoutExerciseLog] = [],
        restEndDate: Date? = nil,
        restTotalSec: Int? = nil,
        restExerciseName: String? = nil
    ) {
        self.title = title
        self.startedAt = startedAt
        self.exercises = exercises
        self.restEndDate = restEndDate
        self.restTotalSec = restTotalSec
        self.restExerciseName = restExerciseName
    }
}

public struct RoutineTemplate: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var ids: [String]

    public init(id: String, title: String, subtitle: String, ids: [String]) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.ids = ids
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
        return title
    }

    public func localizedSubtitle(locale: Locale = AppLocalization.currentLocale) -> String {
        if let match = Self.defaults.first(where: { $0.id == id && $0.subtitle == subtitle }) {
            return L10n.string(match.subtitle, locale: locale)
        }
        return subtitle
    }
}
