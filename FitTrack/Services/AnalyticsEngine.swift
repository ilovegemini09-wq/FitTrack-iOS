import Foundation

// MARK: - Local Calendar Date Key Helpers

public enum DateKey {
    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "en_US_POSIX")
        return cal
    }()

    public static func format(_ date: Date) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static func parse(_ dateStr: String) -> Date {
        let parts = dateStr.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        comps.hour = 12
        return calendar.date(from: comps) ?? Date()
    }

    public static func addDays(_ delta: Int, to dateStr: String) -> String {
        let base = parse(dateStr)
        let shifted = calendar.date(byAdding: .day, value: delta, to: base) ?? base
        return format(shifted)
    }

    public static func addDays(_ delta: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: delta, to: date) ?? date
    }

    public static func daysBetween(_ startStr: String, _ endStr: String) -> Int {
        let a = calendar.startOfDay(for: parse(startStr))
        let b = calendar.startOfDay(for: parse(endStr))
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    public static func mondayStartKey(for dateStr: String) -> String {
        let date = parse(dateStr)
        let weekday = calendar.component(.weekday, from: date) // 1 = Sun, 2 = Mon ... 7 = Sat
        let diffToMonday = weekday == 1 ? -6 : 2 - weekday
        let monday = calendar.date(byAdding: .day, value: diffToMonday, to: date) ?? date
        return format(monday)
    }

    public static func mondayStartDate(for date: Date) -> Date {
        let start = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: start)
        let diffToMonday = weekday == 1 ? -6 : 2 - weekday
        return calendar.date(byAdding: .day, value: diffToMonday, to: start) ?? start
    }

    public static func formatShort(_ dateStr: String, locale: Locale = AppLocalization.currentLocale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: parse(dateStr))
    }

    public static func formatFull(_ dateStr: String, locale: Locale = AppLocalization.currentLocale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("EEEMMMdyyyy")
        return formatter.string(from: parse(dateStr))
    }

    public static func formatDurationMMSS(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public static func parseDurationMMSS(_ input: String) -> Int {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        if trimmed.contains(":") {
            let parts = trimmed.split(separator: ":", maxSplits: 1)
            let mins = max(0, Int(parts.first ?? "") ?? 0)
            let secs = max(0, Int(parts.count > 1 ? parts[1] : "") ?? 0)
            return mins * 60 + secs
        }
        if let minsDouble = Double(trimmed), minsDouble.isFinite, minsDouble >= 0 {
            return Int((minsDouble * 60.0).rounded())
        }
        return 0
    }
}

// MARK: - Timeframe Types

public enum TimeRangePreset: String, CaseIterable, Identifiable, Sendable {
    case oneMonth = "1M"
    case threeMonths = "3M"
    case sixMonths = "6M"
    case all = "All"

    public var id: String { rawValue }

    public var displayLabel: String {
        L10n.string(rawValue)
    }
}

public enum QuickRangePreset: String, CaseIterable, Identifiable, Sendable {
    case oneWeek = "1W"
    case twoWeeks = "2W"
    case oneYear = "1Y"
    case ytd = "YTD"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .oneWeek: return L10n.string("1 Week")
        case .twoWeeks: return L10n.string("2 Weeks")
        case .oneYear: return L10n.string("1 Year")
        case .ytd: return L10n.string("Year to Date")
        }
    }
}

public enum StatsTimeframe: Equatable, Sendable {
    case standard(TimeRangePreset)
    case quick(QuickRangePreset)
    case custom(startISO: String, endISO: String)

    public struct ResolvedWindow: Equatable, Sendable {
        public let startISO: String?
        public let endISO: String?
        public let prevStartISO: String?
        public let prevEndISO: String?
        public let daysSpan: Int?
        public let shortCode: String
        public let displayLabel: String
        public let eyebrowVolume: String
        public let eyebrowConsistency: String
        public let eyebrowPRs: String
        public let trendPeriodTag: String
    }

