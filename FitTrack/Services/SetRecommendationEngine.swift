import Foundation

public enum SetRecommendationEngine: Sendable {
    public struct RecommendationResult: Equatable, Sendable {
        public let sets: [WorkoutSet]
        public let hintText: String?

        public init(sets: [WorkoutSet], hintText: String? = nil) {
            self.sets = sets
            self.hintText = hintText
        }
    }

    // MARK: - Plate-Friendly Weight Helpers

    public static func roundWeightKg(_ kg: Double, weightUnit: WeightUnit) -> Double {
        guard kg.isFinite, kg > 0 else { return 0 }
        switch weightUnit {
        case .lbs:
            let lbs = UnitConverter.displayWeight(kg, unit: .lbs)
            let step: Double = lbs >= 90 ? 5.0 : 2.5
            let roundedLbs = (lbs / step).rounded() * step
            return UnitConverter.canonicalWeight(max(0, roundedLbs), unit: .lbs)
                .clamped(to: 0...DomainBounds.maxWeightKg)
        case .kg:
            let step: Double = kg >= 40 ? 2.5 : 1.25
            let roundedKg = (kg / step).rounded() * step
            return max(0, roundedKg).clamped(to: 0...DomainBounds.maxWeightKg)
        }
    }

    public static func weightIncrementKg(for baseKg: Double, weightUnit: WeightUnit) -> Double {
        switch weightUnit {
        case .lbs:
            let baseLbs = UnitConverter.displayWeight(max(0, baseKg), unit: .lbs)
            let stepLbs: Double = baseLbs >= 90 ? 5.0 : 2.5
            return UnitConverter.canonicalWeight(stepLbs, unit: .lbs)
        case .kg:
            return baseKg >= 40 ? 2.5 : 1.25
        }
    }

    // MARK: - History Lookup

    public static func recentExerciseSessions(
        workouts: [WorkoutSession],
        exerciseId: String,
        limit: Int = 3
    ) -> [[WorkoutSet]] {
        guard limit > 0 else { return [] }
        let sorted = workouts.sorted {
            if $0.date != $1.date {
                return $0.date > $1.date
            }
            return $0.startedAt > $1.startedAt
        }

        var results: [[WorkoutSet]] = []
        for workout in sorted {
            guard let log = workout.exercises.first(where: { $0.exerciseId == exerciseId }) else {
                continue
            }
            let completed = log.sets.filter(\.completed)
            guard !completed.isEmpty else { continue }
            results.append(completed)
            if results.count >= limit {
                break
            }
        }
        return results
    }

    // MARK: - Layer A: Pre-Workout History Recommendations

