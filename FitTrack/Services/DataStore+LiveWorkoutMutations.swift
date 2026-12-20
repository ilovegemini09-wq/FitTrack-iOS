import Foundation

extension DataStore {
    // MARK: - Unified Set Completion, Telemetry & Live Coach Mutations

    public func setWorkoutSetCompleted(
        exerciseLogId: String,
        setId: String,
        completed: Bool,
        now: Date = Date()
    ) {
        guard var draft = activeDraft,
              let ei = draft.exercises.firstIndex(where: { $0.id == exerciseLogId }),
              let si = draft.exercises[ei].sets.firstIndex(where: { $0.id == setId }) else {
            return
        }

        let wasCompleted = draft.exercises[ei].sets[si].completed
        draft.exercises[ei].sets[si].completed = completed

        let def = appData.exercises.first(where: { $0.id == draft.exercises[ei].exerciseId })
        let kind = def?.kind ?? .strength
        let targetSet = draft.exercises[ei].sets[si]

        if completed && !wasCompleted {
            if LiveWorkoutCoachEngine.isWorkingSet(targetSet, kind: kind) {
                let effectiveExpiredAt: Date?
                if let end = draft.restEndDate, end <= now {
                    effectiveExpiredAt = end
                } else {
                    effectiveExpiredAt = draft.lastRestExpiredAt
                }

                if let expiredAt = effectiveExpiredAt,
                   now.timeIntervalSince(expiredAt) >= LiveWorkoutCoachEngine.restOverrunThresholdSec {
                    draft.restOverrunCount += 1
                    draft.easyPaceCount = 0
                } else if let rpe = targetSet.rpe, rpe <= 6.5 {
                    let targetRest = Double(max(60, draft.exercises[ei].restSec ?? 90))
                    let finishedBeforeExpiry = (draft.restEndDate.map { now <= $0 } ?? false)
                    let finishedNearExpiry = (effectiveExpiredAt.map { now.timeIntervalSince($0) <= 15 } ?? false)
                    let quickFromLastSet = (draft.restEndDate == nil && effectiveExpiredAt == nil)
                        && (draft.lastSetCompletedAt.map { now.timeIntervalSince($0) <= targetRest } ?? true)
                    draft.easyPaceCount = (finishedBeforeExpiry || finishedNearExpiry || quickFromLastSet)
                        ? (draft.easyPaceCount + 1)
                        : 0
                } else {
                    draft.easyPaceCount = 0
                }

                let isHighEffort = (targetSet.setType == .failure) || ((targetSet.rpe ?? 0) >= 9.5)
                let effortKey = "\(exerciseLogId)::\(targetSet.id)"
                if isHighEffort,
                   !draft.countedHighEffortSetIDs.contains(effortKey),
                   LiveWorkoutCoachEngine.isFirstHalfOfSession(draft: draft, exercises: appData.exercises) {
                    draft.highEffortEarlyCount += 1
                    draft.countedHighEffortSetIDs.append(effortKey)
                }

                draft.lastSetCompletedAt = now
                draft.lastRestExpiredAt = nil
            }

            let historicalSets = AnalyticsEngine.getLastExerciseSets(
                workouts: appData.workouts,
                exerciseId: draft.exercises[ei].exerciseId
            )
            let adapted = SetRecommendationEngine.adaptRemainingSets(
                in: draft.exercises[ei].sets,
                afterCompletedIndex: si,
                kind: kind,
                historicalSets: historicalSets,
                manuallyEditedSetIDs: Set(draft.manuallyEditedSetIDs),
                unitPreferences: unitPreferences,
                locale: resolvedLocale
            )
            draft.exercises[ei].sets = adapted.sets
            if let hint = adapted.hintText {
                draft.recommendationHintsByExerciseID[exerciseLogId] = hint
            }

            let updatedLog = draft.exercises[ei]
            activeDraft = draft

            audioManager.impactLight()
            audioManager.play(.setComplete)

            if let rest = updatedLog.restSec,
               rest > 0,
               SetGrouping.shouldAutoStartRest(in: updatedLog.sets, completedIndex: si) {
                let exerciseTitle = def.map { ExerciseLocalization.localizedName(for: $0, locale: resolvedLocale) }
                restTimer.start(seconds: rest, exerciseName: exerciseTitle)
            } else {
                syncLiveActivity(now: now)
            }
        } else {
            if !completed && wasCompleted {
                let effortKey = "\(exerciseLogId)::\(targetSet.id)"
                if let idx = draft.countedHighEffortSetIDs.firstIndex(of: effortKey) {
                    draft.countedHighEffortSetIDs.remove(at: idx)
                    draft.highEffortEarlyCount = max(0, draft.highEffortEarlyCount - 1)
                }
            }
            activeDraft = draft
        }
    }

