import Foundation

// MARK: - Detail Chart Timeframes & Models

public enum DetailChartTimeframe: String, CaseIterable, Identifiable, Sendable {
    case sevenDays = "7D"
    case oneMonth = "1M"
    case threeMonths = "3M"
    case oneYear = "1Y"
    case all = "All"

    public var id: String { rawValue }

    public var daysBack: Int {
        switch self {
        case .sevenDays: return 7
        case .oneMonth: return 30
        case .threeMonths: return 90
        case .oneYear: return 365
        case .all: return 730
        }
    }

    public func resolvedWindow(now: Date = Date()) -> StatsTimeframe.ResolvedWindow {
        switch self {
        case .sevenDays:
            return StatsTimeframe.quick(.oneWeek).resolve(now: now)
        case .oneMonth:
            return StatsTimeframe.standard(.oneMonth).resolve(now: now)
        case .threeMonths:
            return StatsTimeframe.standard(.threeMonths).resolve(now: now)
        case .oneYear:
            return StatsTimeframe.quick(.oneYear).resolve(now: now)
        case .all:
            return StatsTimeframe.standard(.all).resolve(now: now)
        }
    }
}

public enum DetailChartStyle: Equatable, Sendable {
    case bar
    case lineArea
}

public struct MetricChartPoint: Identifiable, Equatable, Sendable {
    public let id: String
    public let dateKey: String
    public let label: String
    public let value: Double
    public let secondaryValue: Double?
    public let detail: String

    public init(
        id: String,
        dateKey: String,
        label: String,
        value: Double,
        secondaryValue: Double? = nil,
        detail: String = ""
    ) {
        self.id = id
        self.dateKey = dateKey
        self.label = label
        self.value = value
        self.secondaryValue = secondaryValue
        self.detail = detail
    }
}

public struct MetricSummaryStats: Equatable, Sendable {
    public let averageLabel: String
    public let peakLabel: String
    public let changePercentText: String
    public let changeIsPositive: Bool?

    public init(
        averageLabel: String,
        peakLabel: String,
        changePercentText: String,
        changeIsPositive: Bool?
    ) {
        self.averageLabel = averageLabel
        self.peakLabel = peakLabel
        self.changePercentText = changePercentText
        self.changeIsPositive = changeIsPositive
    }
}

public struct MetricContributingLog: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let valueLabel: String

    public init(id: String, title: String, subtitle: String, valueLabel: String) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.valueLabel = valueLabel
    }
}

public struct HomeBlockDetailPayload: Equatable, Sendable {
    public let kind: HomeBlockKind
    public let title: String
    public let subtitle: String
    public let heroValue: String
    public let heroUnit: String
    public let chartStyle: DetailChartStyle
    public let referenceValue: Double?
    public let referenceLabel: String?
    public let points: [MetricChartPoint]
    public let summary: MetricSummaryStats
    public let logs: [MetricContributingLog]
}

// MARK: - Detail Analytics Engine

public enum HomeDetailAnalytics: Sendable {
    public static func buildPayload(
        for kind: HomeBlockKind,
        timeframe: DetailChartTimeframe,
        appData: AppData,
        userProfile: UserProfile,
        healthKitDaily: [String: HealthKitDailySnapshot],
        healthKitWorkouts: [String: WorkoutHealthMetrics],
        bodyMeasurements: HealthKitBodyMeasurements,
        units: UnitPreferences,
        exerciseId: String? = nil,
        now: Date = Date()
    ) -> HomeBlockDetailPayload {
        switch kind {
        case .activityRing:
            return buildActivityRingPayload(timeframe: timeframe, appData: appData, now: now)
        case .volume:
            return buildVolumePayload(timeframe: timeframe, appData: appData, units: units, now: now)
        case .targetWeight:
            return buildTargetWeightPayload(timeframe: timeframe, appData: appData, units: units, now: now)
        case .steps:
            return buildStepsPayload(timeframe: timeframe, healthKitDaily: healthKitDaily, now: now)
        case .distance:
            return buildDistancePayload(timeframe: timeframe, appData: appData, healthKitDaily: healthKitDaily, units: units, now: now)
        case .caloriesBurned:
            return buildCaloriesPayload(
                timeframe: timeframe,
                appData: appData,
                userProfile: userProfile,
                healthKitDaily: healthKitDaily,
                healthKitWorkouts: healthKitWorkouts,
                bodyMeasurements: bodyMeasurements,
                now: now
            )
        case .workoutStreak:
            return buildStreakPayload(timeframe: timeframe, appData: appData, now: now)
        case .exercise1RM:
            return buildExercise1RMPayload(timeframe: timeframe, appData: appData, units: units, exerciseId: exerciseId, now: now)
        case .muscleGroupSplit:
            return buildMuscleSplitPayload(timeframe: timeframe, appData: appData, units: units, now: now)
        case .sessionDuration:
            return buildSessionDurationPayload(timeframe: timeframe, appData: appData, now: now)
        }
    }

