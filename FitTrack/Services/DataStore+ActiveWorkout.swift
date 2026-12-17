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
        let exMap = Dictionary(uniqueKeysWithValues: appData.exercises.map { ($0.id, $0) })
        let prescriptionByID: [String: ProgramExercisePrescription] = Dictionary(
            (prescriptions ?? []).map { ($0.exerciseId, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let nowMs = Int(Date().timeIntervalSince1970 * 1000)
        let coachAdjustment = resolvedCoachAdjustment(programId: programId, programDayId: programDayId)
        var strengthRank = 0

        let logs: [WorkoutExerciseLog] = exerciseIDs.enumerated().compactMap { idx, exID in
            guard let def = exMap[exID] else { return nil }
            let isMainLift = (def.kind == .strength && strengthRank < 2)
            if def.kind == .strength {
                strengthRank += 1
            }
            let prescription = (prescriptions?.indices.contains(idx) == true && prescriptions?[idx].exerciseId == exID)
                ? prescriptions?[idx]
                : prescriptionByID[exID]
            let baseRest = prescription?.restSec ?? (def.kind == .cardio ? 0 : 90)
            let restSec = coachAdjustment?.adjustedRestSec(baseRestSec: baseRest, kind: def.kind) ?? baseRest
            let note = prescription?.workoutLogNote(locale: resolvedLocale)
            let isTreadmill = CardioMetricsEngine.defaultsToOffBodyTreadmill(for: def)
            return WorkoutExerciseLog(
                id: "we_\(nowMs)_\(idx)",
                exerciseId: def.id,
                note: note,
                restSec: restSec,
                sets: buildPreFilledSets(
                    for: def,
                    prescription: prescription,
                    coachAdjustment: coachAdjustment,
                    isMainLift: isMainLift
                ),
                countTowardDailySteps: isTreadmill ? true : nil
            )
        }
        activeDraft = ActiveWorkoutDraft(
            title: title,
            startedAt: Date(),
            exercises: logs,
            programId: programId,
            programDayId: programDayId,
            routineId: routineId,
            estimatedMinutes: estimatedMinutes
        )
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

    public func buildPreFilledSets(
        for exercise: ExerciseDefinition,
        prescription: ProgramExercisePrescription? = nil,
        coachAdjustment: CoachAdjustmentProfile? = nil,
        isMainLift: Bool = false
    ) -> [WorkoutSet] {
        let prev = AnalyticsEngine.getLastExerciseSets(workouts: appData.workouts, exerciseId: exercise.id)
        let nowMs = Int(Date().timeIntervalSince1970 * 1000)
        if !prev.isEmpty {
            var copied = prev.enumerated().map { idx, s in
                let adjustedWeight = coachAdjustment?.adjustedWeightKg(
                    baseWeightKg: s.weightKg,
                    kind: exercise.kind,
                    setType: s.setType
                ) ?? s.weightKg
                let adjustedReps = coachAdjustment?.adjustedReps(
                    baseReps: s.reps,
                    kind: exercise.kind,
                    setType: s.setType
                ) ?? s.reps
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
            if (prescription != nil || coachAdjustment != nil), exercise.kind != .cardio {
                let baseCount = max(1, prescription?.sets ?? prev.count)
                let targetCount = coachAdjustment?.adjustedSetCount(
                    baseSets: baseCount,
                    kind: exercise.kind,
                    isMainLift: isMainLift
                ) ?? baseCount
                if copied.count > targetCount {
                    copied = Array(copied.prefix(targetCount))
                } else if copied.count < targetCount, let templateSet = copied.last {
                    for idx in copied.count..<targetCount {
                        copied.append(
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
            return copied
        }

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
            return [WorkoutSet(
                id: "set_\(nowMs)_0_\(UUID().uuidString.prefix(8))",
                weightKg: 0,
                reps: 1,
                distanceKm: defaultDist,
                durationSec: duration,
                completed: false,
                inclinePercent: defaultIncline
            )]
        case .reps:
            let baseReps = prescription?.defaultRepsValue ?? 10
            let targetReps = coachAdjustment?.adjustedReps(baseReps: baseReps, kind: .reps) ?? baseReps
            return (0..<targetCount).map { idx in
                WorkoutSet(id: "set_\(nowMs)_\(idx)_\(UUID().uuidString.prefix(8))", weightKg: 0, reps: targetReps, completed: false)
            }
        case .strength:
            let baseReps = prescription?.defaultRepsValue ?? 10
            let targetReps = coachAdjustment?.adjustedReps(baseReps: baseReps, kind: .strength) ?? baseReps
            let targetWeight = coachAdjustment?.adjustedWeightKg(baseWeightKg: 20, kind: .strength) ?? 20
            return (0..<targetCount).map { idx in
                WorkoutSet(id: "set_\(nowMs)_\(idx)_\(UUID().uuidString.prefix(8))", weightKg: targetWeight, reps: targetReps, completed: false)
            }
        }
    }

    public func updateActiveDraft(_ mutate: (inout ActiveWorkoutDraft) -> Void) {
        guard var draft = activeDraft else { return }
        let prevEnd = draft.restEndDate
        mutate(&draft)
        applyRestTimerMetadata(to: &draft, previousEndDate: prevEnd, now: Date())
        activeDraft = draft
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

            if preserveLoggedSets && oldKind == newExercise.kind {
                let completedSets = oldLog.sets.filter(\.completed)
                let preFilled = buildPreFilledSets(for: newExercise)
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
