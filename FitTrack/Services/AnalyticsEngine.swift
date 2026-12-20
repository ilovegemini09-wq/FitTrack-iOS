import Foundation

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
        if exDef?.isMobilityOrWarmup == true {
            return []
        }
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
                            sumReps = sumReps.saturatingAdd(s.reps, max: 1_000_000)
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
                if def?.isMobilityOrWarmup == true {
                    continue
                }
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

    // MARK: - Live Mid-Workout PR Baselines

    public struct ExercisePRBaseline: Equatable, Sendable {
        public let bestEstimated1RM: Double?
        public let bestReps: Int?
        public let bestDistanceKm: Double?

        public init(
            bestEstimated1RM: Double? = nil,
            bestReps: Int? = nil,
            bestDistanceKm: Double? = nil
        ) {
            self.bestEstimated1RM = bestEstimated1RM
            self.bestReps = bestReps
            self.bestDistanceKm = bestDistanceKm
        }
    }

    public static func computeExercisePRBaselines(
        workouts: [WorkoutSession],
        exercises: [ExerciseDefinition]
    ) -> [String: ExercisePRBaseline] {
        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        var best1RMByEx: [String: Double] = [:]
        var bestRepsByEx: [String: Int] = [:]
        var bestDistByEx: [String: Double] = [:]

        for w in workouts {
            for log in w.exercises {
                let def = exMap[log.exerciseId]
                if def?.isMobilityOrWarmup == true {
                    continue
                }
                let kind = def?.kind ?? .strength
                switch kind {
                case .cardio:
                    for s in log.sets where s.completed {
                        if let d = s.distanceKm, d > 0 {
                            bestDistByEx[log.exerciseId] = max(bestDistByEx[log.exerciseId] ?? 0, d)
                        }
                    }
                case .reps:
                    for s in log.sets where s.completed && s.setType != .warmup {
                        if s.reps > 0 {
                            bestRepsByEx[log.exerciseId] = max(bestRepsByEx[log.exerciseId] ?? 0, s.reps)
                        }
                    }
                case .strength:
                    for s in log.sets where s.completed && s.setType != .warmup {
                        let e1rm = estimate1RM(weightKg: s.weightKg, reps: s.reps)
                        if e1rm > 0 {
                            best1RMByEx[log.exerciseId] = max(best1RMByEx[log.exerciseId] ?? 0, e1rm)
                        }
                    }
                }
            }
        }

        let allIDs = Set(best1RMByEx.keys).union(bestRepsByEx.keys).union(bestDistByEx.keys)
        var result: [String: ExercisePRBaseline] = [:]
        for id in allIDs {
            result[id] = ExercisePRBaseline(
                bestEstimated1RM: best1RMByEx[id],
                bestReps: bestRepsByEx[id],
                bestDistanceKm: bestDistByEx[id]
            )
        }
        return result
    }

    public static func isLivePRSet(
        _ set: WorkoutSet,
        kind: ExerciseKind,
        baseline: ExercisePRBaseline?
    ) -> Bool {
        guard set.completed, let baseline else { return false }
        switch kind {
        case .cardio:
            guard let prev = baseline.bestDistanceKm, prev > 0, let dist = set.distanceKm else {
                return false
            }
            return dist > prev
        case .reps:
            guard set.setType != .warmup, let prev = baseline.bestReps, prev > 0 else {
                return false
            }
            return set.reps > prev
        case .strength:
            guard set.setType != .warmup, let prev = baseline.bestEstimated1RM, prev > 0 else {
                return false
            }
            return estimate1RM(weightKg: set.weightKg, reps: set.reps) > prev + 0.4
        }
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
                if def?.isMobilityOrWarmup == true {
                    continue
                }
                let group = def?.muscleGroup ?? .chest
                let isUnilateral = def?.isUnilateral ?? false
                var entry = counts[group] ?? (0, 0)
                for s in log.sets where s.completed && s.setType != .warmup {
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
                bodyweightPct = ((achieved / totalDelta) * 100.0).clampedInt(min: 0, max: 100)
            }
        }

        let sessionsTarget = max(1, goals.weeklyWorkouts)
        let volumeTarget = max(1000.0, goals.weeklyVolumeKg)
        return GoalProgressSummary(
            weekSessionsDone: weekSessionsDone,
            weekSessionsTarget: sessionsTarget,
            weekSessionsPct: ((Double(weekSessionsDone) / Double(sessionsTarget)) * 100.0).clampedInt(min: 0, max: 100),
            weekVolumeKg: weekVolumeKg.rounded(),
            weekVolumeTargetKg: volumeTarget,
            weekVolumePct: ((weekVolumeKg / volumeTarget) * 100.0).clampedInt(min: 0, max: 100),
            currentBodyweightKg: currentBw,
            targetBodyweightKg: goals.targetBodyweightKg,
            bodyweightPct: bodyweightPct
        )
    }
}