    // MARK: - Helpers

    private static func dateKeys(for timeframe: DetailChartTimeframe, workouts: [WorkoutSession], now: Date) -> [String] {
        let todayKey = DateKey.format(now)
        let days: Int
        if timeframe == .all {
            let earliest = workouts.map(\.date).min() ?? DateKey.addDays(-89, to: todayKey)
            let span = max(30, min(365, DateKey.daysBetween(earliest, todayKey) + 1))
            days = span
        } else {
            days = timeframe.daysBack
        }

        let startKey = DateKey.addDays(-(days - 1), to: todayKey)
        var keys: [String] = []
        keys.reserveCapacity(days)
        for i in 0..<days {
            keys.append(DateKey.addDays(i, to: startKey))
        }
        return keys
    }

    private static func previousPeriodBounds(for currentKeys: [String]) -> (start: String, end: String)? {
        guard let first = currentKeys.first else { return nil }
        let span = max(1, currentKeys.count)
        let prevEnd = DateKey.addDays(-1, to: first)
        let prevStart = DateKey.addDays(-(span - 1), to: prevEnd)
        return (prevStart, prevEnd)
    }

    private static func formatPercentChange(current: Double, previous: Double, higherIsBetter: Bool = true) -> (String, Bool?) {
        guard previous > 0 else {
            if current > 0 { return ("+100%", higherIsBetter) }
            return ("0%", nil)
        }
        let pct = ((current - previous) / previous) * 100.0
        let rounded = Int(pct.rounded())
        if rounded == 0 { return ("0%", nil) }
        let sign = rounded > 0 ? "+" : ""
        let positive = higherIsBetter ? (rounded > 0) : (rounded < 0)
        return ("\(sign)\(rounded)%", positive)
    }

    // MARK: - 1. Activity Ring

    private static func buildActivityRingPayload(
        timeframe: DetailChartTimeframe,
        appData: AppData,
        now: Date
    ) -> HomeBlockDetailPayload {
        let window = timeframe.resolvedWindow(now: now)
        let weekly = AnalyticsEngine.computeWeeklyVolume(appData.workouts, exercises: appData.exercises, window: window)
        let progress = AnalyticsEngine.computeGoalProgress(
            workouts: appData.workouts,
            bodyweight: appData.bodyweight,
            goals: appData.goals,
            exercises: appData.exercises,
            now: now
        )

        let points = weekly.map { bucket in
            MetricChartPoint(
                id: bucket.weekStart,
                dateKey: bucket.weekStart,
                label: bucket.label,
                value: Double(bucket.sessions),
                detail: "\(bucket.sessions) sessions"
            )
        }

        let avg = points.isEmpty ? 0 : points.map(\.value).reduce(0, +) / Double(points.count)
        let peak = points.map(\.value).max() ?? 0
        let (prevPct, prevPositive) = compareHalfSeries(points.map(\.value))

        let logs = appData.workouts
            .sorted { $0.date > $1.date }
            .prefix(15)
            .map { w in
                MetricContributingLog(
                    id: w.id,
                    title: w.title,
                    subtitle: DateKey.formatFull(w.date),
                    valueLabel: "\(max(1, w.durationSec / 60)) min"
                )
            }

        return HomeBlockDetailPayload(
            kind: .activityRing,
            title: "Activity Ring",
            subtitle: "Weekly session target: \(appData.goals.weeklyWorkouts) workouts",
            heroValue: "\(progress.weekSessionsDone)/\(progress.weekSessionsTarget)",
            heroUnit: "SESSIONS",
            chartStyle: .bar,
            referenceValue: Double(appData.goals.weeklyWorkouts),
            referenceLabel: "Goal",
            points: points,
            summary: MetricSummaryStats(
                averageLabel: String(format: "%.1f /wk", avg),
                peakLabel: "\(Int(peak)) /wk",
                changePercentText: prevPct,
                changeIsPositive: prevPositive
            ),
            logs: Array(logs)
        )
    }

