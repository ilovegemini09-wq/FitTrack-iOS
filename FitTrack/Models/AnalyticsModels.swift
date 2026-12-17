import Foundation

// MARK: - Local Calendar Date Key Helpers

public enum DateKey {
    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "en_US_POSIX")
        cal.timeZone = .autoupdatingCurrent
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
            let (minSec, mulOverflow) = mins.multipliedReportingOverflow(by: 60)
            if mulOverflow { return DomainBounds.maxDurationSec }
            let (total, addOverflow) = minSec.addingReportingOverflow(secs)
            if addOverflow { return DomainBounds.maxDurationSec }
            return min(DomainBounds.maxDurationSec, total)
        }
        if let minsDouble = Double(trimmed), minsDouble.isFinite, minsDouble >= 0 {
            return (minsDouble * 60.0).clampedInt(min: 0, max: DomainBounds.maxDurationSec)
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
