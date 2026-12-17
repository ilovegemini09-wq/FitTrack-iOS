import Foundation

public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public var updatedAt: Date
    public var dateKey: String
    public var languageCode: String
    public var weeklyWorkoutsCompleted: Int
    public var weeklyWorkoutsGoal: Int
    public var currentStreakDays: Int
    public var hasActiveWorkout: Bool
    public var activeWorkoutTitle: String?
    public var upNextProgramId: String?
    public var upNextProgramName: String?
    public var upNextDayId: String?
    public var upNextDayTitle: String?
    public var upNextDaySubtitle: String?
    public var upNextEstimatedMinutes: Int?
    public var todayActiveKcal: Int
    public var todaySteps: Int

    public init(
        updatedAt: Date = Date(),
        dateKey: String = WidgetSnapshot.currentLocalDateKey(),
        languageCode: String = "en",
        weeklyWorkoutsCompleted: Int = 0,
        weeklyWorkoutsGoal: Int = 4,
        currentStreakDays: Int = 0,
        hasActiveWorkout: Bool = false,
        activeWorkoutTitle: String? = nil,
        upNextProgramId: String? = nil,
        upNextProgramName: String? = nil,
        upNextDayId: String? = nil,
        upNextDayTitle: String? = nil,
        upNextDaySubtitle: String? = nil,
        upNextEstimatedMinutes: Int? = nil,
        todayActiveKcal: Int = 0,
        todaySteps: Int = 0
    ) {
        self.updatedAt = updatedAt
        self.dateKey = dateKey
        self.languageCode = languageCode
        self.weeklyWorkoutsCompleted = max(0, weeklyWorkoutsCompleted)
        self.weeklyWorkoutsGoal = max(1, weeklyWorkoutsGoal)
        self.currentStreakDays = max(0, currentStreakDays)
        self.hasActiveWorkout = hasActiveWorkout
        self.activeWorkoutTitle = activeWorkoutTitle
        self.upNextProgramId = upNextProgramId
        self.upNextProgramName = upNextProgramName
        self.upNextDayId = upNextDayId
        self.upNextDayTitle = upNextDayTitle
        self.upNextDaySubtitle = upNextDaySubtitle
        self.upNextEstimatedMinutes = upNextEstimatedMinutes
        self.todayActiveKcal = max(0, todayActiveKcal)
        self.todaySteps = max(0, todaySteps)
    }

    public var weeklyProgressFraction: Double {
        let goal = Double(max(1, weeklyWorkoutsGoal))
        return min(1.0, max(0.0, Double(max(0, weeklyWorkoutsCompleted)) / goal))
    }

    public func effectiveTodayActiveKcal(forDateKey currentDateKey: String = WidgetSnapshot.currentLocalDateKey()) -> Int {
        dateKey == currentDateKey ? max(0, todayActiveKcal) : 0
    }

    public func effectiveTodaySteps(forDateKey currentDateKey: String = WidgetSnapshot.currentLocalDateKey()) -> Int {
        dateKey == currentDateKey ? max(0, todaySteps) : 0
    }

    public static func currentLocalDateKey(now: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "en_US_POSIX")
        cal.timeZone = .autoupdatingCurrent
        let comps = cal.dateComponents([.year, .month, .day], from: now)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static var placeholder: WidgetSnapshot {
        WidgetSnapshot(
            updatedAt: Date(),
            dateKey: currentLocalDateKey(),
            languageCode: Locale.preferredLanguages.first?.lowercased().hasPrefix("vi") == true ? "vi" : "en",
            weeklyWorkoutsCompleted: 3,
            weeklyWorkoutsGoal: 4,
            currentStreakDays: 5,
            hasActiveWorkout: false,
            activeWorkoutTitle: nil,
            upNextProgramId: "prog-ppl-strength",
            upNextProgramName: "Push Pull Legs",
            upNextDayId: "ppl-push-a",
            upNextDayTitle: "Push A · Chest & Shoulders",
            upNextDaySubtitle: "Bench, Incline, OHP, Triceps",
            upNextEstimatedMinutes: 55,
            todayActiveKcal: 420,
            todaySteps: 6450
        )
    }
}