    // MARK: - 2. Volume

    private static func buildVolumePayload(
        timeframe: DetailChartTimeframe,
        appData: AppData,
        units: UnitPreferences,
        now: Date
    ) -> HomeBlockDetailPayload {
        let wUnit = units.weight
        let keys = dateKeys(for: timeframe, workouts: appData.workouts, now: now)
        let windowWorkouts = appData.workouts.filter { keys.first.map { $0 <= $0 } ?? true }
        _ = windowWorkouts

        var volumeByDate: [String: Double] = [:]
        for w in appData.workouts {
            let v = AnalyticsEngine.computeWorkoutVolume(w, exercises: appData.exercises)
            volumeByDate[w.date, default: 0] += v
        }

        let points: [MetricChartPoint] = keys.map { key in
            let canonicalKg = volumeByDate[key] ?? 0
            let displayVal = UnitConverter.displayVolume(canonicalKg, unit: wUnit)
            return MetricChartPoint(
                id: key,
                dateKey: key,
                label: DateKey.formatShort(key),
                value: displayVal,
                detail: "\(UnitConverter.formatInteger(displayVal)) \(wUnit.rawValue)"
            )
        }

        let nonZero = points.filter { $0.value > 0 }
        let currentTotal = points.map(\.value).reduce(0, +)
        let avgSession = nonZero.isEmpty ? 0 : currentTotal / Double(nonZero.count)
        let peakDay = points.map(\.value).max() ?? 0

        let prevTotal: Double = {
            guard let prev = previousPeriodBounds(for: keys) else { return 0 }
            return appData.workouts
                .filter { $0.date >= prev.start && $0.date <= prev.end }
                .reduce(0.0) { $0 + UnitConverter.displayVolume(AnalyticsEngine.computeWorkoutVolume($1, exercises: appData.exercises), unit: wUnit) }
        }()
        let (chgText, chgPos) = formatPercentChange(current: currentTotal, previous: prevTotal)

        let progress = AnalyticsEngine.computeGoalProgress(
            workouts: appData.workouts,
            bodyweight: appData.bodyweight,
            goals: appData.goals,
            exercises: appData.exercises,
            now: now
        )
        let weekVolDisplay = UnitConverter.displayVolume(progress.weekVolumeKg, unit: wUnit)

        let logs = appData.workouts
            .filter { $0.date >= (keys.first ?? "") }
            .sorted { $0.date > $1.date }
            .prefix(15)
            .map { w in
                let vol = UnitConverter.displayVolume(AnalyticsEngine.computeWorkoutVolume(w, exercises: appData.exercises), unit: wUnit)
                return MetricContributingLog(
                    id: w.id,
                    title: w.title,
                    subtitle: DateKey.formatFull(w.date),
                    valueLabel: "\(UnitConverter.formatInteger(vol)) \(wUnit.rawValue)"
                )
            }

        return HomeBlockDetailPayload(
            kind: .volume,
            title: "Training Volume",
            subtitle: "This week's lifted tonnage",
            heroValue: UnitConverter.formatInteger(weekVolDisplay),
            heroUnit: wUnit.rawValue.uppercased(),
            chartStyle: .bar,
            referenceValue: nil,
            referenceLabel: nil,
            points: points,
            summary: MetricSummaryStats(
                averageLabel: "\(UnitConverter.formatInteger(avgSession)) \(wUnit.rawValue)",
                peakLabel: "\(UnitConverter.formatInteger(peakDay)) \(wUnit.rawValue)",
                changePercentText: chgText,
                changeIsPositive: chgPos
            ),
            logs: Array(logs)
        )
    }

    // MARK: - 3. Target Weight

