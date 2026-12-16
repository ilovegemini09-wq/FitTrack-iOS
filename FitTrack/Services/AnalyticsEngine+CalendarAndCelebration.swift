import Foundation

extension AnalyticsEngine {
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