    public static func recommendInitialSets(
        for exercise: ExerciseDefinition,
        workouts: [WorkoutSession],
        prescription: ProgramExercisePrescription? = nil,
        coachAdjustment: CoachAdjustmentProfile? = nil,
        isMainLift: Bool = false,
        unitPreferences: UnitPreferences = .default,
        locale: Locale = AppLocalization.currentLocale
    ) -> RecommendationResult {
        let nowMs = Int(Date().timeIntervalSince1970 * 1000)
        if exercise.isMobilityOrWarmup || (prescription?.resolvedPhase ?? .main) != .main {
            let count = max(1, prescription?.sets ?? 1)
            let reps = prescription?.defaultRepsValue ?? (prescription?.targetHoldSec != nil ? 1 : 10)
            let sets = (0..<count).map { idx in
                WorkoutSet(
                    id: "set_\(nowMs)_\(idx)_\(UUID().uuidString.prefix(8))",
                    weightKg: 0,
                    reps: reps,
                    durationSec: prescription?.targetHoldSec,
                    setType: .warmup,
                    completed: false
                )
            }
            return RecommendationResult(sets: sets, hintText: nil)
        }
        let recent = recentExerciseSessions(workouts: workouts, exerciseId: exercise.id, limit: 3)

        if let prev = recent.first, !prev.isEmpty {
            let hasDirectCoachOverride: Bool = {
                guard let coach = coachAdjustment, !coach.isBaseline else { return false }
                return abs(coach.weightScale - 1.0) > 0.001 || coach.repDelta != 0
            }()

            var recommendedSets: [WorkoutSet]
            var hintText: String? = nil

            if hasDirectCoachOverride, let coach = coachAdjustment {
                recommendedSets = prev.enumerated().map { idx, s in
                    let adjustedWeight = coach.adjustedWeightKg(
                        baseWeightKg: s.weightKg,
                        kind: exercise.kind,
                        setType: s.setType
                    )
                    let adjustedReps = coach.adjustedReps(
                        baseReps: s.reps,
                        kind: exercise.kind,
                        setType: s.setType
                    )
                    return WorkoutSet(
                        id: "set_\(nowMs)_\(idx)_\(UUID().uuidString.prefix(4))",
                        weightKg: adjustedWeight,
                        reps: adjustedReps,
                        distanceKm: s.distanceKm,
                        durationSec: s.durationSec,
                        setType: s.setType,
                        completed: false,
                        inclinePercent: exercise.kind == .cardio ? s.inclinePercent : nil
                    )
                }
            } else {
                let progressive = applyHistoryProgression(
                    recent: recent,
                    kind: exercise.kind,
                    nowMs: nowMs,
                    unitPreferences: unitPreferences,
                    locale: locale
                )
                recommendedSets = progressive.sets
                hintText = progressive.hintText
            }

            if (prescription != nil || coachAdjustment != nil), exercise.kind != .cardio {
                let baseCount = max(1, prescription?.sets ?? prev.count)
                let targetCount = coachAdjustment?.adjustedSetCount(
                    baseSets: baseCount,
                    kind: exercise.kind,
                    isMainLift: isMainLift
                ) ?? baseCount
                if recommendedSets.count > targetCount {
                    recommendedSets = Array(recommendedSets.prefix(targetCount))
                } else if recommendedSets.count < targetCount, let templateSet = recommendedSets.last {
                    for idx in recommendedSets.count..<targetCount {
                        recommendedSets.append(
                            WorkoutSet(
                                id: "set_\(nowMs)_\(idx)_\(UUID().uuidString.prefix(4))",
                                weightKg: templateSet.weightKg,
                                reps: templateSet.reps,
                                distanceKm: templateSet.distanceKm,
                                durationSec: templateSet.durationSec,
                                setType: templateSet.setType,
                                completed: false
                            )
                        )
                    }
                }
            }

            return RecommendationResult(sets: recommendedSets, hintText: hintText)
        }

        // No historical sessions -> fall back to prescription / defaults
        let baseCount = max(1, prescription?.sets ?? 1)
        let targetCount = coachAdjustment?.adjustedSetCount(
            baseSets: baseCount,
            kind: exercise.kind,
            isMainLift: isMainLift
        ) ?? baseCount

        switch exercise.kind {
        case .cardio:
            let duration = (prescription?.targetDurationMin ?? (exercise.id == "incline-treadmill-walk" ? 30 : 28)) * 60
            let defaultDist = (prescription?.targetDurationMin != nil || exercise.id == "incline-treadmill-walk") ? 0.0 : 5.0
            let defaultIncline: Double? = exercise.id == "incline-treadmill-walk" ? 10.0 : nil
            return RecommendationResult(
                sets: [
                    WorkoutSet(
                        id: "set_\(nowMs)_0_\(UUID().uuidString.prefix(8))",
                        weightKg: 0,
                        reps: 1,
                        distanceKm: defaultDist,
                        durationSec: duration,
                        completed: false,
                        inclinePercent: defaultIncline
                    )
                ],
                hintText: nil
            )
        case .reps:
            let baseReps = prescription?.defaultRepsValue ?? 10
            let targetReps = coachAdjustment?.adjustedReps(baseReps: baseReps, kind: .reps) ?? baseReps
            let sets = (0..<targetCount).map { idx in
                WorkoutSet(id: "set_\(nowMs)_\(idx)_\(UUID().uuidString.prefix(8))", weightKg: 0, reps: targetReps, completed: false)
            }
            return RecommendationResult(sets: sets, hintText: nil)
        case .strength:
            let baseReps = prescription?.defaultRepsValue ?? 10
            let targetReps = coachAdjustment?.adjustedReps(baseReps: baseReps, kind: .strength) ?? baseReps
            let targetWeight = coachAdjustment?.adjustedWeightKg(baseWeightKg: 20, kind: .strength) ?? 20
            let sets = (0..<targetCount).map { idx in
                WorkoutSet(id: "set_\(nowMs)_\(idx)_\(UUID().uuidString.prefix(8))", weightKg: targetWeight, reps: targetReps, completed: false)
            }
            return RecommendationResult(sets: sets, hintText: nil)
        }
    }

