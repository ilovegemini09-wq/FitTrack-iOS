import Foundation

// MARK: - Detail Chart Timeframes & Models

public enum DetailChartTimeframe: String, CaseIterable, Identifiable, Sendable {
    case sevenDays = "7D"
    case oneMonth = "1M"
    case threeMonths = "3M"
    case oneYear = "1Y"
    case all = "All"

    public var id: String { rawValue }

    public var displayLabel: String {
        L10n.string(rawValue)
    }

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
    public let floorsBadgeText: String?

    public init(
        kind: HomeBlockKind,
        title: String,
        subtitle: String,
        heroValue: String,
        heroUnit: String,
        chartStyle: DetailChartStyle,
        referenceValue: Double?,
        referenceLabel: String?,
        points: [MetricChartPoint],
        summary: MetricSummaryStats,
        logs: [MetricContributingLog],
        floorsBadgeText: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.heroValue = heroValue
        self.heroUnit = heroUnit
        self.chartStyle = chartStyle
        self.referenceValue = referenceValue
        self.referenceLabel = referenceLabel
        self.points = points
        self.summary = summary
        self.logs = logs
        self.floorsBadgeText = floorsBadgeText
    }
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
        let rounded = pct.clampedInt(min: -999, max: 999)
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
                detail: L10n.format("%lld sessions", bucket.sessions)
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
                    valueLabel: L10n.format("%lld min", max(1, w.durationSec / 60))
                )
            }

        return HomeBlockDetailPayload(
            kind: .activityRing,
            title: L10n.string("Activity Ring"),
            subtitle: L10n.format("Weekly session target: %lld workouts", appData.goals.weeklyWorkouts),
            heroValue: "\(progress.weekSessionsDone)/\(progress.weekSessionsTarget)",
            heroUnit: L10n.string("SESSIONS"),
            chartStyle: .bar,
            referenceValue: Double(appData.goals.weeklyWorkouts),
            referenceLabel: L10n.string("Goal"),
            points: points,
            summary: MetricSummaryStats(
                averageLabel: L10n.format("%.1f /wk", avg),
                peakLabel: L10n.format("%lld /wk", Int(peak)),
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
            title: L10n.string("Training Volume"),
            subtitle: L10n.string("This week's lifted tonnage"),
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
                    subtitle: entry.note ?? L10n.string("Bodyweight log"),
                    valueLabel: UnitConverter.formatWeightWithUnit(entry.weightKg, unit: wUnit)
                )
            }

        return HomeBlockDetailPayload(
            kind: .targetWeight,
            title: L10n.string("Target Weight"),
            subtitle: L10n.format("Goal: %@", UnitConverter.formatWeightWithUnit(appData.goals.targetBodyweightKg, unit: wUnit)),
            heroValue: UnitConverter.formatNumber(currentDisplay ?? targetDisplay),
            heroUnit: wUnit.rawValue.uppercased(),
            chartStyle: .lineArea,
            referenceValue: targetDisplay,
            referenceLabel: L10n.string("Target"),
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

    private static func resolvedFloorsBadge(
        todayKey: String,
        keys: [String],
        dailySnapshots: [String: HealthKitDailySnapshot]
    ) -> String? {
        let todayFloors = dailySnapshots[todayKey]?.floorsAscended ?? 0
        let periodFloors = keys.reduce(0) { $0 + ($1 == todayKey ? todayFloors : (dailySnapshots[$1]?.floorsAscended ?? 0)) }
        if todayFloors > 0 && periodFloors > todayFloors {
            return L10n.format("%lld floors today · %lld in period", todayFloors, periodFloors)
        }
        if todayFloors > 0 {
            return L10n.format("%lld floors today", todayFloors)
        }
        if periodFloors > 0 {
            return L10n.format("%lld floors in period", periodFloors)
        }
        return nil
    }

    private static func buildStepsPayload(
        timeframe: DetailChartTimeframe,
        healthKitDaily: [String: HealthKitDailySnapshot],
        now: Date
    ) -> HomeBlockDetailPayload {
        let keys = dateKeys(for: timeframe, workouts: [], now: now)
        let todayKey = DateKey.format(now)
        let todaySteps = healthKitDaily[todayKey]?.steps ?? 0

        let activeSource: ActivityDataSource = {
            if let todaySrc = healthKitDaily[todayKey]?.source, todaySrc != .none, (healthKitDaily[todayKey]?.steps ?? 0) > 0 {
                return todaySrc
            }
            for key in keys.reversed() {
                if let snap = healthKitDaily[key], (snap.steps ?? 0) > 0, snap.source != .none {
                    return snap.source
                }
            }
            return .none
        }()

        let points = keys.map { key in
            let snap = healthKitDaily[key]
            let steps = (snap?.steps ?? 0).rounded()
            let floors = snap?.floorsAscended ?? 0
            let treadmill = (snap?.treadmillSteps ?? 0).rounded()
            let detailText: String = if floors > 0 && treadmill > 0 {
                L10n.format("%@ steps · %@ treadmill · %lld floors", UnitConverter.formatInteger(steps), UnitConverter.formatInteger(treadmill), floors)
            } else if treadmill > 0 {
                L10n.format("%@ steps (incl. %@ treadmill)", UnitConverter.formatInteger(steps), UnitConverter.formatInteger(treadmill))
            } else if floors > 0 {
                L10n.format("%@ steps · %lld floors", UnitConverter.formatInteger(steps), floors)
            } else {
                L10n.format("%@ steps", UnitConverter.formatInteger(steps))
            }
            return MetricChartPoint(
                id: key,
                dateKey: key,
                label: DateKey.formatShort(key),
                value: steps,
                detail: detailText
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
            let snap = healthKitDaily[pt.dateKey]
            let sourceName: String = switch snap?.source ?? .none {
            case .coreMotion: L10n.string("Motion & Fitness")
            case .loggedWorkout: L10n.string("Treadmill Workout (Estimated)")
            case .healthKit, .none: L10n.string("Apple Health daily steps")
            }
            let treadmill = (snap?.treadmillSteps ?? 0).rounded()
            let floors = snap?.floorsAscended ?? 0
            var parts = [sourceName]
            if treadmill > 0 && snap?.source != .loggedWorkout {
                parts.append(L10n.format("+%@ treadmill", UnitConverter.formatInteger(treadmill)))
            }
            if floors > 0 {
                parts.append(L10n.format("%lld floors", floors))
            }
            return MetricContributingLog(
                id: pt.dateKey,
                title: DateKey.formatFull(pt.dateKey),
                subtitle: parts.joined(separator: " · "),
                valueLabel: UnitConverter.formatInteger(pt.value)
            )
        }

        let headerSubtitle: String = switch activeSource {
        case .healthKit:
            L10n.string("Synced automatically from Apple Health")
        case .coreMotion:
            L10n.string("Tracked via iPhone Motion & Fitness")
        case .loggedWorkout:
            L10n.string("Estimated from logged treadmill workouts")
        case .none:
            L10n.string("Enable Apple Health or Motion & Fitness to track steps")
        }

        return HomeBlockDetailPayload(
            kind: .steps,
            title: L10n.string("Daily Steps"),
            subtitle: headerSubtitle,
            heroValue: UnitConverter.formatInteger(todaySteps),
            heroUnit: L10n.string("STEPS"),
            chartStyle: .bar,
            referenceValue: 10000,
            referenceLabel: L10n.string("10k Goal"),
            points: points,
            summary: MetricSummaryStats(
                averageLabel: UnitConverter.formatInteger(avg),
                peakLabel: UnitConverter.formatInteger(peak),
                changePercentText: chgText,
                changeIsPositive: chgPos
            ),
            logs: Array(logs),
            floorsBadgeText: resolvedFloorsBadge(todayKey: todayKey, keys: keys, dailySnapshots: healthKitDaily)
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

        let activeSource: ActivityDataSource = {
            if let todaySrc = healthKitDaily[todayKey]?.source, todaySrc != .none,
               (healthKitDaily[todayKey]?.walkingRunningDistanceKm ?? 0) > 0 {
                return todaySrc
            }
            for key in keys.reversed() {
                if let snap = healthKitDaily[key], (snap.walkingRunningDistanceKm ?? 0) > 0, snap.source != .none {
                    return snap.source
                }
            }
            return .none
        }()

        let points = keys.map { key in
            let snap = healthKitDaily[key]
            let hkKm = snap?.walkingRunningDistanceKm ?? 0
            let km = max(hkKm, cardioByDate[key] ?? 0)
            let display = UnitConverter.displayDistance(km, unit: dUnit)
            let floors = snap?.floorsAscended ?? 0
            let baseDetail = "\(UnitConverter.formatNumber(display)) \(dUnit.rawValue)"
            let detailText = floors > 0 ? "\(baseDetail) · \(L10n.format("%lld floors", floors))" : baseDetail
            return MetricChartPoint(
                id: key,
                dateKey: key,
                label: DateKey.formatShort(key),
                value: display,
                detail: detailText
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
            let snap = healthKitDaily[pt.dateKey]
            let baseSub: String = if (snap?.walkingRunningDistanceKm ?? 0) > 0, snap?.source == .coreMotion {
                L10n.string("Motion & Fitness")
            } else if (snap?.walkingRunningDistanceKm ?? 0) > 0, snap?.source == .healthKit {
                L10n.string("Apple Health")
            } else {
                L10n.string("Walking + running distance")
            }
            let floors = snap?.floorsAscended ?? 0
            let logSub = floors > 0 ? "\(baseSub) · \(L10n.format("%lld floors", floors))" : baseSub
            return MetricContributingLog(
                id: pt.dateKey,
                title: DateKey.formatFull(pt.dateKey),
                subtitle: logSub,
                valueLabel: "\(UnitConverter.formatNumber(pt.value)) \(dUnit.rawValue)"
            )
        }

        let headerSubtitle: String = switch activeSource {
        case .coreMotion:
            L10n.string("Tracked via iPhone Motion & Fitness")
        case .healthKit, .loggedWorkout, .none:
            L10n.string("Walking & running distance")
        }

        return HomeBlockDetailPayload(
            kind: .distance,
            title: L10n.string("Distance"),
            subtitle: headerSubtitle,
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
            logs: Array(logs),
            floorsBadgeText: resolvedFloorsBadge(todayKey: todayKey, keys: keys, dailySnapshots: healthKitDaily)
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
            title: L10n.string("Calories Burned"),
            subtitle: "\(todaySummary.tier.localizedTitle) · BMR \(Int(todaySummary.bmrKcal)) kcal",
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
            weeklyWorkoutGoal: appData.goals.weeklyWorkouts
        )
        let window = timeframe.resolvedWindow(now: now)
        let weekly = AnalyticsEngine.computeWeeklyVolume(appData.workouts, exercises: appData.exercises, window: window)

        let points = weekly.map { bucket in
            MetricChartPoint(
                id: bucket.weekStart,
                dateKey: bucket.weekStart,
                label: bucket.label,
                value: Double(bucket.sessions),
                detail: L10n.format("%lld workouts", bucket.sessions)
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
                    valueLabel: L10n.format("%lld sets", AnalyticsEngine.computeWorkoutCompletedSets(w))
                )
            }

        return HomeBlockDetailPayload(
            kind: .workoutStreak,
            title: L10n.string("Workout Streak"),
            subtitle: L10n.format("Best week streak: %lldw · Daily streak: %lldd", calData.bestActiveWeekStreak, calData.currentDailyStreak),
            heroValue: "\(calData.activeWeekStreak)",
            heroUnit: L10n.string("WEEKS"),
            chartStyle: .bar,
            referenceValue: Double(appData.goals.weeklyWorkouts),
            referenceLabel: L10n.string("Goal"),
            points: points,
            summary: MetricSummaryStats(
                averageLabel: L10n.format("%.1f /wk", avg),
                peakLabel: L10n.format("%lldw best", calData.bestActiveWeekStreak),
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
        let exDef = appData.exercises.first(where: { $0.id == targetExId })
        let exName = exDef.map { ExerciseLocalization.localizedName(for: $0) } ?? L10n.string("Exercise")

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
            subtitle: L10n.string("Estimated 1-Rep Max progression"),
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
                label: item.muscleGroup.localizedName,
                value: Double(item.sets),
                detail: L10n.format("%lld sets (%lld%%)", item.sets, Int(item.percentage.rounded()))
            )
        }

        let topMuscle = split.first?.muscleGroup.localizedName ?? "—"
        let totalSets = split.reduce(0) { $0 + $1.sets }
        let avg = split.isEmpty ? 0 : Double(totalSets) / Double(split.count)
        let peak = Double(split.first?.sets ?? 0)

        let logs = split.map { item in
            let vol = UnitConverter.displayVolume(item.volumeKg, unit: wUnit)
            return MetricContributingLog(
                id: item.muscleGroup.rawValue,
                title: item.muscleGroup.localizedName,
                subtitle: "\(UnitConverter.formatInteger(vol)) \(wUnit.rawValue) · \(Int(item.percentage.rounded()))%",
                valueLabel: L10n.format("%lld sets", item.sets)
            )
        }

        return HomeBlockDetailPayload(
            kind: .muscleGroupSplit,
            title: L10n.string("Muscle Group Split"),
            subtitle: L10n.string("Working sets distribution"),
            heroValue: topMuscle,
            heroUnit: L10n.format("%lld SETS", totalSets),
            chartStyle: .bar,
            referenceValue: nil,
            referenceLabel: nil,
            points: points,
            summary: MetricSummaryStats(
                averageLabel: L10n.format("%.1f sets", avg),
                peakLabel: L10n.format("%lld sets", Int(peak)),
                changePercentText: L10n.format("%lld groups", split.count),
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
                detail: "\(L10n.format("%lld min", Int(mins))) · \(w.title)"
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
                valueLabel: L10n.format("%lld min", max(1, w.durationSec / 60))
            )
        }

        return HomeBlockDetailPayload(
            kind: .sessionDuration,
            title: L10n.string("Session Duration"),
            subtitle: L10n.string("Active workout duration per session"),
            heroValue: "\(Int(avgMin.rounded()))",
            heroUnit: L10n.string("AVG MIN"),
            chartStyle: .bar,
            referenceValue: avgMin > 0 ? avgMin : nil,
            referenceLabel: L10n.string("Avg"),
            points: points,
            summary: MetricSummaryStats(
                averageLabel: L10n.format("%lld min", Int(avgMin.rounded())),
                peakLabel: L10n.format("%lld min", Int(peakMin.rounded())),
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