    public func resolve(now: Date = Date()) -> ResolvedWindow {
        let todayKey = DateKey.format(now)
        let cal = Calendar(identifier: .gregorian)
        let todayStart = cal.startOfDay(for: now)

        func makeWindow(
            start: Date?,
            end: Date?,
            shortCode: String,
            displayLabel: String,
            eyebrowPrefix: String,
            isCustom: Bool = false,
            trendTag: String
        ) -> ResolvedWindow {
            guard let start, let end else {
                return ResolvedWindow(
                    startISO: nil,
                    endISO: nil,
                    prevStartISO: nil,
                    prevEndISO: nil,
                    daysSpan: nil,
                    shortCode: shortCode,
                    displayLabel: displayLabel,
                    eyebrowVolume: isCustom ? L10n.string("CUSTOM RANGE VOLUME") : L10n.format("%@ TRAINING VOLUME", eyebrowPrefix),
                    eyebrowConsistency: L10n.format("%@ CONSISTENCY", eyebrowPrefix),
                    eyebrowPRs: L10n.format("%@ PERSONAL RECORDS", eyebrowPrefix),
                    trendPeriodTag: trendTag
                )
            }

            let startISO = DateKey.format(start)
            let endISO = DateKey.format(end)
            let daysSpan = max(1, DateKey.daysBetween(startISO, endISO) + 1)
            let prevEnd = DateKey.addDays(-1, to: startISO)
            let prevStart = DateKey.addDays(-(daysSpan - 1), to: prevEnd)

            return ResolvedWindow(
                startISO: startISO,
                endISO: endISO,
                prevStartISO: prevStart,
                prevEndISO: prevEnd,
                daysSpan: daysSpan,
                shortCode: shortCode,
                displayLabel: displayLabel,
                eyebrowVolume: isCustom ? L10n.string("CUSTOM RANGE VOLUME") : L10n.format("%@ TRAINING VOLUME", eyebrowPrefix),
                eyebrowConsistency: L10n.format("%@ CONSISTENCY", eyebrowPrefix),
                eyebrowPRs: L10n.format("%@ PERSONAL RECORDS", eyebrowPrefix),
                trendPeriodTag: trendTag
            )
        }

        switch self {
        case .standard(let preset):
            switch preset {
            case .oneMonth:
                return makeWindow(start: DateKey.addDays(-30, to: todayStart), end: todayStart, shortCode: L10n.string("1M"), displayLabel: L10n.string("1M"), eyebrowPrefix: L10n.string("1-MONTH"), trendTag: L10n.string("prev 1m"))
            case .threeMonths:
                return makeWindow(start: DateKey.addDays(-90, to: todayStart), end: todayStart, shortCode: L10n.string("3M"), displayLabel: L10n.string("3M"), eyebrowPrefix: L10n.string("3-MONTH"), trendTag: L10n.string("prev 3m"))
            case .sixMonths:
                return makeWindow(start: DateKey.addDays(-180, to: todayStart), end: todayStart, shortCode: L10n.string("6M"), displayLabel: L10n.string("6M"), eyebrowPrefix: L10n.string("6-MONTH"), trendTag: L10n.string("prev 6m"))
            case .all:
                return makeWindow(start: nil, end: nil, shortCode: L10n.string("All"), displayLabel: L10n.string("All"), eyebrowPrefix: L10n.string("ALL-TIME"), trendTag: L10n.string("first half"))
            }
        case .quick(let preset):
            switch preset {
            case .oneWeek:
                return makeWindow(start: DateKey.addDays(-6, to: todayStart), end: todayStart, shortCode: L10n.string("1W"), displayLabel: L10n.string("1W"), eyebrowPrefix: L10n.string("1-WEEK"), trendTag: L10n.string("prev 1w"))
            case .twoWeeks:
                return makeWindow(start: DateKey.addDays(-13, to: todayStart), end: todayStart, shortCode: L10n.string("2W"), displayLabel: L10n.string("2W"), eyebrowPrefix: L10n.string("2-WEEK"), trendTag: L10n.string("prev 2w"))
            case .oneYear:
                return makeWindow(start: DateKey.addDays(-365, to: todayStart), end: todayStart, shortCode: L10n.string("1Y"), displayLabel: L10n.string("1Y"), eyebrowPrefix: L10n.string("1-YEAR"), trendTag: L10n.string("prev 1y"))
            case .ytd:
                let year = cal.component(.year, from: todayStart)
                let jan1 = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? todayStart
                return makeWindow(start: jan1, end: todayStart, shortCode: L10n.string("YTD"), displayLabel: L10n.string("YTD"), eyebrowPrefix: L10n.string("YTD"), trendTag: L10n.string("prev period"))
            }
        case .custom(let startISO, let endISO):
            let s = min(startISO, endISO.isEmpty ? todayKey : endISO)
            let e = max(startISO, endISO.isEmpty ? todayKey : endISO)
            let daysSpan = max(1, DateKey.daysBetween(s, e) + 1)
            return makeWindow(
                start: DateKey.parse(s),
                end: DateKey.parse(e),
                shortCode: L10n.format("%lldD", daysSpan),
                displayLabel: "\(DateKey.formatShort(s))–\(DateKey.formatShort(e))",
                eyebrowPrefix: L10n.string("CUSTOM RANGE"),
                isCustom: true,
                trendTag: L10n.format("prev %lldd", daysSpan)
            )
        }
    }
}

// MARK: - Analytics Result Types

public struct BodyweightPoint: Identifiable, Equatable, Sendable {
    public var id: String { date }
    public let date: String
    public let label: String
    public let weightKg: Double
    public let movingAvg7d: Double
}

public struct WeeklyVolumeBucket: Identifiable, Equatable, Sendable {
    public var id: String { weekStart }
    public let weekStart: String
    public let label: String
    public let volumeKg: Double
    public let sessions: Int
    public let distanceKm: Double
}

public struct ExerciseProgressPoint: Identifiable, Equatable, Sendable {
    public var id: String { date }
    public let date: String
    public let label: String
    public let estimated1RM: Double
    public let heaviestWeight: Double
    public let bestSetVolume: Double
    public let distanceKm: Double
    public let maxReps: Int
    public let totalReps: Int
    public let bestSetLabel: String
}

public struct PRMilestone: Identifiable, Equatable, Sendable {
    public enum Metric: String, Sendable {
        case estimated1RM = "Est. 1RM"
        case heaviest = "Heaviest"
        case distance = "Distance"
        case maxReps = "Max Reps"

        public var localizedTitle: String {
            L10n.string(rawValue)
        }
    }

    public enum Unit: String, Sendable {
        case kg
        case km
        case reps
    }

    public let id: String
    public let date: String
    public let label: String
    public let exerciseId: String
    public let exerciseName: String
    public let metric: Metric
    public let value: Double
    public let unit: Unit
    public let previousValue: Double?
    public let delta: Double?
    public let detail: String
}

public struct MuscleSplitItem: Identifiable, Equatable, Sendable {
    public var id: MuscleGroup { muscleGroup }
    public let muscleGroup: MuscleGroup
    public let sets: Int
    public let volumeKg: Double
    public let percentage: Double
}

public struct GoalProgressSummary: Equatable, Sendable {
    public let weekSessionsDone: Int
    public let weekSessionsTarget: Int
    public let weekSessionsPct: Int
    public let weekVolumeKg: Double
    public let weekVolumeTargetKg: Double
    public let weekVolumePct: Int
    public let currentBodyweightKg: Double?
    public let targetBodyweightKg: Double
    public let bodyweightPct: Int
}

public struct DayPRRecord: Identifiable, Equatable, Sendable {
    public let id: String
    public let workoutId: String
    public let exerciseId: String
    public let exerciseName: String
    public let weightKg: Double
    public let reps: Int
    public let estimated1RM: Double
    public let metricLabel: String
}

public struct DayExerciseSummary: Identifiable, Equatable, Sendable {
    public var id: String { exerciseId }
    public let exerciseId: String
    public let exerciseName: String
    public let completedSets: Int
}

public struct DaySummary: Identifiable, Equatable, Sendable {
    public var id: String { date }
    public let date: String
    public var sessionsCount: Int
    public var titles: [String]
    public var totalDurationSec: Int
    public var totalVolumeKg: Double
    public var prs: [DayPRRecord]
    public var exercises: [DayExerciseSummary]
}

public struct CalendarAnalytics: Equatable, Sendable {
    public let dayMap: [String: DaySummary]
    public let currentDailyStreak: Int
    public let bestDailyStreak: Int
    public let activeWeekStreak: Int
    public let bestActiveWeekStreak: Int
    public let goalWeekStreak: Int
    public let bestGoalWeekStreak: Int
    public let maxDailyVolumeKg: Double
}

