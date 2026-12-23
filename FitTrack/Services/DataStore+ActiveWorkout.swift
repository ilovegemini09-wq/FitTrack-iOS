import Foundation

extension DataStore {
    // MARK: - Active Workout Draft & Routines

    public func startEmptyWorkout() {
        restTimer.clear()
        audioManager.configureAudioSession()
        activeDraft = ActiveWorkoutDraft(title: L10n.string("Quick Workout"), startedAt: Date(), exercises: [])
    }

    public func startRoutine(
        title: String,
        exerciseIDs: [String],
        prescriptions: [ProgramExercisePrescription]? = nil,
        programId: String? = nil,
        programDayId: String? = nil,
        routineId: String? = nil,
        estimatedMinutes: Int? = nil
    ) {
        restTimer.clear()
        audioManager.configureAudioSession()
        ensureDefaultExercisesAvailable(for: exerciseIDs)

        var workingExerciseIDs = exerciseIDs
        var workingPrescriptions = prescriptions
        var initialSwapOriginsByIndex: [Int: String] = [:]
        var startSwappedPairs: [InjurySwappedPair] = []
        var startGentleCount = 0

        if injuryProfile.isActive {
            let equipment = activeProgramState?.appliedSurvey?.equipment ?? lastOnboardingSurvey?.equipment ?? .fullGym
            var catalogMap = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })
            for ex in appData.exercises {
                catalogMap[ex.id] = ex
            }
            var usedIDs = Set(workingExerciseIDs)
            var adaptedIDs = workingExerciseIDs
            var adaptedPrescriptions = workingPrescriptions

            for idx in adaptedIDs.indices {
                let exID = adaptedIDs[idx]
                guard let def = catalogMap[exID], !def.isMobilityOrWarmup else { continue }
                let assessment = InjurySafetyEngine.assess(def, against: injuryProfile)
                guard assessment.riskLevel != .safe else { continue }

                if injuryProfile.sensitivityMode == .avoidAggravating {
                    guard assessment.riskLevel == .avoid else { continue }
                    if let replacement = InjurySafetyEngine.findSafeReplacement(
                        for: def,
                        profile: injuryProfile,
                        equipment: equipment,
                        usedIDs: usedIDs,
                        catalog: appData.exercises
                    ) {
                        ensureDefaultExercisesAvailable(for: [replacement.id])
                        usedIDs.remove(exID)
                        usedIDs.insert(replacement.id)
                        adaptedIDs[idx] = replacement.id
                        initialSwapOriginsByIndex[idx] = exID
                        if adaptedPrescriptions?.indices.contains(idx) == true,
                           let oldRx = adaptedPrescriptions?[idx] {
                            adaptedPrescriptions?[idx] = swappedPrescription(oldRx, to: replacement, dayId: programDayId ?? routineId ?? "session", index: idx)
                        }
                        startSwappedPairs.append(
                            InjurySwappedPair(
                                fromExerciseId: def.id,
                                fromName: ExerciseLocalization.localizedName(for: def, locale: resolvedLocale),
                                toExerciseId: replacement.id,
                                toName: ExerciseLocalization.localizedName(for: replacement, locale: resolvedLocale)
                            )
                        )
                    }
                } else {
                    if adaptedPrescriptions?.indices.contains(idx) == true {
                        if def.kind != .cardio {
                            adaptedPrescriptions?[idx].sets = max(2, (adaptedPrescriptions?[idx].sets ?? 3) - 1)
                        }
                        adaptedPrescriptions?[idx].targetRPE = min(adaptedPrescriptions?[idx].targetRPE ?? 7.5, 7.5)
                        adaptedPrescriptions?[idx].noteKey = "Gentle load: control tempo & stay pain-free"
                    }
                    startGentleCount += 1
                }
            }