    private static func buildTargetWeightPayload(
        timeframe: DetailChartTimeframe,
        appData: AppData,
        units: UnitPreferences,
        now: Date
    ) -> HomeBlockDetailPayload {
        let wUnit = units.weight
        let window = timeframe.resolvedWindow(now: now)
        let series = AnalyticsEngine.computeBodyweightSeries(appData.bodyweight, window: window)

        let points = series.map { pt in
            let displayW = UnitConverter.displayWeight(pt.weightKg, unit: wUnit)
            let displayAvg = UnitConverter.displayWeight(pt.movingAvg7d, unit: wUnit)
            return MetricChartPoint(
                id: pt.date,
                dateKey: pt.date,
                label: pt.label,
                value: displayW,
                secondaryValue: displayAvg,
                detail: "\(UnitConverter.formatNumber(displayW)) \(wUnit.rawValue)"
            )
        }

        let avg = points.isEmpty ? 0 : points.map(\.value).reduce(0, +) / Double(points.count)
        let peak = points.map(\.value).max() ?? 0
        let firstVal = points.first?.value ?? 0
        let lastVal = points.last?.value ?? 0
        let (chgText, chgPos) = formatPercentChange(current: lastVal, previous: firstVal, higherIsBetter: appData.goals.targetBodyweightKg >= appData.goals.startBodyweightKg)

        let targetDisplay = UnitConverter.displayWeight(appData.goals.targetBodyweightKg, unit: wUnit)
        let currentDisplay = (appData.bodyweight.sorted { $0.date > $1.date }.first?.weightKg).map {
            UnitConverter.displayWeight($0, unit: wUnit)
        }

        let logs = appData.bodyweight
            .sorted { $0.date > $1.date }
            .prefix(15)
            .map { entry in
                MetricContributingLog(
                    id: entry.id,
                    title: DateKey.formatFull(entry.date),
                    subtitle: entry.note ?? "Bodyweight log",
                    valueLabel: UnitConverter.formatWeightWithUnit(entry.weightKg, unit: wUnit)
                )
            }

        return HomeBlockDetailPayload(
            kind: .targetWeight,
            title: "Target Weight",
            subtitle: "Goal: \(UnitConverter.formatWeightWithUnit(appData.goals.targetBodyweightKg, unit: wUnit))",
            heroValue: UnitConverter.formatNumber(currentDisplay ?? targetDisplay),
            heroUnit: wUnit.rawValue.uppercased(),
            chartStyle: .lineArea,
            referenceValue: targetDisplay,
            referenceLabel: "Target",
            points: points,
            summary: MetricSummaryStats(
                averageLabel: "\(UnitConverter.formatNumber(avg)) \(wUnit.rawValue)",
                peakLabel: "\(UnitConverter.formatNumber(peak)) \(wUnit.rawValue)",
                changePercentText: chgText,
                changeIsPositive: chgPos
            ),
            logs: Array(logs)
        )
    }

    // MARK: - 4. Steps

    private static func buildStepsPayload(
        timeframe: DetailChartTimeframe,
        healthKitDaily: [String: HealthKitDailySnapshot],
        now: Date
    ) -> HomeBlockDetailPayload {
        let keys = dateKeys(for: timeframe, workouts: [], now: now)
        let todayKey = DateKey.format(now)
        let todaySteps = healthKitDaily[todayKey]?.steps ?? 0

        let points = keys.map { key in
            let steps = (healthKitDaily[key]?.steps ?? 0).rounded()
            return MetricChartPoint(
                id: key,
                dateKey: key,
                label: DateKey.formatShort(key),
                value: steps,
                detail: "\(UnitConverter.formatInteger(steps)) steps"
            )
        }

        let activePoints = points.filter { $0.value > 0 }
        let total = points.map(\.value).reduce(0, +)
        let avg = activePoints.isEmpty ? 0 : total / Double(activePoints.count)
        let peak = points.map(\.value).max() ?? 0
        let prevTotal: Double = {
            guard let prev = previousPeriodBounds(for: keys) else { return 0 }
            return healthKitDaily.values
                .filter { $0.dateKey >= prev.start && $0.dateKey <= prev.end }
                .reduce(0.0) { $0 + ($1.steps ?? 0) }
        }()
        let (chgText, chgPos) = formatPercentChange(current: total, previous: prevTotal)

        let logs = points.reversed().filter { $0.value > 0 }.prefix(15).map { pt in
            MetricContributingLog(
                id: pt.dateKey,
                title: DateKey.formatFull(pt.dateKey),
                subtitle: "Apple Health daily steps",
                valueLabel: UnitConverter.formatInteger(pt.value)
            )
        }

        return HomeBlockDetailPayload(
            kind: .steps,
            title: "Daily Steps",
            subtitle: "Synced automatically from Apple Health",
            heroValue: UnitConverter.formatInteger(todaySteps),
            heroUnit: "STEPS",
            chartStyle: .bar,
            referenceValue: 10000,
            referenceLabel: "10k Goal",
            points: points,
            summary: MetricSummaryStats(
                averageLabel: UnitConverter.formatInteger(avg),
                peakLabel: UnitConverter.formatInteger(peak),
                changePercentText: chgText,
                changeIsPositive: chgPos
            ),
            logs: Array(logs)
        )
    }