public struct CelebrationInsights: Equatable, Sendable {
    public struct BrokenPR: Identifiable, Equatable, Sendable {
        public var id: String { exerciseId }
        public let exerciseId: String
        public let exerciseName: String
        public let weightKg: Double
        public let reps: Int
        public let estimated1RM: Double
        public let setVolumeKg: Double
        public let badges: [String]
    }

    public struct MuscleBreakdown: Identifiable, Equatable, Sendable {
        public var id: MuscleGroup { muscleGroup }
        public let muscleGroup: MuscleGroup
        public let workingSets: Int
        public let percentage: Double
    }

    public struct OverloadTip: Identifiable, Equatable, Sendable {
        public var id: String { exerciseId }
        public let exerciseId: String
        public let exerciseName: String
        public let tip: String
    }

    public struct SparklinePoint: Identifiable, Equatable, Sendable {
        public var id: String { "\(date)_\(isToday)" }
        public let date: String
        public let label: String
        public let estimated1RM: Double
        public let isToday: Bool
    }

    public struct VolumeComparison: Equatable, Sendable {
        public let deltaKg: Double
        public let deltaPct: Double
        public let priorTitle: String
        public let priorDate: String
    }

    public struct EffortRating: Equatable, Sendable {
        public enum Tone: Sendable { case rose, emerald, blue }
        public let title: String
        public let subtitle: String
        public let tone: Tone
    }

    public let totalVolumeKg: Double
    public let workingSetsCount: Int
    public let thisWeekSessions: Int
    public let currentStreakDays: Int
    public let brokenPRs: [BrokenPR]
    public let volumeComparison: VolumeComparison?
    public let muscleBreakdown: [MuscleBreakdown]
    public let featuredExerciseName: String?
    public let sparklinePoints: [SparklinePoint]
    public let effortRating: EffortRating
    public let overloadTips: [OverloadTip]
}

// MARK: - Analytics Engine

public enum AnalyticsEngine {
    /// Epley formula for estimated 1-Rep Max. Returns 0 if weight or reps <= 0; returns exact weight for 1 rep.
    public static func estimate1RM(weightKg: Double, reps: Int) -> Double {
        guard weightKg.isFinite, weightKg > 0, reps > 0 else { return 0 }
        if reps == 1 {
            return (weightKg * 10.0).rounded() / 10.0
        }
        return (weightKg * (1.0 + Double(reps) / 30.0) * 10.0).rounded() / 10.0
    }

    public static func computeSetVolume(_ set: WorkoutSet, isUnilateral: Bool = false) -> Double {
        guard set.completed, set.weightKg.isFinite else { return 0 }
        let multiplier = isUnilateral ? 2.0 : 1.0
        return max(0, set.weightKg) * Double(max(0, set.reps)) * multiplier
    }

    public static func computeWorkoutVolume(
        _ workout: WorkoutSession,
        exercises: [ExerciseDefinition]
    ) -> Double {
        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        var total = 0.0
        for log in workout.exercises {
            let isUnilateral = exMap[log.exerciseId]?.isUnilateral ?? false
            for set in log.sets {
                total += computeSetVolume(set, isUnilateral: isUnilateral)
            }
        }
        return total.rounded()
    }

    public static func computeWorkoutCompletedSets(_ workout: WorkoutSession) -> Int {
        workout.exercises.reduce(0) { sum, ex in
            sum + ex.sets.filter(\.completed).count
        }
    }

    public static func getLastExerciseSets(
        workouts: [WorkoutSession],
        exerciseId: String
    ) -> [WorkoutSet] {
        let sorted = workouts.sorted {
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.startedAt > $1.startedAt
        }
        for w in sorted {
            if let match = w.exercises.first(where: { $0.exerciseId == exerciseId }), !match.sets.isEmpty {
                return match.sets
            }
        }
        return []
    }

    public static func computeBodyweightSeries(
        _ entries: [BodyweightEntry],
        window: StatsTimeframe.ResolvedWindow
    ) -> [BodyweightPoint] {
        guard !entries.isEmpty else { return [] }
        let sorted = entries.sorted { $0.date < $1.date }

        var fullSeries: [BodyweightPoint] = []
        fullSeries.reserveCapacity(sorted.count)

        for idx in sorted.indices {
            let current = sorted[idx]
            var sum = 0.0
            var count = 0
            for j in stride(from: idx, through: 0, by: -1) {
                let diffDays = DateKey.daysBetween(sorted[j].date, current.date)
                if diffDays <= 6 {
                    sum += sorted[j].weightKg
                    count += 1
                } else {
                    break
                }
            }
            let avg = ((sum / Double(max(1, count))) * 100.0).rounded() / 100.0
            fullSeries.append(
                BodyweightPoint(
                    date: current.date,
                    label: DateKey.formatShort(current.date),
                    weightKg: current.weightKg,
                    movingAvg7d: avg
                )
            )
        }

        guard let startISO = window.startISO, let endISO = window.endISO else {
            return fullSeries
        }
        return fullSeries.filter { $0.date >= startISO && $0.date <= endISO }
    }

    public static func computeWeeklyVolume(
        _ workouts: [WorkoutSession],
        exercises: [ExerciseDefinition],
        window: StatsTimeframe.ResolvedWindow
    ) -> [WeeklyVolumeBucket] {
        let filtered: [WorkoutSession]
        if let startISO = window.startISO, let endISO = window.endISO {
            filtered = workouts.filter { $0.date >= startISO && $0.date <= endISO }
        } else {
            filtered = workouts
        }
        guard !filtered.isEmpty else { return [] }

        var buckets: [String: (volumeKg: Double, sessions: Int, distanceKm: Double)] = [:]
        for w in filtered {
            let weekStart = DateKey.mondayStartKey(for: w.date)
            var current = buckets[weekStart] ?? (0, 0, 0)
            current.volumeKg += computeWorkoutVolume(w, exercises: exercises)
            current.sessions += 1
            for ex in w.exercises {
                for s in ex.sets where s.completed {
                    if let dist = s.distanceKm, dist > 0 {
                        current.distanceKm = ((current.distanceKm + dist) * 10.0).rounded() / 10.0
                    }
                }
            }
            buckets[weekStart] = current
        }

        let sortedKeys = buckets.keys.sorted()
        guard let firstWeek = sortedKeys.first, let lastWeek = sortedKeys.last else {
            return []
        }

        var result: [WeeklyVolumeBucket] = []
        var cursor = firstWeek
        var safety = 0
        while cursor <= lastWeek && safety < 520 {
            let info = buckets[cursor]
            result.append(
                WeeklyVolumeBucket(
                    weekStart: cursor,
                    label: DateKey.formatShort(cursor),
                    volumeKg: info?.volumeKg ?? 0,
                    sessions: info?.sessions ?? 0,
                    distanceKm: info?.distanceKm ?? 0
                )
            )
            cursor = DateKey.addDays(7, to: cursor)
            safety += 1
        }
        return result
    }