    public func updateWorkoutSet(
        exerciseLogId: String,
        setId: String,
        updatedSet: WorkoutSet,
        now: Date = Date()
    ) {
        guard var draft = activeDraft,
              let ei = draft.exercises.firstIndex(where: { $0.id == exerciseLogId }),
              let si = draft.exercises[ei].sets.firstIndex(where: { $0.id == setId }) else {
            return
        }

        let prevSet = draft.exercises[ei].sets[si]
        var nextSet = updatedSet
        let def = appData.exercises.first(where: { $0.id == draft.exercises[ei].exerciseId })
        if CardioMetricsEngine.supportsTreadmillMetrics(for: def) {
            let custom = hasCustomHeightAndWeight()
            nextSet.estimatedSteps = CardioMetricsEngine.estimateSet(
                nextSet,
                exercise: def,
                explicitGait: draft.exercises[ei].cardioGait,
                biometrics: resolvedBiometrics(asOf: now),
                hasCustomHeight: custom.hasHeight,
                hasCustomWeight: custom.hasWeight
            )?.steps
        } else {
            nextSet.estimatedSteps = nil
        }
        draft.exercises[ei].sets[si] = nextSet

        let valueChanged = abs(nextSet.weightKg - prevSet.weightKg) > 0.001
            || nextSet.reps != prevSet.reps
            || nextSet.distanceKm != prevSet.distanceKm
            || nextSet.durationSec != prevSet.durationSec
            || nextSet.inclinePercent != prevSet.inclinePercent
        if !nextSet.completed && valueChanged && !draft.manuallyEditedSetIDs.contains(setId) {
            draft.manuallyEditedSetIDs.append(setId)
        }

        if nextSet.completed {
            let kind = def?.kind ?? .strength
            if nextSet.rpe != prevSet.rpe {
                let historicalSets = AnalyticsEngine.getLastExerciseSets(
                    workouts: appData.workouts,
                    exerciseId: draft.exercises[ei].exerciseId
                )
                let adapted = SetRecommendationEngine.adaptRemainingSets(
                    in: draft.exercises[ei].sets,
                    afterCompletedIndex: si,
                    kind: kind,
                    historicalSets: historicalSets,
                    manuallyEditedSetIDs: Set(draft.manuallyEditedSetIDs),
                    unitPreferences: unitPreferences,
                    locale: resolvedLocale
                )
                draft.exercises[ei].sets = adapted.sets
                if let hint = adapted.hintText {
                    draft.recommendationHintsByExerciseID[exerciseLogId] = hint
                }
            }
            if LiveWorkoutCoachEngine.isWorkingSet(nextSet, kind: kind) {
                let isHighEffort = (nextSet.setType == .failure) || ((nextSet.rpe ?? 0) >= 9.5)
                let effortKey = "\(exerciseLogId)::\(nextSet.id)"
                if isHighEffort,
                   !draft.countedHighEffortSetIDs.contains(effortKey),
                   LiveWorkoutCoachEngine.isFirstHalfOfSession(draft: draft, exercises: appData.exercises) {
                    draft.highEffortEarlyCount += 1
                    draft.countedHighEffortSetIDs.append(effortKey)
                } else if !isHighEffort, let idx = draft.countedHighEffortSetIDs.firstIndex(of: effortKey) {
                    draft.countedHighEffortSetIDs.remove(at: idx)
                    draft.highEffortEarlyCount = max(0, draft.highEffortEarlyCount - 1)
                }

                if let newRPE = nextSet.rpe, newRPE <= 6.5, (prevSet.rpe == nil || (prevSet.rpe ?? 0) > 6.5) {
                    draft.easyPaceCount += 1
                } else if let newRPE = nextSet.rpe, newRPE > 6.5, (prevSet.rpe ?? 0) <= 6.5 {
                    draft.easyPaceCount = 0
                }
            }
        }

        let prevEnd = draft.restEndDate
        applyRestTimerMetadata(to: &draft, previousEndDate: prevEnd, now: now)
        activeDraft = draft
    }