            workingExerciseIDs = adaptedIDs
            workingPrescriptions = adaptedPrescriptions
        }

        let exMap = Dictionary(uniqueKeysWithValues: appData.exercises.map { ($0.id, $0) })
        let prescriptionByID: [String: ProgramExercisePrescription] = Dictionary(
            (workingPrescriptions ?? []).map { ($0.exerciseId, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let nowMs = Int(Date().timeIntervalSince1970 * 1000)
        let coachAdjustment = resolvedCoachAdjustment(programId: programId, programDayId: programDayId)
        var strengthRank = 0

        var hintsByExerciseID: [String: String] = [:]
        var phasesByLogID: [String: WorkoutPhase] = [:]
        var holdSecByLogID: [String: Int] = [:]
        var swapOriginByLogID: [String: String] = [:]

        let logs: [WorkoutExerciseLog] = workingExerciseIDs.enumerated().compactMap { idx, exID in
            guard let def = exMap[exID] else { return nil }
            let prescription = (workingPrescriptions?.indices.contains(idx) == true && workingPrescriptions?[idx].exerciseId == exID)
                ? workingPrescriptions?[idx]
                : prescriptionByID[exID]
            let resolvedPhase: WorkoutPhase = prescription?.phase
                ?? (def.resolvedRole == .warmup ? .warmup : (def.resolvedRole == .stretch ? .cooldown : .main))
            let isMobility = resolvedPhase != .main || def.isMobilityOrWarmup

            let isMainLift = (!isMobility && def.kind == .strength && strengthRank < 2)
            if !isMobility && def.kind == .strength {
                strengthRank += 1
            }

            let baseRest = isMobility ? 0 : (prescription?.restSec ?? (def.kind == .cardio ? 0 : 90))
            let restSec = isMobility ? 0 : (coachAdjustment?.adjustedRestSec(baseRestSec: baseRest, kind: def.kind) ?? baseRest)
            let isGentleFallback = injuryProfile.isActive
                && injuryProfile.sensitivityMode == .gentleLoad
                && !isMobility
                && InjurySafetyEngine.assess(def, against: injuryProfile).riskLevel != .safe
            let note = prescription?.workoutLogNote(locale: resolvedLocale)
                ?? (isGentleFallback ? L10n.string("Gentle load: control tempo & stay pain-free", locale: resolvedLocale) : nil)
            let isTreadmill = CardioMetricsEngine.defaultsToOffBodyTreadmill(for: def)
            let logId = "we_\(nowMs)_\(idx)"

            if let originId = initialSwapOriginsByIndex[idx] {
                swapOriginByLogID[logId] = originId
            }

            if resolvedPhase != .main {
                phasesByLogID[logId] = resolvedPhase
            } else if def.resolvedRole == .warmup {
                phasesByLogID[logId] = .warmup
            } else if def.resolvedRole == .stretch {
                phasesByLogID[logId] = .cooldown
            }
            if let holdSec = prescription?.targetHoldSec, holdSec > 0 {
                holdSecByLogID[logId] = holdSec
            }

            let recommendation = buildPreFilledSetsWithHint(
                for: def,
                prescription: prescription,
                coachAdjustment: isMobility ? nil : coachAdjustment,
                isMainLift: isMainLift
            )
            var preFilledSets = recommendation.sets
            if isGentleFallback && def.kind == .strength {
                for si in preFilledSets.indices where preFilledSets[si].weightKg > 0 {
                    let lightened = max(2.5, ((preFilledSets[si].weightKg * 0.85) / 2.5).rounded() * 2.5)
                    preFilledSets[si].weightKg = lightened
                }
            }
            if !isMobility, let hint = recommendation.hintText, !hint.isEmpty {
                hintsByExerciseID[logId] = hint
            }
            return WorkoutExerciseLog(
                id: logId,
                exerciseId: def.id,
                note: note,
                restSec: restSec,
                sets: preFilledSets,
                countTowardDailySteps: isTreadmill ? true : nil
            )
        }
        let mainLogIDs = logs.filter { (phasesByLogID[$0.id] ?? .main) == .main }.map(\.id)
        let initialCollapsed = mainLogIDs.count > 1 ? Array(mainLogIDs.dropFirst()) : []
        activeDraft = ActiveWorkoutDraft(
            title: title,
            startedAt: Date(),
            exercises: logs,
            programId: programId,
            programDayId: programDayId,
            routineId: routineId,
            estimatedMinutes: estimatedMinutes,
            collapsedExerciseIDs: initialCollapsed,
            recommendationHintsByExerciseID: hintsByExerciseID,
            exercisePhasesByLogID: phasesByLogID,
            targetHoldSecByLogID: holdSecByLogID,
            injurySwapOriginByLogID: swapOriginByLogID
        )
        if !startSwappedPairs.isEmpty || startGentleCount > 0 {
            lastInjuryAdaptationNotice = InjuryAdaptationNotice(
                swappedPairs: startSwappedPairs,
                gentleAdjustedCount: startGentleCount,
                areasLabel: injuryProfile.areasLabel(locale: resolvedLocale)
            )
        } else {
            lastInjuryAdaptationNotice = nil
        }
    }

    public func startRoutine(_ routine: RoutineTemplate) {
        startRoutine(
            title: routine.localizedTitle(locale: resolvedLocale),
            exerciseIDs: routine.ids,
            prescriptions: routine.prescriptions,
            programId: routine.programId,
            programDayId: routine.programDayId,
            routineId: routine.id
        )
    }

    public func startProgramDay(_ day: ProgramDay, program: WorkoutProgram) {
        startRoutine(
            title: day.localizedTitle(locale: resolvedLocale),
            exerciseIDs: day.exerciseIDs,
            prescriptions: day.prescriptions,
            programId: program.id,
            programDayId: day.id,
            estimatedMinutes: day.estimatedMinutes
        )
    }

    private func ensureDefaultExercisesAvailable(for exerciseIDs: [String]) {
        let existingIDs = Set(appData.exercises.map(\.id))
        let missingIDs = exerciseIDs.filter { !existingIDs.contains($0) }
        guard !missingIDs.isEmpty else { return }

        let defaultsByID = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })
        let toRestore = missingIDs.compactMap { defaultsByID[$0] }
        guard !toRestore.isEmpty else { return }

        var deletedIDs = persistence.loadDeletedDefaultExerciseIDs()
        for ex in toRestore {
            deletedIDs.remove(ex.id)
        }
        persistence.saveDeletedDefaultExerciseIDs(deletedIDs)

        commitLocalAppData { data in
            let currentIDs = Set(data.exercises.map(\.id))
            for ex in toRestore where !currentIDs.contains(ex.id) {
                data.exercises.append(ex)
            }
        }
    }

    public func buildPreFilledSetsWithHint(
        for exercise: ExerciseDefinition,
        prescription: ProgramExercisePrescription? = nil,
        coachAdjustment: CoachAdjustmentProfile? = nil,
        isMainLift: Bool = false
    ) -> SetRecommendationEngine.RecommendationResult {
        SetRecommendationEngine.recommendInitialSets(
            for: exercise,
            workouts: appData.workouts,
            prescription: prescription,
            coachAdjustment: coachAdjustment,
            isMainLift: isMainLift,
            unitPreferences: unitPreferences,
            locale: resolvedLocale
        )
    }

    public func buildPreFilledSets(
        for exercise: ExerciseDefinition,
        prescription: ProgramExercisePrescription? = nil,
        coachAdjustment: CoachAdjustmentProfile? = nil,
        isMainLift: Bool = false
    ) -> [WorkoutSet] {
        buildPreFilledSetsWithHint(
            for: exercise,
            prescription: prescription,
            coachAdjustment: coachAdjustment,
            isMainLift: isMainLift
        ).sets
    }

    public func toggleExerciseCollapsed(exerciseLogId: String) {
        updateActiveDraft { draft in
            if let idx = draft.collapsedExerciseIDs.firstIndex(of: exerciseLogId) {
                draft.collapsedExerciseIDs.remove(at: idx)
            } else {
                draft.collapsedExerciseIDs.append(exerciseLogId)
            }
        }
    }

    public func setExerciseCollapsed(exerciseLogId: String, collapsed: Bool) {
        updateActiveDraft { draft in
            if collapsed {
                if !draft.collapsedExerciseIDs.contains(exerciseLogId) {
                    draft.collapsedExerciseIDs.append(exerciseLogId)
                }
            } else {
                draft.collapsedExerciseIDs.removeAll { $0 == exerciseLogId }
            }
        }
    }

    public func autoAdvanceAfterExerciseFinished(exerciseLogId: String) {
        guard let current = activeDraft,
              let currentIdx = current.exercises.firstIndex(where: { $0.id == exerciseLogId }) else {
            return
        }
        let targetEx = current.exercises[currentIdx]
        guard !targetEx.sets.isEmpty, targetEx.sets.allSatisfy(\.completed) else {
            return
        }

        updateActiveDraft { draft in
            if !draft.collapsedExerciseIDs.contains(exerciseLogId) {
                draft.collapsedExerciseIDs.append(exerciseLogId)
            }

            let orderedAfter = Array(draft.exercises.indices.dropFirst(currentIdx + 1)) + Array(draft.exercises.indices.prefix(currentIdx))
            if let nextIdx = orderedAfter.first(where: { idx in
                let ex = draft.exercises[idx]
                return !ex.sets.isEmpty && ex.sets.contains(where: { !$0.completed })
            }) {
                let nextId = draft.exercises[nextIdx].id
                draft.collapsedExerciseIDs.removeAll { $0 == nextId }
            }
        }
    }

    // MARK: - Mobility / Warm-Up / Cool-Down Actions

    public func toggleMobilityExerciseCompleted(logId: String, now: Date = Date()) {
        guard var draft = activeDraft,
              let idx = draft.exercises.firstIndex(where: { $0.id == logId }) else {
            return
        }
        let allDone = !draft.exercises[idx].sets.isEmpty && draft.exercises[idx].sets.allSatisfy(\.completed)
        let targetState = !allDone
        for si in draft.exercises[idx].sets.indices {
            draft.exercises[idx].sets[si].completed = targetState
            if draft.exercises[idx].sets[si].setType == nil {
                draft.exercises[idx].sets[si].setType = .warmup
            }
        }
        activeDraft = draft
        if targetState {
            audioManager.impactLight()
            audioManager.play(.setComplete)
        }
        syncLiveActivity(now: now)
    }

    public func skipMobilityExercise(logId: String) {
        updateActiveDraft { draft in
            draft.exercises.removeAll { $0.id == logId }
            draft.collapsedExerciseIDs.removeAll { $0 == logId }
            draft.exercisePhasesByLogID.removeValue(forKey: logId)
            draft.targetHoldSecByLogID.removeValue(forKey: logId)
            draft.recommendationHintsByExerciseID.removeValue(forKey: logId)
        }
        audioManager.impactLight()
    }

    public func skipWorkoutPhase(_ phase: WorkoutPhase) {
        guard phase != .main else { return }
        updateActiveDraft { draft in
            let removedIDs = Set(
                draft.exercises
                    .filter { log in
                        let logPhase = draft.exercisePhasesByLogID[log.id] ?? .main
                        return logPhase == phase && !log.sets.allSatisfy(\.completed)
                    }
                    .map(\.id)
            )
            guard !removedIDs.isEmpty else { return }
            draft.exercises.removeAll { removedIDs.contains($0.id) }
            draft.collapsedExerciseIDs.removeAll { removedIDs.contains($0) }
            for id in removedIDs {
                draft.exercisePhasesByLogID.removeValue(forKey: id)
                draft.targetHoldSecByLogID.removeValue(forKey: id)
                draft.recommendationHintsByExerciseID.removeValue(forKey: id)
            }
        }
        audioManager.impactLight()
    }

    public func updateActiveDraft(_ mutate: (inout ActiveWorkoutDraft) -> Void) {
        guard var draft = activeDraft else { return }
        let prevEnd = draft.restEndDate
        mutate(&draft)
        applyRestTimerMetadata(to: &draft, previousEndDate: prevEnd, now: Date())
        activeDraft = draft
    }

    // MARK: - Live Injury Adaptation for Active Workout Draft

    public func adaptActiveDraftForInjuryChange(previous: InjuryProfile, next: InjuryProfile) {
        guard activeDraft != nil else { return }

        let equipment = activeProgramState?.appliedSurvey?.equipment ?? lastOnboardingSurvey?.equipment ?? .fullGym
        var exMap = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })
        for ex in appData.exercises {
            exMap[ex.id] = ex
        }

        var swappedPairs: [InjurySwappedPair] = []
        var flaggedStartedNames: [String] = []
        var gentleAdjustedCount = 0
        var restoredCount = 0
        var restoredIDsToEnsure: [String] = []

        updateActiveDraft { draft in
            // 1) If healed, restore all unstarted auto-swapped exercises back to originals
            if !next.isActive {
                for idx in draft.exercises.indices {
                    let logId = draft.exercises[idx].id
                    guard let originalId = draft.injurySwapOriginByLogID[logId],
                          !draft.exercises[idx].sets.contains(where: \.completed),
                          let origDef = exMap[originalId] else {
                        continue
                    }
                    restoredIDsToEnsure.append(origDef.id)
                    draft.exercises[idx].exerciseId = origDef.id
                    draft.exercises[idx].restSec = origDef.kind == .cardio ? 0 : 90
                    draft.exercises[idx].cardioGait = nil
                    draft.exercises[idx].countTowardDailySteps = CardioMetricsEngine.defaultsToOffBodyTreadmill(for: origDef) ? true : nil
                    let rec = buildPreFilledSetsWithHint(for: origDef)
                    draft.exercises[idx].sets = rec.sets
                    if let hint = rec.hintText, !hint.isEmpty {
                        draft.recommendationHintsByExerciseID[logId] = hint
                    } else {
                        draft.recommendationHintsByExerciseID.removeValue(forKey: logId)
                    }
                    recomputeEstimatedSteps(for: &draft.exercises[idx], exercise: origDef)
                    draft.injurySwapOriginByLogID.removeValue(forKey: logId)
                    restoredCount += 1
                }
                draft.injurySwapOriginByLogID.removeAll()
                return
            }

            // 2) Restore any unstarted previously swapped exercise if its original is now safe
            for idx in draft.exercises.indices {
                let logId = draft.exercises[idx].id
                guard let originalId = draft.injurySwapOriginByLogID[logId],
                      !draft.exercises[idx].sets.contains(where: \.completed),
                      let origDef = exMap[originalId],
                      InjurySafetyEngine.assess(origDef, against: next).riskLevel == .safe else {
                    continue
                }
                restoredIDsToEnsure.append(origDef.id)
                draft.exercises[idx].exerciseId = origDef.id
                draft.exercises[idx].restSec = origDef.kind == .cardio ? 0 : 90
                draft.exercises[idx].cardioGait = nil
                draft.exercises[idx].countTowardDailySteps = CardioMetricsEngine.defaultsToOffBodyTreadmill(for: origDef) ? true : nil
                let rec = buildPreFilledSetsWithHint(for: origDef)
                draft.exercises[idx].sets = rec.sets
                if let hint = rec.hintText, !hint.isEmpty {
                    draft.recommendationHintsByExerciseID[logId] = hint
                } else {
                    draft.recommendationHintsByExerciseID.removeValue(forKey: logId)
                }
                recomputeEstimatedSteps(for: &draft.exercises[idx], exercise: origDef)
                draft.injurySwapOriginByLogID.removeValue(forKey: logId)
                restoredCount += 1
            }

            // 3) Evaluate and adapt all exercises against the new injury profile
            var usedIDs = Set(draft.exercises.map(\.exerciseId))
            let gentleNote = L10n.string("Gentle load: control tempo & stay pain-free", locale: resolvedLocale)

            for idx in draft.exercises.indices {
                let log = draft.exercises[idx]
                guard let def = exMap[log.exerciseId] else { continue }
                let assessment = InjurySafetyEngine.assess(def, against: next)
                guard assessment.riskLevel != .safe else { continue }

                let hasCompletedSets = log.sets.contains(where: \.completed)
                let logPhase = draft.exercisePhasesByLogID[log.id] ?? .main

                if next.sensitivityMode == .avoidAggravating {
                    guard assessment.riskLevel == .avoid else { continue }
                    if hasCompletedSets {
                        // Never wipe logged sets on an already-started exercise
                        flaggedStartedNames.append(ExerciseLocalization.localizedName(for: def, locale: resolvedLocale))
                        continue
                    }
                    if logPhase != .main || def.isMobilityOrWarmup {
                        flaggedStartedNames.append(ExerciseLocalization.localizedName(for: def, locale: resolvedLocale))
                        continue
                    }
                    if let replacement = InjurySafetyEngine.findSafeReplacement(
                        for: def,
                        profile: next,
                        equipment: equipment,
                        usedIDs: usedIDs,
                        catalog: appData.exercises
                    ) {
                        restoredIDsToEnsure.append(replacement.id)
                        usedIDs.remove(def.id)
                        usedIDs.insert(replacement.id)

                        let originId = draft.injurySwapOriginByLogID[log.id] ?? def.id
                        draft.injurySwapOriginByLogID[log.id] = originId
                        draft.exercises[idx].exerciseId = replacement.id
                        draft.exercises[idx].restSec = replacement.kind == .cardio ? 0 : (log.restSec == 0 ? 90 : (log.restSec ?? 90))
                        draft.exercises[idx].cardioGait = nil
                        draft.exercises[idx].countTowardDailySteps = CardioMetricsEngine.defaultsToOffBodyTreadmill(for: replacement) ? true : nil

                        let rec = buildPreFilledSetsWithHint(for: replacement)
                        draft.exercises[idx].sets = rec.sets
                        if let hint = rec.hintText, !hint.isEmpty {
                            draft.recommendationHintsByExerciseID[log.id] = hint
                        } else {
                            draft.recommendationHintsByExerciseID.removeValue(forKey: log.id)
                        }
                        recomputeEstimatedSteps(for: &draft.exercises[idx], exercise: replacement)

                        swappedPairs.append(
                            InjurySwappedPair(
                                fromExerciseId: def.id,
                                fromName: ExerciseLocalization.localizedName(for: def, locale: resolvedLocale),
                                toExerciseId: replacement.id,
                                toName: ExerciseLocalization.localizedName(for: replacement, locale: resolvedLocale)
                            )
                        )
                    } else {
                        flaggedStartedNames.append(ExerciseLocalization.localizedName(for: def, locale: resolvedLocale))
                    }
                } else {
                    // Gentle load mode: trim up to 1 uncompleted working set, lighten strength weight by 15%, cap RPE at 7.5
                    if def.kind != .cardio {
                        let workingSets = draft.exercises[idx].sets.filter { $0.setType != .warmup }
                        if workingSets.count > 2,
                           let lastUncompletedIdx = draft.exercises[idx].sets.lastIndex(where: { !$0.completed && $0.setType != .warmup }) {
                            draft.exercises[idx].sets.remove(at: lastUncompletedIdx)
                        }
                        for si in draft.exercises[idx].sets.indices where !draft.exercises[idx].sets[si].completed {
                            if def.kind == .strength && draft.exercises[idx].sets[si].weightKg > 0 {
                                let w = draft.exercises[idx].sets[si].weightKg
                                draft.exercises[idx].sets[si].weightKg = max(2.5, ((w * 0.85) / 2.5).rounded() * 2.5)
                            }
                            if let rpe = draft.exercises[idx].sets[si].rpe, rpe > 7.5 {
                                draft.exercises[idx].sets[si].rpe = 7.5
                            }
                        }
                    }
                    draft.exercises[idx].note = gentleNote
                    gentleAdjustedCount += 1
                }
            }
        }

        if !restoredIDsToEnsure.isEmpty {
            ensureDefaultExercisesAvailable(for: restoredIDsToEnsure)
        }

        let notice = InjuryAdaptationNotice(
            swappedPairs: swappedPairs,
            flaggedStartedNames: flaggedStartedNames,
            gentleAdjustedCount: gentleAdjustedCount,
            restoredCount: restoredCount,
            areasLabel: next.isActive ? next.areasLabel(locale: resolvedLocale) : previous.areasLabel(locale: resolvedLocale)
        )
        lastInjuryAdaptationNotice = notice.hasContent ? notice : nil
    }

    @discardableResult
    public func swapActiveExerciseToSafeAlternative(exerciseLogId: String) -> Bool {
        guard injuryProfile.isActive,
              let draft = activeDraft,
              let log = draft.exercises.first(where: { $0.id == exerciseLogId }) else {
            return false
        }
        var exMap = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })
        for ex in appData.exercises {
            exMap[ex.id] = ex
        }
        let originalDef = exMap[log.exerciseId]
        let equipment = activeProgramState?.appliedSurvey?.equipment ?? lastOnboardingSurvey?.equipment ?? .fullGym
        let usedIDs = Set(draft.exercises.map(\.exerciseId))

        guard let replacement = InjurySafetyEngine.findSafeReplacement(
            for: originalDef,
            profile: injuryProfile,
            equipment: equipment,
            usedIDs: usedIDs,
            catalog: appData.exercises
        ) else {
            return false
        }

        let oldId = log.exerciseId
        ensureDefaultExercisesAvailable(for: [replacement.id])
        replaceActiveExercise(
            exerciseLogId: exerciseLogId,
            with: replacement,
            preserveLoggedSets: true,
            applyToPlan: false
        )
        updateActiveDraft { d in
            let originId = d.injurySwapOriginByLogID[exerciseLogId] ?? oldId
            d.injurySwapOriginByLogID[exerciseLogId] = originId
        }
        return true
    }

    public func removeActiveExercise(exerciseLogId: String) {
        updateActiveDraft { draft in
            draft.exercises.removeAll { $0.id == exerciseLogId }
            draft.collapsedExerciseIDs.removeAll { $0 == exerciseLogId }
            draft.exercisePhasesByLogID.removeValue(forKey: exerciseLogId)
            draft.targetHoldSecByLogID.removeValue(forKey: exerciseLogId)
            draft.recommendationHintsByExerciseID.removeValue(forKey: exerciseLogId)
            draft.injurySwapOriginByLogID.removeValue(forKey: exerciseLogId)
        }
    }

    // MARK: - Active Workout Exercise Management (Replace, Reorder, Cardio Settings)

    public func canApplyExerciseSwapToPlan(in draft: ActiveWorkoutDraft) -> Bool {
        draft.programId != nil || draft.routineId != nil
    }

    public func replaceActiveExercise(
        exerciseLogId: String,
        with newExercise: ExerciseDefinition,
        preserveLoggedSets: Bool,
        applyToPlan: Bool = false
    ) {
        guard let currentDraft = activeDraft,
              let targetLog = currentDraft.exercises.first(where: { $0.id == exerciseLogId }) else {
            return
        }
        let oldExerciseId = targetLog.exerciseId
        let draftProgramId = currentDraft.programId
        let draftRoutineId = currentDraft.routineId

        updateActiveDraft { draft in
            guard let idx = draft.exercises.firstIndex(where: { $0.id == exerciseLogId }) else { return }
            let oldLog = draft.exercises[idx]
            let oldDef = appData.exercises.first(where: { $0.id == oldLog.exerciseId })
            let oldKind = oldDef?.kind ?? .strength

            draft.exercises[idx].exerciseId = newExercise.id
            draft.exercises[idx].restSec = newExercise.kind == .cardio ? 0 : (oldLog.restSec == 0 ? 90 : (oldLog.restSec ?? 90))
            draft.exercises[idx].cardioGait = nil
            draft.exercises[idx].countTowardDailySteps = CardioMetricsEngine.defaultsToOffBodyTreadmill(for: newExercise) ? true : nil
            draft.collapsedExerciseIDs.removeAll { $0 == exerciseLogId }

            let recommendation = buildPreFilledSetsWithHint(for: newExercise)
            if let hint = recommendation.hintText, !hint.isEmpty {
                draft.recommendationHintsByExerciseID[exerciseLogId] = hint
            } else {
                draft.recommendationHintsByExerciseID.removeValue(forKey: exerciseLogId)
            }

            if preserveLoggedSets && oldKind == newExercise.kind {
                let completedSets = oldLog.sets.filter(\.completed)
                let preFilled = recommendation.sets
                if !completedSets.isEmpty {
                    let remainingUncompletedCount = max(0, oldLog.sets.count - completedSets.count)
                    var nextSets = completedSets
                    if remainingUncompletedCount > 0 {
                        for i in 0..<remainingUncompletedCount {
                            if i < preFilled.count {
                                nextSets.append(preFilled[i])
                            } else if let template = preFilled.last {
                                var copy = template
                                copy.id = "set_\(Int(Date().timeIntervalSince1970 * 1000))_\(i)_\(UUID().uuidString.prefix(4))"
                                copy.completed = false
                                nextSets.append(copy)
                            }
                        }
                    }
                    draft.exercises[idx].sets = nextSets
                } else {
                    draft.exercises[idx].sets = preFilled
                }
            } else {
                draft.exercises[idx].sets = buildPreFilledSets(for: newExercise)
            }
            recomputeEstimatedSteps(for: &draft.exercises[idx], exercise: newExercise)
        }

        if applyToPlan, oldExerciseId != newExercise.id {
            applyPlanExerciseSwap(
                from: oldExerciseId,
                to: newExercise,
                programId: draftProgramId,
                routineId: draftRoutineId
            )
        }
    }

    private func applyPlanExerciseSwap(
        from oldExerciseId: String,
        to newExercise: ExerciseDefinition,
        programId: String?,
        routineId: String?
    ) {
        if let programId {
            let baseIDs: Set<String> = {
                guard let baseResult = resolvedBaseProgramAdaptation(for: programId) else { return [] }
                return Set(baseResult.program.days.flatMap { $0.prescriptions.map(\.exerciseId) })
            }()

            var programMap = programExerciseOverrides[programId] ?? [:]
            let wasProducedByOverride = programMap.values.contains(oldExerciseId)
            let existsInBase = baseIDs.contains(oldExerciseId)

            for (sourceId, targetId) in programMap where targetId == oldExerciseId {
                if sourceId == newExercise.id {
                    programMap.removeValue(forKey: sourceId)
                } else {
                    programMap[sourceId] = newExercise.id
                }
            }

            if existsInBase || !wasProducedByOverride {
                programMap[oldExerciseId] = newExercise.id
            }

            if programMap.isEmpty {
                programExerciseOverrides.removeValue(forKey: programId)
            } else {
                programExerciseOverrides[programId] = programMap
            }
            persistence.saveProgramExerciseOverrides(programExerciseOverrides)
        }

        var nextRoutines = routines
        var routinesChanged = false
        for idx in nextRoutines.indices {
            let matchesProgram = programId != nil && nextRoutines[idx].programId == programId
            let matchesRoutine = routineId != nil && nextRoutines[idx].id == routineId
            guard matchesProgram || matchesRoutine else { continue }

            var updated = nextRoutines[idx]
            var thisChanged = false

            if updated.ids.contains(oldExerciseId) {
                updated.ids = updated.ids.map { $0 == oldExerciseId ? newExercise.id : $0 }
                thisChanged = true
            }

            if var prescriptions = updated.prescriptions {
                for pIdx in prescriptions.indices where prescriptions[pIdx].exerciseId == oldExerciseId {
                    prescriptions[pIdx] = swappedPrescription(prescriptions[pIdx], to: newExercise, dayId: updated.programDayId ?? updated.id, index: pIdx)
                    thisChanged = true
                }
                updated.prescriptions = prescriptions
            }

            if thisChanged {
                nextRoutines[idx] = updated
                routinesChanged = true
            }
        }

        if routinesChanged {
            routines = nextRoutines
            persistence.saveRoutines(nextRoutines)
        }

        if programId != nil || routinesChanged {
            publishWidgetSnapshot()
        }
    }

    func swappedPrescription(
        _ rx: ProgramExercisePrescription,
        to newExercise: ExerciseDefinition,
        dayId: String,
        index: Int
    ) -> ProgramExercisePrescription {
        var copy = rx
        copy.exerciseId = newExercise.id
        copy.id = "\(dayId)-\(newExercise.id)-\(index)"
        copy.noteKey = nil
        if newExercise.kind == .cardio {
            copy.restSec = 0
            copy.sets = 1
            if copy.targetDurationMin == nil {
                copy.targetDurationMin = 15
                copy.repRange = "15 min"
            }
        } else {
            if copy.targetDurationMin != nil {
                copy.targetDurationMin = nil
                copy.sets = max(3, copy.sets)
                copy.repRange = "8–12"
            }
            if copy.restSec == 0 {
                copy.restSec = 90
            }
        }
        return copy
    }

    public func moveActiveExercise(id: String, direction: Int) {
        updateActiveDraft { draft in
            guard let idx = draft.exercises.firstIndex(where: { $0.id == id }) else { return }
            let target = idx + direction
            guard target >= 0, target < draft.exercises.count, target != idx else { return }
            let item = draft.exercises.remove(at: idx)
            draft.exercises.insert(item, at: target)
        }
    }

    public func reorderActiveExercises(fromOffsets: IndexSet, toOffset: Int) {
        updateActiveDraft { draft in
            draft.exercises.move(fromOffsets: fromOffsets, toOffset: toOffset)
        }
    }

    public func setActiveExerciseCardioGait(exerciseLogId: String, gait: CardioGait?) {
        updateActiveDraft { draft in
            guard let idx = draft.exercises.firstIndex(where: { $0.id == exerciseLogId }) else { return }
            draft.exercises[idx].cardioGait = gait
            let def = appData.exercises.first(where: { $0.id == draft.exercises[idx].exerciseId })
            recomputeEstimatedSteps(for: &draft.exercises[idx], exercise: def)
        }
    }

    public func setActiveExerciseCountTowardDailySteps(exerciseLogId: String, enabled: Bool) {
        updateActiveDraft { draft in
            guard let idx = draft.exercises.firstIndex(where: { $0.id == exerciseLogId }) else { return }
            draft.exercises[idx].countTowardDailySteps = enabled
        }
    }

    public func hasCustomHeightAndWeight() -> (hasHeight: Bool, hasWeight: Bool) {
        let hasHeight = (userProfile.heightCm.map { $0 > 0 } ?? false)
            || (healthKit.bodyMeasurements.heightCm.map { $0 > 0 } ?? false)
        let hasWeight = (userProfile.currentWeightKg.map { $0 > 0 } ?? false)
            || !appData.bodyweight.isEmpty
            || (healthKit.bodyMeasurements.weightKg.map { $0 > 0 } ?? false)
        return (hasHeight, hasWeight)
    }

    private func recomputeEstimatedSteps(for log: inout WorkoutExerciseLog, exercise: ExerciseDefinition?) {
        guard CardioMetricsEngine.supportsTreadmillMetrics(for: exercise) else {
            for si in log.sets.indices {
                log.sets[si].estimatedSteps = nil
            }
            return
        }
        let biometrics = resolvedBiometrics()
        let custom = hasCustomHeightAndWeight()
        for si in log.sets.indices {
            log.sets[si].estimatedSteps = CardioMetricsEngine.estimateSet(
                log.sets[si],
                exercise: exercise,
                explicitGait: log.cardioGait,
                biometrics: biometrics,
                hasCustomHeight: custom.hasHeight,
                hasCustomWeight: custom.hasWeight
            )?.steps
        }
    }

    public func syncRestTimerMetadataToDraft(now: Date = Date()) {
        guard var draft = activeDraft else { return }
        let prevEnd = draft.restEndDate
        applyRestTimerMetadata(to: &draft, previousEndDate: prevEnd, now: now)
        activeDraft = draft
    }

    func applyRestTimerMetadata(
        to draft: inout ActiveWorkoutDraft,
        previousEndDate: Date?,
        now: Date
    ) {
        if let nextEnd = restTimer.endDate {
            draft.restEndDate = nextEnd
            draft.restTotalSec = restTimer.totalSeconds
            draft.restExerciseName = restTimer.exerciseName
            draft.lastRestExpiredAt = nil
        } else {
            if let prevEnd = previousEndDate {
                draft.lastRestExpiredAt = prevEnd <= now ? prevEnd : nil
            }
            draft.restEndDate = nil
            draft.restTotalSec = nil
            draft.restExerciseName = nil
        }
    }
}