    public static func computeExerciseProgressSeries(
        _ workouts: [WorkoutSession],
        exerciseId: String,
        exercises: [ExerciseDefinition],
        window: StatsTimeframe.ResolvedWindow
    ) -> [ExerciseProgressPoint] {
        let exDef = exercises.first(where: { $0.id == exerciseId })
        let isUnilateral = exDef?.isUnilateral ?? false
        let volumeMultiplier = isUnilateral ? 2.0 : 1.0

        let filtered: [WorkoutSession]
        if let startISO = window.startISO, let endISO = window.endISO {
            filtered = workouts.filter { $0.date >= startISO && $0.date <= endISO }
        } else {
            filtered = workouts
        }

        let sorted = filtered.sorted { $0.date < $1.date }
        var points: [ExerciseProgressPoint] = []

        for w in sorted {
            let matchLogs = w.exercises.filter { $0.exerciseId == exerciseId }
            guard !matchLogs.isEmpty else { continue }

            var best1RM = 0.0
            var heaviest = 0.0
            var bestSetVol = 0.0
            var totalDist = 0.0
            var bestReps = 0
            var sumReps = 0
            var bestSetLabel = ""

            for log in matchLogs {
                for s in log.sets where s.completed {
                    if let dist = s.distanceKm, dist > 0 {
                        totalDist = ((totalDist + dist) * 10.0).rounded() / 10.0
                        if bestSetLabel.isEmpty {
                            let dur = s.durationSec.map { " · \(DateKey.formatDurationMMSS($0))" } ?? ""
                            bestSetLabel = "\(UnitConverter.formatNumber(dist)) km\(dur)"
                        }
                    }

                    // Exclude warm-up sets from strength PRs/1RM progression
                    if s.setType != .warmup {
                        let e1rm = estimate1RM(weightKg: s.weightKg, reps: s.reps)
                        let setVol = (s.weightKg * Double(s.reps) * volumeMultiplier).rounded()
                        if e1rm > best1RM {
                            best1RM = e1rm
                            bestSetLabel = "\(UnitConverter.formatNumber(s.weightKg)) kg × \(s.reps)"
                        }
                        if s.weightKg > heaviest {
                            heaviest = s.weightKg
                        }
                        if setVol > bestSetVol {
                            bestSetVol = setVol
                        }
                        if s.reps > 0 {
                            sumReps += s.reps
                            if s.reps > bestReps {
                                bestReps = s.reps
                                if best1RM == 0 && totalDist == 0 {
                                    bestSetLabel = L10n.format("%lld reps", s.reps)
                                }
                            }
                        }
                    }
                }
            }

            if best1RM > 0 || heaviest > 0 || totalDist > 0 || bestReps > 0 {
                points.append(
                    ExerciseProgressPoint(
                        date: w.date,
                        label: DateKey.formatShort(w.date),
                        estimated1RM: best1RM,
                        heaviestWeight: heaviest,
                        bestSetVolume: bestSetVol,
                        distanceKm: totalDist,
                        maxReps: bestReps,
                        totalReps: sumReps,
                        bestSetLabel: bestSetLabel
                    )
                )
            }
        }
        return points
    }

    public static func computePRTimeline(
        _ workouts: [WorkoutSession],
        exercises: [ExerciseDefinition],
        window: StatsTimeframe.ResolvedWindow
    ) -> [PRMilestone] {
        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        let chronological = workouts.sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            return $0.startedAt < $1.startedAt
        }

        var best1RMByEx: [String: Double] = [:]
        var bestDistByEx: [String: Double] = [:]
        var bestRepsByEx: [String: Int] = [:]
        var milestones: [PRMilestone] = []

        for w in chronological {
            for log in w.exercises {
                let def = exMap[log.exerciseId]
                let exName = def.map { ExerciseLocalization.localizedName(for: $0) } ?? log.exerciseId
                let kind = def?.kind ?? .strength

                if kind == .cardio {
                    var sessionBestDist = 0.0
                    var sessionDur = 0
                    for s in log.sets where s.completed {
                        if let d = s.distanceKm, d > sessionBestDist {
                            sessionBestDist = d
                            sessionDur = s.durationSec ?? 0
                        }
                    }
                    if sessionBestDist > 0 {
                        let prev = bestDistByEx[log.exerciseId]
                        if let prev, sessionBestDist > prev {
                            let detail = sessionDur > 0
                                ? "\(UnitConverter.formatNumber(sessionBestDist)) km · \(DateKey.formatDurationMMSS(sessionDur))"
                                : "\(UnitConverter.formatNumber(sessionBestDist)) km"
                            milestones.append(
                                PRMilestone(
                                    id: "pr_\(w.id)_\(log.exerciseId)",
                                    date: w.date,
                                    label: DateKey.formatShort(w.date),
                                    exerciseId: log.exerciseId,
                                    exerciseName: exName,
                                    metric: .distance,
                                    value: sessionBestDist,
                                    unit: .km,
                                    previousValue: prev,
                                    delta: ((sessionBestDist - prev) * 10.0).rounded() / 10.0,
                                    detail: detail
                                )
                            )
                        }
                        if prev == nil || sessionBestDist > (prev ?? 0) {
                            bestDistByEx[log.exerciseId] = sessionBestDist
                        }
                    }
                    continue
                }

                if kind == .reps {
                    var sessionBestReps = 0
                    for s in log.sets where s.completed && s.setType != .warmup {
                        if s.reps > sessionBestReps {
                            sessionBestReps = s.reps
                        }
                    }
                    if sessionBestReps > 0 {
                        let prev = bestRepsByEx[log.exerciseId]
                        if let prev, sessionBestReps > prev {
                            milestones.append(
                                PRMilestone(
                                    id: "pr_\(w.id)_\(log.exerciseId)",
                                    date: w.date,
                                    label: DateKey.formatShort(w.date),
                                    exerciseId: log.exerciseId,
                                    exerciseName: exName,
                                    metric: .maxReps,
                                    value: Double(sessionBestReps),
                                    unit: .reps,
                                    previousValue: Double(prev),
                                    delta: Double(sessionBestReps - prev),
                                    detail: L10n.format("%lld reps", sessionBestReps)
                                )
                            )
                        }
                        if prev == nil || sessionBestReps > (prev ?? 0) {
                            bestRepsByEx[log.exerciseId] = sessionBestReps
                        }
                    }
                    continue
                }

                // Strength: strictly skip warm-up sets
                var sessionBest1RM = 0.0
                var sessionBestDetail = ""
                for s in log.sets where s.completed && s.setType != .warmup {
                    let e1rm = estimate1RM(weightKg: s.weightKg, reps: s.reps)
                    if e1rm > sessionBest1RM {
                        sessionBest1RM = e1rm
                        sessionBestDetail = "\(UnitConverter.formatNumber(s.weightKg)) kg × \(s.reps)"
                    }
                }

                if sessionBest1RM > 0 {
                    let prev = best1RMByEx[log.exerciseId]
                    if let prev, sessionBest1RM > prev + 0.4 {
                        milestones.append(
                            PRMilestone(
                                id: "pr_\(w.id)_\(log.exerciseId)",
                                date: w.date,
                                label: DateKey.formatShort(w.date),
                                exerciseId: log.exerciseId,
                                exerciseName: exName,
                                metric: .estimated1RM,
                                value: sessionBest1RM,
                                unit: .kg,
                                previousValue: prev,
                                delta: ((sessionBest1RM - prev) * 10.0).rounded() / 10.0,
                                detail: sessionBestDetail
                            )
                        )
                    }
                    if prev == nil || sessionBest1RM > (prev ?? 0) {
                        best1RMByEx[log.exerciseId] = sessionBest1RM
                    }
                }
            }
        }