    // MARK: - 5. Distance

    private static func buildDistancePayload(
        timeframe: DetailChartTimeframe,
        appData: AppData,
        healthKitDaily: [String: HealthKitDailySnapshot],
        units: UnitPreferences,
        now: Date
    ) -> HomeBlockDetailPayload {
        let dUnit = units.distance
        let keys = dateKeys(for: timeframe, workouts: appData.workouts, now: now)
        let todayKey = DateKey.format(now)

        var cardioByDate: [String: Double] = [:]
        for w in appData.workouts {
            for ex in w.exercises {
                for s in ex.sets where s.completed {
                    if let d = s.distanceKm, d > 0 {
                        cardioByDate[w.date, default: 0] += d
                    }
                }
            }
        }

        let points = keys.map { key in
            let hkKm = healthKitDaily[key]?.walkingRunningDistanceKm ?? 0
            let km = max(hkKm, cardioByDate[key] ?? 0)
            let display = UnitConverter.displayDistance(km, unit: dUnit)
            return MetricChartPoint(
                id: key,
                dateKey: key,
                label: DateKey.formatShort(key),
                value: display,
                detail: "\(UnitConverter.formatNumber(display)) \(dUnit.rawValue)"
            )
        }

        let todayKm = max(healthKitDaily[todayKey]?.walkingRunningDistanceKm ?? 0, cardioByDate[todayKey] ?? 0)
        let todayDisplay = UnitConverter.displayDistance(todayKm, unit: dUnit)

        let active = points.filter { $0.value > 0 }
        let total = points.map(\.value).reduce(0, +)
        let avg = active.isEmpty ? 0 : total / Double(active.count)
        let peak = points.map(\.value).max() ?? 0
        let prevTotal: Double = {
            guard let prev = previousPeriodBounds(for: keys) else { return 0 }
            return healthKitDaily.values
                .filter { $0.dateKey >= prev.start && $0.dateKey <= prev.end }
                .reduce(0.0) { $0 + UnitConverter.displayDistance($1.walkingRunningDistanceKm ?? 0, unit: dUnit) }
        }()
        let (chgText, chgPos) = formatPercentChange(current: total, previous: prevTotal)

        let logs = points.reversed().filter { $0.value > 0 }.prefix(15).map { pt in
            MetricContributingLog(
                id: pt.dateKey,
                title: DateKey.formatFull(pt.dateKey),
                subtitle: "Walking + running distance",
                valueLabel: "\(UnitConverter.formatNumber(pt.value)) \(dUnit.rawValue)"
            )
        }

        return HomeBlockDetailPayload(
            kind: .distance,
            title: "Distance",
            subtitle: "Walking & running distance",
            heroValue: UnitConverter.formatNumber(todayDisplay),
            heroUnit: dUnit.rawValue.uppercased(),
            chartStyle: .bar,
            referenceValue: nil,
            referenceLabel: nil,
            points: points,
            summary: MetricSummaryStats(
                averageLabel: "\(UnitConverter.formatNumber(avg)) \(dUnit.rawValue)",
                peakLabel: "\(UnitConverter.formatNumber(peak)) \(dUnit.rawValue)",
                changePercentText: chgText,
                changeIsPositive: chgPos
            ),
            logs: Array(logs)
        )
    }

    // MARK: - 6. Calories Burned (3-Tier)