    private static func applyHistoryProgression(
        recent: [[WorkoutSet]],
        kind: ExerciseKind,
        nowMs: Int,
        unitPreferences: UnitPreferences,
        locale: Locale
    ) -> RecommendationResult {
        let prev = recent[0]
        var nextSets = prev.enumerated().map { idx, s in
            WorkoutSet(
                id: "set_\(nowMs)_\(idx)_\(UUID().uuidString.prefix(4))",
                weightKg: s.weightKg,
                reps: s.reps,
                distanceKm: s.distanceKm,
                durationSec: s.durationSec,
                setType: s.setType,
                completed: false,
                inclinePercent: kind == .cardio ? s.inclinePercent : nil
            )
        }

        let prevWorking = prev.filter { $0.setType != .warmup }
        guard !prevWorking.isEmpty else {
            return RecommendationResult(sets: nextSets, hintText: nil)
        }

        switch kind {
        case .strength:
            let rpes = prevWorking.compactMap(\.rpe)
            let avgRPE: Double? = rpes.isEmpty ? nil : (rpes.reduce(0, +) / Double(rpes.count))
            let maxRPE = rpes.max()
            let hadFailure = prevWorking.contains { $0.setType == .failure }
            let repValues = prevWorking.map(\.reps)
            let repSpread = (repValues.max() ?? 0) - (repValues.min() ?? 0)

            let consistentTwoSessions: Bool = {
                guard recent.count >= 2 else { return false }
                let prev2Working = recent[1].filter { $0.setType != .warmup }
                guard !prev2Working.isEmpty else { return false }
                let prevMaxWeight = prevWorking.map(\.weightKg).max() ?? 0
                let prev2MaxWeight = prev2Working.map(\.weightKg).max() ?? 0
                let prevMinReps = repValues.min() ?? 0
                let prev2MinReps = prev2Working.map(\.reps).min() ?? 0
                return prevMaxWeight >= prev2MaxWeight
                    && prevMinReps >= prev2MinReps
                    && repSpread <= 1
                    && (maxRPE ?? 0) < 9.0
                    && !hadFailure
            }()

            if (maxRPE ?? 0) >= 9.5 || hadFailure || repSpread >= 3 {
                return RecommendationResult(
                    sets: nextSets,
                    hintText: L10n.string("Matched last session to consolidate", locale: locale)
                )
            }

            if (avgRPE != nil && avgRPE! <= 7.5) || consistentTwoSessions {
                var displayDeltaLabel: String?
                var lastParentWeightKg: Double?
                for i in nextSets.indices {
                    let st = nextSets[i].setType ?? .normal
                    if st == .warmup {
                        continue
                    } else if st == .drop, let parentW = lastParentWeightKg {
                        nextSets[i].weightKg = roundWeightKg(max(0, parentW * 0.80), weightUnit: unitPreferences.weight)
                    } else if nextSets[i].weightKg > 0 {
                        let baseW = nextSets[i].weightKg
                        let inc = weightIncrementKg(for: baseW, weightUnit: unitPreferences.weight)
                        let bumped = roundWeightKg(baseW + inc, weightUnit: unitPreferences.weight)
                        if displayDeltaLabel == nil && bumped > baseW {
                            let dVal = UnitConverter.displayWeight(bumped - baseW, unit: unitPreferences.weight)
                            displayDeltaLabel = UnitConverter.formatNumber(dVal)
                        }
                        nextSets[i].weightKg = bumped
                        lastParentWeightKg = bumped
                    }
                }
                let hint: String? = displayDeltaLabel.map {
                    L10n.format("+%@ %@ from last session", locale: locale, $0, unitPreferences.weight.rawValue)
                }
                return RecommendationResult(sets: nextSets, hintText: hint)
            }

            if (avgRPE != nil && avgRPE! <= 8.5) || (avgRPE == nil && prevWorking.count >= 2 && repSpread == 0) {
                for i in nextSets.indices where nextSets[i].setType != .warmup {
                    nextSets[i].reps = min(DomainBounds.maxReps, nextSets[i].reps + 1)
                }
                return RecommendationResult(
                    sets: nextSets,
                    hintText: L10n.string("+1 rep from last session", locale: locale)
                )
            }

            return RecommendationResult(sets: nextSets, hintText: nil)

        case .reps:
            let rpes = prevWorking.compactMap(\.rpe)
            let avgRPE: Double? = rpes.isEmpty ? nil : (rpes.reduce(0, +) / Double(rpes.count))
            let maxRPE = rpes.max()

            if (maxRPE ?? 0) >= 9.5 {
                return RecommendationResult(
                    sets: nextSets,
                    hintText: L10n.string("Matched last session to consolidate", locale: locale)
                )
            }
            if (avgRPE ?? 8.0) <= 8.0 {
                for i in nextSets.indices where nextSets[i].setType != .warmup {
                    nextSets[i].reps = min(DomainBounds.maxReps, nextSets[i].reps + 1)
                }
                return RecommendationResult(
                    sets: nextSets,
                    hintText: L10n.string("+1 rep from last session", locale: locale)
                )
            }
            return RecommendationResult(sets: nextSets, hintText: nil)

        case .cardio:
            guard let first = prev.first, let rpe = first.rpe, rpe <= 7.5 else {
                return RecommendationResult(sets: nextSets, hintText: nil)
            }
            if let distKm = first.distanceKm, distKm > 0 {
                let displayDist = UnitConverter.displayDistance(distKm, unit: unitPreferences.distance)
                let bumpedDisplay = ((displayDist * 1.05) * 10.0).rounded() / 10.0
                let canonical = UnitConverter.canonicalDistance(max(displayDist + 0.1, bumpedDisplay), unit: unitPreferences.distance)
                    .clamped(to: 0...DomainBounds.maxDistanceKm)
                nextSets[0].distanceKm = canonical
                return RecommendationResult(
                    sets: nextSets,
                    hintText: L10n.string("+5% distance from last session", locale: locale)
                )
            }
            if let dur = first.durationSec, dur > 0 {
                nextSets[0].durationSec = min(DomainBounds.maxDurationSec, dur + 120)
                return RecommendationResult(
                    sets: nextSets,
                    hintText: L10n.string("+2 min from last session", locale: locale)
                )
            }
            return RecommendationResult(sets: nextSets, hintText: nil)
        }
    }