        let filtered: [PRMilestone]
        if let startISO = window.startISO, let endISO = window.endISO {
            filtered = milestones.filter { $0.date >= startISO && $0.date <= endISO }
        } else {
            filtered = milestones
        }
        return filtered.sorted { $0.date > $1.date }
    }

    public static func computeMuscleGroupSplit(
        _ workouts: [WorkoutSession],
        exercises: [ExerciseDefinition],
        window: StatsTimeframe.ResolvedWindow
    ) -> [MuscleSplitItem] {
        let filtered: [WorkoutSession]
        if let startISO = window.startISO, let endISO = window.endISO {
            filtered = workouts.filter { $0.date >= startISO && $0.date <= endISO }
        } else {
            filtered = workouts
        }
        guard !filtered.isEmpty else { return [] }

        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        var counts: [MuscleGroup: (sets: Int, volumeKg: Double)] = [:]
        var totalSets = 0

        for w in filtered {
            for log in w.exercises {
                let def = exMap[log.exerciseId]
                let group = def?.muscleGroup ?? .chest
                let isUnilateral = def?.isUnilateral ?? false
                var entry = counts[group] ?? (0, 0)
                for s in log.sets where s.completed {
                    entry.sets += 1
                    entry.volumeKg += computeSetVolume(s, isUnilateral: isUnilateral)
                    totalSets += 1
                }
                counts[group] = entry
            }
        }

        guard totalSets > 0 else { return [] }
        return counts.map { group, stats in
            MuscleSplitItem(
                muscleGroup: group,
                sets: stats.sets,
                volumeKg: stats.volumeKg.rounded(),
                percentage: ((Double(stats.sets) / Double(totalSets)) * 1000.0).rounded() / 10.0
            )
        }
        .sorted { $0.sets > $1.sets }
    }

    public static func computeGoalProgress(
        workouts: [WorkoutSession],
        bodyweight: [BodyweightEntry],
        goals: UserGoals,
        exercises: [ExerciseDefinition],
        now: Date = Date()
    ) -> GoalProgressSummary {
        let currentWeekStart = DateKey.mondayStartKey(for: DateKey.format(now))
        var weekSessionsDone = 0
        var weekVolumeKg = 0.0

        for w in workouts where w.date >= currentWeekStart {
            weekSessionsDone += 1
            weekVolumeKg += computeWorkoutVolume(w, exercises: exercises)
        }

        let sortedBw = bodyweight.sorted { $0.date > $1.date }
        let currentBw = sortedBw.first?.weightKg

        var bodyweightPct = 0
        if let currentBw {
            let start = goals.startBodyweightKg
            let target = goals.targetBodyweightKg
            let totalDelta = abs(target - start)
            if totalDelta < 0.05 {
                bodyweightPct = abs(currentBw - target) <= 0.3 ? 100 : 50
            } else {
                let achieved = target < start ? (start - currentBw) : (currentBw - start)
                bodyweightPct = max(0, min(100, Int(((achieved / totalDelta) * 100.0).rounded())))
            }
        }

        let sessionsTarget = max(1, goals.weeklyWorkouts)
        let volumeTarget = max(1000.0, goals.weeklyVolumeKg)
        return GoalProgressSummary(
            weekSessionsDone: weekSessionsDone,
            weekSessionsTarget: sessionsTarget,
            weekSessionsPct: min(100, Int(((Double(weekSessionsDone) / Double(sessionsTarget)) * 100.0).rounded())),
            weekVolumeKg: weekVolumeKg.rounded(),
            weekVolumeTargetKg: volumeTarget,
            weekVolumePct: min(100, Int(((weekVolumeKg / volumeTarget) * 100.0).rounded())),
            currentBodyweightKg: currentBw,
            targetBodyweightKg: goals.targetBodyweightKg,
            bodyweightPct: bodyweightPct
        )
    }

    public static func computeCalendarAnalytics(
        workouts: [WorkoutSession],
        exercises: [ExerciseDefinition],
        weeklyWorkoutGoal: Int,
        todayKey: String = DateKey.format(Date())
    ) -> CalendarAnalytics {
        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        let chronological = workouts.sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            return $0.startedAt < $1.startedAt
        }

        var dayMap: [String: DaySummary] = [:]
        var weekCounts: [String: Int] = [:]
        var bestWeightByEx: [String: Double] = [:]
        var best1RMByEx: [String: Double] = [:]

        for w in chronological {
            let weekKey = DateKey.mondayStartKey(for: w.date)
            weekCounts[weekKey, default: 0] += 1

            var summary = dayMap[w.date] ?? DaySummary(
                date: w.date,
                sessionsCount: 0,
                titles: [],
                totalDurationSec: 0,
                totalVolumeKg: 0,
                prs: [],
                exercises: []
            )
            summary.sessionsCount += 1
            summary.titles.append(w.title.isEmpty ? L10n.string("Workout Session") : w.title)
            summary.totalDurationSec += max(0, w.durationSec)

            for log in w.exercises {
                let def = exMap[log.exerciseId]
                let exName = def.map { ExerciseLocalization.localizedName(for: $0) } ?? log.exerciseId
                let volMult = (def?.isUnilateral ?? false) ? 2.0 : 1.0

                var completedSetsForLog = 0
                var sessionBestWeight = 0.0
                var sessionBestWeightReps = 0
                var sessionBest1RM = 0.0
                var sessionBest1RMWeight = 0.0
                var sessionBest1RMReps = 0

                for s in log.sets where s.completed {
                    completedSetsForLog += 1
                    let weight = s.weightKg.isFinite ? max(0, s.weightKg) : 0
                    let reps = max(0, s.reps)
                    summary.totalVolumeKg += (weight * Double(reps) * volMult).rounded()

                    if s.setType == .warmup { continue }
                    if weight > 0 && reps > 0 {
                        if weight > sessionBestWeight || (weight == sessionBestWeight && reps > sessionBestWeightReps) {
                            sessionBestWeight = weight
                            sessionBestWeightReps = reps
                        }
                        let e1rm = estimate1RM(weightKg: weight, reps: reps)
                        if e1rm > sessionBest1RM {
                            sessionBest1RM = e1rm
                            sessionBest1RMWeight = weight
                            sessionBest1RMReps = reps
                        }
                    }
                }

                if completedSetsForLog > 0 {
                    if let idx = summary.exercises.firstIndex(where: { $0.exerciseId == log.exerciseId }) {
                        let existing = summary.exercises[idx]
                        summary.exercises[idx] = DayExerciseSummary(
                            exerciseId: existing.exerciseId,
                            exerciseName: existing.exerciseName,
                            completedSets: existing.completedSets + completedSetsForLog
                        )
                    } else {
                        summary.exercises.append(
                            DayExerciseSummary(
                                exerciseId: log.exerciseId,
                                exerciseName: exName,
                                completedSets: completedSetsForLog
                            )
                        )
                    }
                }

                let prevMaxWeight = bestWeightByEx[log.exerciseId]
                let prevMax1RM = best1RMByEx[log.exerciseId]
                let beatWeight = sessionBestWeight > 0 && prevMaxWeight != nil && sessionBestWeight > (prevMaxWeight ?? 0)
                let beat1RM = sessionBest1RM > 0 && prevMax1RM != nil && sessionBest1RM > (prevMax1RM ?? 0) + 0.4

                if beatWeight || beat1RM {
                    let prWeight = beatWeight ? sessionBestWeight : sessionBest1RMWeight
                    let prReps = beatWeight ? sessionBestWeightReps : sessionBest1RMReps
                    let metricLabel = (beatWeight && beat1RM) ? L10n.string("Heaviest & 1RM") : (beatWeight ? L10n.string("Heaviest") : L10n.string("Est. 1RM"))
                    summary.prs.append(
                        DayPRRecord(
                            id: "pr_\(w.id)_\(log.exerciseId)",
                            workoutId: w.id,
                            exerciseId: log.exerciseId,
                            exerciseName: exName,
                            weightKg: prWeight,
                            reps: prReps,
                            estimated1RM: estimate1RM(weightKg: prWeight, reps: prReps),
                            metricLabel: metricLabel
                        )
                    )
                }

                if sessionBestWeight > 0 && (prevMaxWeight == nil || sessionBestWeight > (prevMaxWeight ?? 0)) {
                    bestWeightByEx[log.exerciseId] = sessionBestWeight
                }
                if sessionBest1RM > 0 && (prevMax1RM == nil || sessionBest1RM > (prevMax1RM ?? 0)) {
                    best1RMByEx[log.exerciseId] = sessionBest1RM
                }
            }

            dayMap[w.date] = summary
        }

        // Daily streak
        let sortedDays = dayMap.keys.sorted()
        var bestDaily = 0
        var runningDaily = 0
        var prevDay: String?
        for d in sortedDays {
            if let prev = prevDay, DateKey.daysBetween(prev, d) == 1 {
                runningDaily += 1
            } else {
                runningDaily = 1
            }
            bestDaily = max(bestDaily, runningDaily)
            prevDay = d
        }

        var currentDaily = 0
        let yesterdayKey = DateKey.addDays(-1, to: todayKey)
        var dayCursor: String? = dayMap[todayKey] != nil ? todayKey : (dayMap[yesterdayKey] != nil ? yesterdayKey : nil)
        while let c = dayCursor, dayMap[c] != nil {
            currentDaily += 1
            dayCursor = DateKey.addDays(-1, to: c)
        }

        // Weekly streaks (active >=1 session/wk; goal >= weeklyWorkoutGoal/wk)
        func computeWeekStreak(minSessions: Int) -> (current: Int, best: Int) {
            let qualifying = weekCounts.filter { $0.value >= minSessions }.map(\.key).sorted()
            let set = Set(qualifying)
            var best = 0
            var running = 0
            var prev: String?
            for w in qualifying {
                if let prev, DateKey.daysBetween(prev, w) == 7 {
                    running += 1
                } else {
                    running = 1
                }
                best = max(best, running)
                prev = w
            }

            let curMonday = DateKey.mondayStartKey(for: todayKey)
            let prevMonday = DateKey.addDays(-7, to: curMonday)
            var cursor: String? = set.contains(curMonday) ? curMonday : (set.contains(prevMonday) ? prevMonday : nil)
            var current = 0
            while let c = cursor, set.contains(c) {
                current += 1
                cursor = DateKey.addDays(-7, to: c)
            }
            return (current, best)
        }

        let activeWeek = computeWeekStreak(minSessions: 1)
        let goalWeek = computeWeekStreak(minSessions: max(1, weeklyWorkoutGoal))
        let maxVol = dayMap.values.map(\.totalVolumeKg).filter { $0 > 0 }.max() ?? 10000

        return CalendarAnalytics(
            dayMap: dayMap,
            currentDailyStreak: currentDaily,
            bestDailyStreak: bestDaily,
            activeWeekStreak: activeWeek.current,
            bestActiveWeekStreak: activeWeek.best,
            goalWeekStreak: goalWeek.current,
            bestGoalWeekStreak: goalWeek.best,
            maxDailyVolumeKg: maxVol
        )
    }

    public static func computeCelebrationInsights(
        session: WorkoutSession,
        previousWorkouts: [WorkoutSession],
        exercises: [ExerciseDefinition],
        goals: UserGoals
    ) -> CelebrationInsights {
        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        let priorHistory = previousWorkouts.filter { $0.id != session.id }
        let allWithCurrent = [session] + priorHistory
        let totalVolumeKg = computeWorkoutVolume(session, exercises: exercises)

        var workingSetsCount = 0
        var totalCompletedSets = 0
        var failureSetsCount = 0
        var rpeSum = 0.0
        var rpeCount = 0

        for log in session.exercises {
            for s in log.sets where s.completed {
                totalCompletedSets += 1
                if s.setType == .warmup { continue }
                workingSetsCount += 1
                if s.setType == .failure { failureSetsCount += 1 }
                if let rpe = s.rpe, rpe > 0 {
                    rpeSum += rpe
                    rpeCount += 1
                }
            }
        }

        let sessionWeekMonday = DateKey.mondayStartKey(for: session.date)
        let thisWeekSessions = allWithCurrent.filter {
            DateKey.mondayStartKey(for: $0.date) == sessionWeekMonday
        }.count

        let activeDateSet = Set(allWithCurrent.map(\.date))
        var currentStreakDays = 0
        var cursor = session.date
        while activeDateSet.contains(cursor) {
            currentStreakDays += 1
            cursor = DateKey.addDays(-1, to: cursor)
        }

        var histMaxWeight: [String: Double] = [:]
        var histMax1RM: [String: Double] = [:]
        var histMaxVol: [String: Double] = [:]

        for w in priorHistory {
            for log in w.exercises {
                let mult = (exMap[log.exerciseId]?.isUnilateral ?? false) ? 2.0 : 1.0
                for s in log.sets where s.completed && s.setType != .warmup {
                    guard s.weightKg > 0, s.reps > 0 else { continue }
                    let e1rm = estimate1RM(weightKg: s.weightKg, reps: s.reps)
                    let vol = (s.weightKg * Double(s.reps) * mult).rounded()
                    histMaxWeight[log.exerciseId] = max(histMaxWeight[log.exerciseId] ?? 0, s.weightKg)
                    histMax1RM[log.exerciseId] = max(histMax1RM[log.exerciseId] ?? 0, e1rm)
                    histMaxVol[log.exerciseId] = max(histMaxVol[log.exerciseId] ?? 0, vol)
                }
            }
        }

        var brokenPRs: [CelebrationInsights.BrokenPR] = []
        var topLift: (exerciseId: String, estimated1RM: Double)?
        var muscleCounts: [MuscleGroup: Int] = [:]
        var overloadTips: [CelebrationInsights.OverloadTip] = []

        for log in session.exercises {
            let def = exMap[log.exerciseId]
            let exName = def.map { ExerciseLocalization.localizedName(for: $0) } ?? log.exerciseId
            let kind = def?.kind ?? .strength
            let mult = (def?.isUnilateral ?? false) ? 2.0 : 1.0
            let muscleGroup = def?.muscleGroup ?? .other

            let workingSets = log.sets.filter { $0.completed && $0.setType != .warmup }
            if !workingSets.isEmpty {
                muscleCounts[muscleGroup, default: 0] += workingSets.count
            }

            var bestW = 0.0, bestWR = 0
            var best1RM = 0.0, best1RMW = 0.0, best1RMR = 0
            var bestVol = 0.0, bestVolW = 0.0, bestVolR = 0

            for s in workingSets where s.weightKg > 0 && s.reps > 0 {
                let e1rm = estimate1RM(weightKg: s.weightKg, reps: s.reps)
                let vol = (s.weightKg * Double(s.reps) * mult).rounded()
                if s.weightKg > bestW || (s.weightKg == bestW && s.reps > bestWR) {
                    bestW = s.weightKg
                    bestWR = s.reps
                }
                if e1rm > best1RM {
                    best1RM = e1rm
                    best1RMW = s.weightKg
                    best1RMR = s.reps
                }
                if vol > bestVol {
                    bestVol = vol
                    bestVolW = s.weightKg
                    bestVolR = s.reps
                }
                if topLift == nil || e1rm > (topLift?.estimated1RM ?? 0) {
                    topLift = (log.exerciseId, e1rm)
                }
            }

            if histMaxWeight[log.exerciseId] != nil || histMax1RM[log.exerciseId] != nil || histMaxVol[log.exerciseId] != nil {
                let beatW = histMaxWeight[log.exerciseId].map { bestW > $0 } ?? false
                let beat1 = histMax1RM[log.exerciseId].map { best1RM > $0 + 0.3 } ?? false
                let beatV = histMaxVol[log.exerciseId].map { bestVol > $0 } ?? false

                var badges: [String] = []
                if beatW { badges.append(L10n.string("Heaviest Weight")) }
                if beat1 { badges.append(L10n.string("Est. 1RM")) }
                if beatV { badges.append(L10n.string("Set Volume")) }

                if !badges.isEmpty {
                    let repW = beatW ? bestW : (beat1 ? best1RMW : bestVolW)
                    let repR = beatW ? bestWR : (beat1 ? best1RMR : bestVolR)
                    brokenPRs.append(
                        CelebrationInsights.BrokenPR(
                            exerciseId: log.exerciseId,
                            exerciseName: exName,
                            weightKg: repW,
                            reps: repR,
                            estimated1RM: estimate1RM(weightKg: repW, reps: repR),
                            setVolumeKg: (repW * Double(repR) * mult).rounded(),
                            badges: badges
                        )
                    )
                }
            }

            if overloadTips.count < 3 && !workingSets.isEmpty && kind != .cardio {
                let rpes = workingSets.compactMap(\.rpe)
                let avgRpe = rpes.isEmpty ? nil : rpes.reduce(0, +) / Double(rpes.count)
                let minReps = workingSets.map(\.reps).min() ?? 0
                let maxWeight = workingSets.map(\.weightKg).max() ?? 0
                let hasFailure = workingSets.contains { $0.setType == .failure }

                let cleanRpe = avgRpe.map { $0 <= 8.5 } ?? false
                let cleanUnrated = avgRpe == nil && minReps >= 8 && !hasFailure
                if cleanRpe || cleanUnrated {
                    if kind == .reps || maxWeight == 0 {
                        overloadTips.append(
                            CelebrationInsights.OverloadTip(
                                exerciseId: log.exerciseId,
                                exerciseName: exName,
                                tip: L10n.string("Aim for +1 rep per set next session")
                            )
                        )
                    } else {
                        let equipLower = (def?.equipment ?? "").lowercased()
                        let inc = (equipLower == "dumbbell" || equipLower == "cable") ? 2.0 : 2.5
                        overloadTips.append(
                            CelebrationInsights.OverloadTip(
                                exerciseId: log.exerciseId,
                                exerciseName: exName,
                                tip: L10n.format(
                                    "Ready for +%@ kg next session (%@ kg)",
                                    UnitConverter.formatNumber(inc),
                                    UnitConverter.formatNumber(maxWeight + inc)
                                )
                            )
                        )
                    }
                }
            }
        }

        // Volume comparison
        let sortedPrior = priorHistory.sorted {
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.startedAt > $1.startedAt
        }
        let currentExIDs = Set(session.exercises.map(\.exerciseId))
        let matchedPrior = sortedPrior.first {
            $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ==
                session.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        } ?? sortedPrior.first { w in
            w.exercises.contains { currentExIDs.contains($0.exerciseId) }
        }

        var volumeComparison: CelebrationInsights.VolumeComparison?
        if let matchedPrior, totalVolumeKg > 0 {
            let priorVol = computeWorkoutVolume(matchedPrior, exercises: exercises)
            if priorVol > 0 {
                let deltaKg = totalVolumeKg - priorVol
                let deltaPct = ((deltaKg / priorVol) * 1000.0).rounded() / 10.0
                volumeComparison = CelebrationInsights.VolumeComparison(
                    deltaKg: deltaKg,
                    deltaPct: deltaPct,
                    priorTitle: matchedPrior.title,
                    priorDate: matchedPrior.date
                )
            }
        }

        // Muscle breakdown
        let totalWorkingForMuscle = max(1, muscleCounts.values.reduce(0, +))
        let muscleBreakdown = muscleCounts.map { group, count in
            CelebrationInsights.MuscleBreakdown(
                muscleGroup: group,
                workingSets: count,
                percentage: ((Double(count) / Double(totalWorkingForMuscle)) * 1000.0).rounded() / 10.0
            )
        }.sorted { $0.workingSets > $1.workingSets }

        // Featured exercise sparkline
        let featuredExId = brokenPRs.first?.exerciseId
            ?? topLift?.exerciseId
            ?? session.exercises.first(where: { (exMap[$0.exerciseId]?.kind ?? .strength) == .strength })?.exerciseId
            ?? session.exercises.first?.exerciseId
        let featuredExName = featuredExId.map { id in
            exMap[id].map { ExerciseLocalization.localizedName(for: $0) } ?? id
        }

        var sparklinePoints: [CelebrationInsights.SparklinePoint] = []
        if let featuredExId {
            let chronologicalAll = priorHistory.sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                return $0.startedAt < $1.startedAt
            } + [session]

            for w in chronologicalAll {
                let logs = w.exercises.filter { $0.exerciseId == featuredExId }
                guard !logs.isEmpty else { continue }
                var max1rm = 0.0
                for l in logs {
                    for s in l.sets where s.completed && s.setType != .warmup {
                        max1rm = max(max1rm, estimate1RM(weightKg: s.weightKg, reps: s.reps))
                    }
                }
                if max1rm > 0 {
                    let isToday = w.id == session.id
                    sparklinePoints.append(
                        CelebrationInsights.SparklinePoint(
                            date: w.date,
                            label: isToday ? L10n.string("Today") : DateKey.formatShort(w.date),
                            estimated1RM: max1rm,
                            isToday: isToday
                        )
                    )
                }
            }
        }

        let avgRpe = rpeCount > 0 ? ((rpeSum / Double(rpeCount)) * 10.0).rounded() / 10.0 : nil
        let effortRating: CelebrationInsights.EffortRating
        if (avgRpe ?? 0) >= 8.8 || failureSetsCount >= 2 {
            let sub = avgRpe.map { r in
                if failureSetsCount > 0 {
                    return L10n.format("Avg RPE %@ across working sets · %lld failure sets", UnitConverter.formatNumber(r), failureSetsCount)
                }
                return L10n.format("Avg RPE %@ across working sets", UnitConverter.formatNumber(r))
            } ?? L10n.format("%lld sets pushed to complete muscular failure", failureSetsCount)
            effortRating = .init(title: L10n.string("Peak Intensity · Allow 48–72h recovery"), subtitle: sub, tone: .rose)
        } else if (avgRpe ?? 0) >= 7.5 || failureSetsCount == 1 || workingSetsCount >= 12 {
            let sub = avgRpe.map { L10n.format("Avg RPE %@ · Productive mechanical tension with manageable fatigue", UnitConverter.formatNumber($0)) }
                ?? L10n.format("%lld quality working sets completed", workingSetsCount)
            effortRating = .init(title: L10n.string("Optimal Hypertrophy Stimulus"), subtitle: sub, tone: .emerald)
        } else {
            let sub = avgRpe.map { L10n.format("Avg RPE %@ · High recovery readiness for your next session", UnitConverter.formatNumber($0)) }
                ?? L10n.string("Clean execution with low systemic fatigue")
            effortRating = .init(title: L10n.string("Controlled / Technique Session"), subtitle: sub, tone: .blue)
        }

        return CelebrationInsights(
            totalVolumeKg: totalVolumeKg,
            workingSetsCount: workingSetsCount > 0 ? workingSetsCount : totalCompletedSets,
            thisWeekSessions: thisWeekSessions,
            currentStreakDays: currentStreakDays,
            brokenPRs: brokenPRs,
            volumeComparison: volumeComparison,
            muscleBreakdown: muscleBreakdown,
            featuredExerciseName: featuredExName,
            sparklinePoints: Array(sparklinePoints.suffix(6)),
            effortRating: effortRating,
            overloadTips: overloadTips
        )
    }
}