    private static func buildCaloriesPayload(
        timeframe: DetailChartTimeframe,
        appData: AppData,
        userProfile: UserProfile,
        healthKitDaily: [String: HealthKitDailySnapshot],
        healthKitWorkouts: [String: WorkoutHealthMetrics],
        bodyMeasurements: HealthKitBodyMeasurements,
        now: Date
    ) -> HomeBlockDetailPayload {
        let keys = dateKeys(for: timeframe, workouts: appData.workouts, now: now)
        let todayKey = DateKey.format(now)
        let biometrics = BiometricProfileInput.resolve(
            profile: userProfile,
            bodyweightEntries: appData.bodyweight,
            healthMetrics: bodyMeasurements,
            asOf: now
        )

        let summaries: [DailyCalorieSummary] = keys.map { key in
            let snap = healthKitDaily[key] ?? HealthKitDailySnapshot(dateKey: key)
            return CalorieEngine.computeDailySummary(
                dateKey: key,
                workouts: appData.workouts,
                exercises: appData.exercises,
                biometrics: biometrics,
                dailySnapshot: snap,
                workoutMetricsByID: healthKitWorkouts
            )
        }

        let points = summaries.map { sum in
            MetricChartPoint(
                id: sum.dateKey,
                dateKey: sum.dateKey,
                label: DateKey.formatShort(sum.dateKey),
                value: sum.activeKcal,
                detail: "\(UnitConverter.formatInteger(sum.activeKcal)) kcal (\(sum.tier.badgeLabel))"
            )
        }

        let todaySummary = summaries.last ?? CalorieEngine.computeDailySummary(
            dateKey: todayKey,
            workouts: appData.workouts,
            exercises: appData.exercises,
            biometrics: biometrics,
            dailySnapshot: healthKitDaily[todayKey] ?? HealthKitDailySnapshot(dateKey: todayKey),
            workoutMetricsByID: healthKitWorkouts
        )

        let active = points.filter { $0.value > 0 }
        let total = points.map(\.value).reduce(0, +)
        let avg = active.isEmpty ? 0 : total / Double(active.count)
        let peak = points.map(\.value).max() ?? 0
        let (chgText, chgPos) = compareHalfSeries(points.map(\.value))

        let logs = summaries.reversed().filter { $0.activeKcal > 0 }.prefix(15).map { sum in
            MetricContributingLog(
                id: sum.dateKey,
                title: DateKey.formatFull(sum.dateKey),
                subtitle: "\(sum.tier.badgeLabel) · BMR \(Int(sum.bmrKcal)) kcal",
                valueLabel: "\(UnitConverter.formatInteger(sum.activeKcal)) kcal"
            )
        }

        return HomeBlockDetailPayload(
            kind: .caloriesBurned,
            title: "Calories Burned",
            subtitle: "\(todaySummary.tier.rawValue) · BMR \(Int(todaySummary.bmrKcal)) kcal",
            heroValue: UnitConverter.formatInteger(todaySummary.activeKcal),
            heroUnit: "KCAL",
            chartStyle: .bar,
            referenceValue: nil,
            referenceLabel: nil,
            points: points,
            summary: MetricSummaryStats(
                averageLabel: "\(UnitConverter.formatInteger(avg)) kcal",
                peakLabel: "\(UnitConverter.formatInteger(peak)) kcal",
                changePercentText: chgText,
                changeIsPositive: chgPos
            ),
            logs: Array(logs)
        )
    }

    // MARK: - 7. Workout Streak