    public func dismissLiveCoachPrompt(_ promptID: LiveCoachPromptID) {
        guard var draft = activeDraft else { return }
        if !draft.dismissedCoachPromptIDs.contains(promptID.rawValue) {
            draft.dismissedCoachPromptIDs.append(promptID.rawValue)
            activeDraft = draft
        }
    }

    @discardableResult
    public func applyLiveCoachAction(
        _ action: LiveCoachAction,
        for promptID: LiveCoachPromptID
    ) -> LiveCoachActionOutcome? {
        guard var draft = activeDraft else { return nil }
        let previousExercises = draft.exercises
        let previousKind = draft.midWorkoutAdjustmentKind

        if !draft.dismissedCoachPromptIDs.contains(promptID.rawValue) {
            draft.dismissedCoachPromptIDs.append(promptID.rawValue)
        }

        if action.isDismissOnly {
            activeDraft = draft
            return nil
        }

        let kindMap = Dictionary(uniqueKeysWithValues: appData.exercises.map { ($0.id, $0.kind) })
        var affectedCount = 0
        var summaryText = ""
        var adjustedLiveTimer = false

        switch action {
        case .lightenRemaining:
            let adjuster = CoachAdjustmentProfile(weightScale: 0.90)
            for ei in draft.exercises.indices {
                let kind = kindMap[draft.exercises[ei].exerciseId] ?? .strength
                guard kind == .strength else { continue }
                for si in draft.exercises[ei].sets.indices {
                    let s = draft.exercises[ei].sets[si]
                    guard !s.completed, s.setType != .warmup, s.weightKg > 0 else { continue }
                    let nextWeight = adjuster.adjustedWeightKg(
                        baseWeightKg: s.weightKg,
                        kind: .strength,
                        setType: s.setType
                    )
                    draft.exercises[ei].sets[si].weightKg = nextWeight
                    affectedCount += 1
                }
            }
            draft.midWorkoutAdjustmentKind = .easedOff
            summaryText = L10n.format("Lightened %lld remaining sets (-10%%)", locale: resolvedLocale, affectedCount)

        case .trimRemainingSets:
            for ei in draft.exercises.indices {
                let kind = kindMap[draft.exercises[ei].exerciseId] ?? .strength
                guard kind != .cardio else { continue }
                let workingCount = draft.exercises[ei].sets.filter { $0.setType != .warmup }.count
                guard workingCount > 1 else { continue }
                if let removeIdx = draft.exercises[ei].sets.lastIndex(where: { !$0.completed && $0.setType != .warmup }) {
                    draft.exercises[ei].sets.remove(at: removeIdx)
                    affectedCount += 1
                }
            }
            draft.midWorkoutAdjustmentKind = .easedOff
            summaryText = L10n.format("Trimmed %lld remaining sets", locale: resolvedLocale, affectedCount)

        case .dropLastAccessory:
            let defMap = Dictionary(uniqueKeysWithValues: appData.exercises.map { ($0.id, $0) })
            let mainCount = draft.exercises.filter {
                (draft.exercisePhasesByLogID[$0.id] ?? .main) == .main
                    && !(defMap[$0.exerciseId]?.isMobilityOrWarmup ?? false)
            }.count
            if mainCount > 1,
               let dropIdx = draft.exercises.lastIndex(where: { log in
                   (draft.exercisePhasesByLogID[log.id] ?? .main) == .main
                       && !(defMap[log.exerciseId]?.isMobilityOrWarmup ?? false)
                       && !log.sets.contains(where: \.completed)
               }) {
                draft.exercises.remove(at: dropIdx)
                affectedCount = 1
                draft.midWorkoutAdjustmentKind = .easedOff
                summaryText = L10n.string("Dropped last accessory exercise", locale: resolvedLocale)
            }

        case .addRestToday:
            for ei in draft.exercises.indices {
                let kind = kindMap[draft.exercises[ei].exerciseId] ?? .strength
                guard kind != .cardio else { continue }
                guard draft.exercises[ei].sets.contains(where: { !$0.completed }) else { continue }
                let baseRest = draft.exercises[ei].restSec ?? 90
                guard baseRest > 0 else { continue }
                let nextRest = min(240, max(30, baseRest + 30))
                if nextRest != baseRest {
                    draft.exercises[ei].restSec = nextRest
                    affectedCount += 1
                }
            }
            if restTimer.isActive {
                restTimer.adjust(by: 30)
                adjustedLiveTimer = true
            }
            draft.midWorkoutAdjustmentKind = .easedOff
            summaryText = L10n.string("Added +30s rest for remaining exercises", locale: resolvedLocale)

        case .trimToCurrentPlusOne:
            let kept = LiveWorkoutCoachEngine.trimKeptExercises(from: draft.exercises)
            affectedCount = max(0, previousExercises.count - kept.count)
            draft.exercises = kept
            draft.midWorkoutAdjustmentKind = .easedOff
            summaryText = L10n.format("Trimmed %lld trailing exercises", locale: resolvedLocale, affectedCount)

        case .bumpRemainingWeights:
            let adjuster = CoachAdjustmentProfile(weightScale: 1.05)
            for ei in draft.exercises.indices {
                let kind = kindMap[draft.exercises[ei].exerciseId] ?? .strength
                guard kind == .strength else { continue }
                for si in draft.exercises[ei].sets.indices {
                    let s = draft.exercises[ei].sets[si]
                    guard !s.completed, s.setType != .warmup, s.weightKg > 0 else { continue }
                    let nextWeight = adjuster.adjustedWeightKg(
                        baseWeightKg: s.weightKg,
                        kind: .strength,
                        setType: s.setType
                    )
                    draft.exercises[ei].sets[si].weightKg = nextWeight
                    affectedCount += 1
                }
            }
            draft.midWorkoutAdjustmentKind = .pushedHarder
            summaryText = L10n.format("Bumped %lld remaining sets (+5%%)", locale: resolvedLocale, affectedCount)

        case .dismissGood, .dismissKeepAsIs, .dismissKeepGoing, .dismissKeepPlan:
            break
        }

        let prevEnd = draft.restEndDate
        applyRestTimerMetadata(to: &draft, previousEndDate: prevEnd, now: Date())
        activeDraft = draft

        return LiveCoachActionOutcome(
            promptID: promptID,
            action: action,
            affectedCount: affectedCount,
            summaryText: summaryText,
            canUndo: affectedCount > 0 || action == .addRestToday,
            adjustedLiveRestTimer: adjustedLiveTimer,
            previousExercises: previousExercises,
            previousAdjustmentKind: previousKind
        )
    }