    // MARK: - Layer B: Live Intra-Session Adaptation

    public static func adaptRemainingSets(
        in sets: [WorkoutSet],
        afterCompletedIndex completedIndex: Int,
        kind: ExerciseKind,
        historicalSets: [WorkoutSet],
        manuallyEditedSetIDs: Set<String>,
        unitPreferences: UnitPreferences = .default,
        locale: Locale = AppLocalization.currentLocale
    ) -> RecommendationResult {
        guard sets.indices.contains(completedIndex) else {
            return RecommendationResult(sets: sets, hintText: nil)
        }
        let anchor = sets[completedIndex]
        guard anchor.completed, anchor.setType != .warmup else {
            return RecommendationResult(sets: sets, hintText: nil)
        }

        var nextSets = sets
        var didModifyAny = false

        for j in (completedIndex + 1)..<nextSets.count {
            if nextSets[j].completed || manuallyEditedSetIDs.contains(nextSets[j].id) || nextSets[j].setType == .warmup {
                continue
            }

            switch kind {
            case .strength:
                if nextSets[j].setType == .drop {
                    let dropWeight = roundWeightKg(max(0, anchor.weightKg * 0.80), weightUnit: unitPreferences.weight)
                    let dropReps = min(DomainBounds.maxReps, max(1, anchor.reps + 2))
                    if abs(nextSets[j].weightKg - dropWeight) > 0.01 || nextSets[j].reps != dropReps {
                        nextSets[j].weightKg = dropWeight
                        nextSets[j].reps = dropReps
                        didModifyAny = true
                    }
                } else {
                    var histDeltaKg = 0.0
                    if historicalSets.indices.contains(completedIndex),
                       historicalSets.indices.contains(j),
                       historicalSets[completedIndex].setType != .warmup,
                       historicalSets[j].setType != .warmup {
                        let rawDelta = historicalSets[j].weightKg - historicalSets[completedIndex].weightKg
                        if abs(rawDelta) >= 0.5 {
                            histDeltaKg = rawDelta
                        }
                    }

                    var targetWeight = max(0, anchor.weightKg + histDeltaKg)
                    var targetReps = max(1, anchor.reps)

                    if anchor.setType == .failure || (anchor.rpe ?? 0) >= 9.5 {
                        if (anchor.rpe ?? 0) >= 10.0 && targetWeight >= 40 {
                            targetWeight = roundWeightKg(targetWeight * 0.95, weightUnit: unitPreferences.weight)
                        } else {
                            targetReps = max(1, targetReps - 1)
                        }
                    } else if let rpe = anchor.rpe, rpe <= 6.5 {
                        let inc = weightIncrementKg(for: max(1, targetWeight), weightUnit: unitPreferences.weight)
                        targetWeight = roundWeightKg(targetWeight + inc, weightUnit: unitPreferences.weight)
                    }

                    targetWeight = targetWeight.clamped(to: 0...DomainBounds.maxWeightKg)
                    if abs(nextSets[j].weightKg - targetWeight) > 0.01 || nextSets[j].reps != targetReps {
                        nextSets[j].weightKg = targetWeight
                        nextSets[j].reps = targetReps
                        didModifyAny = true
                    }
                }

            case .reps:
                var targetReps = max(1, anchor.reps)
                if anchor.setType == .failure || (anchor.rpe ?? 0) >= 9.5 {
                    targetReps = max(1, targetReps - 1)
                } else if let rpe = anchor.rpe, rpe <= 6.5 {
                    targetReps = min(DomainBounds.maxReps, targetReps + 1)
                }
                if nextSets[j].reps != targetReps {
                    nextSets[j].reps = targetReps
                    didModifyAny = true
                }

            case .cardio:
                if nextSets[j].distanceKm != anchor.distanceKm
                    || nextSets[j].durationSec != anchor.durationSec
                    || nextSets[j].inclinePercent != anchor.inclinePercent {
                    nextSets[j].distanceKm = anchor.distanceKm
                    nextSets[j].durationSec = anchor.durationSec
                    nextSets[j].inclinePercent = anchor.inclinePercent
                    didModifyAny = true
                }
            }
        }

        guard didModifyAny else {
            return RecommendationResult(sets: sets, hintText: nil)
        }

        let workingNumber = max(1, sets[...completedIndex].filter { $0.setType != .warmup }.count)
        let hint: String
        if let rpe = anchor.rpe {
            hint = L10n.format("Adapted from Set %lld (RPE %@)", locale: locale, workingNumber, UnitConverter.formatNumber(rpe))
        } else {
            hint = L10n.format("Adapted from Set %lld", locale: locale, workingNumber)
        }
        return RecommendationResult(sets: nextSets, hintText: hint)
    }
}