    private static func buildStreakPayload(
        timeframe: DetailChartTimeframe,
        appData: AppData,
        now: Date
    ) -> HomeBlockDetailPayload {
        let calData = AnalyticsEngine.computeCalendarAnalytics(
            workouts: appData.workouts,
            exercises: appData.exercises,
            weeklyWorkoutGoal: appData.goals.weeklyWorkouts,
            now: now
        )
        let window = timeframe.resolvedWindow(now: now)
        let weekly = AnalyticsEngine.computeWeeklyVolume(appData.workouts, exercises: appData.exercises, window: window)

        let points = weekly.map { bucket in
            MetricChartPoint(
                id: bucket.weekStart,
                dateKey: bucket.weekStart,
                label: bucket.label,
                value: Double(bucket.sessions),
                detail: "\(bucket.sessions) workouts"
            )
        }

        let avg = points.isEmpty ? 0 : points.map(\.value).reduce(0, +) / Double(points.count)
        let (chgText, chgPos) = compareHalfSeries(points.map(\.value))

        let logs = appData.workouts
            .sorted { $0.date > $1.date }
            .prefix(15)
            .map { w in
                MetricContributingLog(
                    id: w.id,
                    title: w.title,
                    subtitle: DateKey.formatFull(w.date),
                    valueLabel: "\(AnalyticsEngine.computeWorkoutCompletedSets(w)) sets"
                )
            }

        return HomeBlockDetailPayload(
            kind: .workoutStreak,
            title: "Workout Streak",
            subtitle: "Best week streak: \(calData.bestActiveWeekStreak)w · Daily streak: \(calData.currentDailyStreak)d",
            heroValue: "\(calData.activeWeekStreak)",
            heroUnit: "WEEKS",
            chartStyle: .bar,
            referenceValue: Double(appData.goals.weeklyWorkouts),
            referenceLabel: "Goal",
            points: points,
            summary: MetricSummaryStats(
                averageLabel: String(format: "%.1f /wk", avg),
                peakLabel: "\(calData.bestActiveWeekStreak)w best",
                changePercentText: chgText,
                changeIsPositive: chgPos
            ),
            logs: Array(logs)
        )
    }

    // MARK: - 8. Exercise 1RM

    private static func buildExercise1RMPayload(
        timeframe: DetailChartTimeframe,
        appData: AppData,
        units: UnitPreferences,
        exerciseId: String?,
        now: Date
    ) -> HomeBlockDetailPayload {
        let wUnit = units.weight
        let fallbackExId = appData.workouts.first?.exercises.first?.exerciseId ?? appData.exercises.first?.id ?? "bench-press-barbell"
        let targetExId = exerciseId ?? fallbackExId
        let exName = appData.exercises.first(where: { $0.id == targetExId })?.name ?? "Exercise"

        let window = timeframe.resolvedWindow(now: now)
        let progressSeries = AnalyticsEngine.computeExerciseProgressSeries(
            appData.workouts,
            exerciseId: targetExId,
            exercises: appData.exercises,
            window: window
        )

        let points = progressSeries.map { pt in
            let display1RM = UnitConverter.displayWeight(pt.estimated1RM, unit: wUnit)
            return MetricChartPoint(
                id: pt.date,
                dateKey: pt.date,
                label: pt.label,
                value: display1RM,
                detail: "\(UnitConverter.formatNumber(display1RM)) \(wUnit.rawValue) (\(pt.bestSetLabel))"
            )
        }

        let current1RM = points.last?.value ?? 0
        let avg = points.isEmpty ? 0 : points.map(\.value).reduce(0, +) / Double(points.count)
        let peak = points.map(\.value).max() ?? 0
        let first = points.first?.value ?? 0
        let (chgText, chgPos) = formatPercentChange(current: current1RM, previous: first)

        let logs = progressSeries.reversed().prefix(15).map { pt in
            let display1RM = UnitConverter.displayWeight(pt.estimated1RM, unit: wUnit)
            return MetricContributingLog(
                id: pt.date,
                title: DateKey.formatFull(pt.date),
                subtitle: pt.bestSetLabel,
                valueLabel: "\(UnitConverter.formatNumber(display1RM)) \(wUnit.rawValue)"
            )
        }

        return HomeBlockDetailPayload(
            kind: .exercise1RM,
            title: exName,
            subtitle: "Estimated 1-Rep Max progression",
            heroValue: UnitConverter.formatNumber(current1RM),
            heroUnit: wUnit.rawValue.uppercased(),
            chartStyle: .lineArea,
            referenceValue: nil,
            referenceLabel: nil,
            points: points,
            summary: MetricSummaryStats(
                averageLabel: "\(UnitConverter.formatNumber(avg)) \(wUnit.rawValue)",
                peakLabel: "\(UnitConverter.formatNumber(peak)) \(wUnit.rawValue)",
                changePercentText: chgText,
                changeIsPositive: chgPos
            ),
            logs: Array(logs)
        )
    }

    // MARK: - 9. Muscle Group Split