    public func undoLiveCoachAction(_ outcome: LiveCoachActionOutcome) {
        guard var draft = activeDraft else { return }

        // Preserve any sets that were completed after the action ran
        var newlyCompletedByKey: [String: WorkoutSet] = [:]
        for ex in draft.exercises {
            for s in ex.sets where s.completed {
                newlyCompletedByKey["\(ex.id)::\(s.id)"] = s
            }
        }

        var restored = outcome.previousExercises
        for ei in restored.indices {
            for si in restored[ei].sets.indices {
                let key = "\(restored[ei].id)::\(restored[ei].sets[si].id)"
                if let latestCompleted = newlyCompletedByKey[key] {
                    restored[ei].sets[si] = latestCompleted
                }
            }
        }

        draft.exercises = restored
        draft.midWorkoutAdjustmentKind = outcome.previousAdjustmentKind

        if outcome.action == .addRestToday && outcome.adjustedLiveRestTimer && restTimer.isActive {
            restTimer.adjust(by: -30)
        }

        let prevEnd = draft.restEndDate
        applyRestTimerMetadata(to: &draft, previousEndDate: prevEnd, now: Date())
        activeDraft = draft
    }

    public func finishActiveWorkout() -> Bool {
        guard let draft = activeDraft else { return false }
        let exMap = Dictionary(uniqueKeysWithValues: appData.exercises.map { ($0.id, $0) })
        let biometrics = resolvedBiometrics()
        let custom = hasCustomHeightAndWeight()

        let cleaned = draft.exercises.compactMap { ex -> WorkoutExerciseLog? in
            let completedSets = ex.sets.filter(\.completed)
            guard !completedSets.isEmpty else { return nil }
            var copy = ex
            let def = exMap[ex.exerciseId]
            if CardioMetricsEngine.supportsTreadmillMetrics(for: def) {
                copy.sets = completedSets.map { s in
                    var sc = s
                    sc.estimatedSteps = CardioMetricsEngine.estimateSet(
                        sc,
                        exercise: def,
                        explicitGait: ex.cardioGait,
                        biometrics: biometrics,
                        hasCustomHeight: custom.hasHeight,
                        hasCustomWeight: custom.hasWeight
                    )?.steps
                    return sc
                }
            } else {
                copy.sets = completedSets
            }
            return copy
        }
        guard !cleaned.isEmpty else { return false }

        let now = Date()
        let elapsed = max(60, Int(now.timeIntervalSince(draft.startedAt)))
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let session = WorkoutSession(
            id: "wk_\(Int(now.timeIntervalSince1970 * 1000))",
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? L10n.string("Workout Session") : draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            date: DateKey.format(now),
            startedAt: iso.string(from: draft.startedAt),
            durationSec: elapsed,
            exercises: cleaned
        )

        saveWorkout(session)
        if let draftProgramId = draft.programId,
           let draftDayId = draft.programDayId,
           activeProgramState?.programId == draftProgramId {
            markActiveProgramDayCompleted(draftDayId)
        }

        completedCelebrationContext = CompletedWorkoutContext(
            sessionId: session.id,
            programId: draft.programId,
            programDayId: draft.programDayId,
            midWorkoutAdjustmentKind: draft.midWorkoutAdjustmentKind
        )
        activeDraft = nil
        restTimer.clear()
        audioManager.notifySuccess()
        audioManager.play(.workoutComplete)
        completedCelebrationSession = session

        Task { [weak self] in
            guard let self else { return }
            _ = await self.healthKit.refreshWorkoutMetrics(for: session)
        }
        return true
    }

    public func discardActiveWorkout() {
        activeDraft = nil
        restTimer.clear()
    }

    public func saveRoutine(_ routine: RoutineTemplate) {
        var next = routines
        if let idx = next.firstIndex(where: { $0.id == routine.id }) {
            next[idx] = routine
        } else {
            next.append(routine)
        }
        routines = next
        persistence.saveRoutines(next)
    }

    public func deleteRoutine(id: String) {
        let filtered = routines.filter { $0.id != id }
        let next = filtered.isEmpty ? RoutineTemplate.defaults : filtered
        routines = next
        persistence.saveRoutines(next)
    }
}