    private static func buildMuscleSplitPayload(
        timeframe: DetailChartTimeframe,
        appData: AppData,
        units: UnitPreferences,
        now: Date
    ) -> HomeBlockDetailPayload {
        let wUnit = units.weight
        let window = timeframe.resolvedWindow(now: now)
        let split = AnalyticsEngine.computeMuscleGroupSplit(appData.workouts, exercises: appData.exercises, window: window)

        let points = split.prefix(10).map { item in
            MetricChartPoint(
                id: item.muscleGroup.rawValue,
                dateKey: item.muscleGroup.rawValue,
                label: item.muscleGroup.rawValue,
                value: Double(item.sets),
                detail: "\(item.sets) sets (\(Int(item.percentage.rounded()))%)"
            )
        }

        let topMuscle = split.first?.muscleGroup.rawValue ?? "—"
        let totalSets = split.reduce(0) { $0 + $1.sets }
        let avg = split.isEmpty ? 0 : Double(totalSets) / Double(split.count)
        let peak = Double(split.first?.sets ?? 0)

        let logs = split.map { item in
            let vol = UnitConverter.displayVolume(item.volumeKg, unit: wUnit)
            return MetricContributingLog(
                id: item.muscleGroup.rawValue,
                title: item.muscleGroup.rawValue,
                subtitle: "\(UnitConverter.formatInteger(vol)) \(wUnit.rawValue) · \(Int(item.percentage.rounded()))%",
                valueLabel: "\(item.sets) sets"
            )
        }

        return HomeBlockDetailPayload(
            kind: .muscleGroupSplit,
            title: "Muscle Group Split",
            subtitle: "Working sets distribution",
            heroValue: topMuscle,
            heroUnit: "\(totalSets) SETS",
            chartStyle: .bar,
            referenceValue: nil,
            referenceLabel: nil,
            points: points,
            summary: MetricSummaryStats(
                averageLabel: String(format: "%.1f sets", avg),
                peakLabel: "\(Int(peak)) sets",
                changePercentText: "\(split.count) groups",
                changeIsPositive: nil
            ),
            logs: logs
        )
    }

    // MARK: - 10. Session Duration

    private static func buildSessionDurationPayload(
        timeframe: DetailChartTimeframe,
        appData: AppData,
        now: Date
    ) -> HomeBlockDetailPayload {
        let keys = dateKeys(for: timeframe, workouts: appData.workouts, now: now)
        let filtered = appData.workouts
            .filter { $0.date >= (keys.first ?? "") }
            .sorted { $0.date < $1.date }

        let points = filtered.map { w in
            let mins = Double(max(1, w.durationSec / 60))
            return MetricChartPoint(
                id: w.id,
                dateKey: w.date,
                label: DateKey.formatShort(w.date),
                value: mins,
                detail: "\(Int(mins)) min · \(w.title)"
            )
        }

        let totalMin = points.map(\.value).reduce(0, +)
        let avgMin = points.isEmpty ? 0 : totalMin / Double(points.count)
        let peakMin = points.map(\.value).max() ?? 0
        let (chgText, chgPos) = compareHalfSeries(points.map(\.value))

        let logs = filtered.reversed().prefix(15).map { w in
            MetricContributingLog(
                id: w.id,
                title: w.title,
                subtitle: DateKey.formatFull(w.date),
                valueLabel: "\(max(1, w.durationSec / 60)) min"
            )
        }

        return HomeBlockDetailPayload(
            kind: .sessionDuration,
            title: "Session Duration",
            subtitle: "Active workout duration per session",
            heroValue: "\(Int(avgMin.rounded()))",
            heroUnit: "AVG MIN",
            chartStyle: .bar,
            referenceValue: avgMin > 0 ? avgMin : nil,
            referenceLabel: "Avg",
            points: points,
            summary: MetricSummaryStats(
                averageLabel: "\(Int(avgMin.rounded())) min",
                peakLabel: "\(Int(peakMin.rounded())) min",
                changePercentText: chgText,
                changeIsPositive: chgPos
            ),
            logs: Array(logs)
        )
    }

    private static func compareHalfSeries(_ values: [Double]) -> (String, Bool?) {
        guard values.count >= 2 else { return ("0%", nil) }
        let mid = values.count / 2
        let firstHalf = values[..<mid].reduce(0, +)
        let secondHalf = values[mid...].reduce(0, +)
        return formatPercentChange(current: secondHalf, previous: firstHalf)
    }
}
