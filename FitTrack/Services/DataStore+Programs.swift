import Foundation

extension DataStore {
    // MARK: - Structured Programs & Active Program Tracker

    @discardableResult
    public func importProgramToRoutines(_ program: WorkoutProgram) -> Int {
        var next = routines
        var addedCount = 0

        for day in program.days {
            let routineID = "prog-\(day.id)"
            let template = RoutineTemplate(
                id: routineID,
                title: day.titleKey,
                subtitle: day.focusKey,
                ids: day.exerciseIDs,
                programId: program.id,
                programDayId: day.id,
                prescriptions: day.prescriptions
            )
            if let existingIdx = next.firstIndex(where: { $0.id == routineID }) {
                next[existingIdx] = template
            } else {
                next.append(template)
                addedCount += 1
            }
        }

        routines = next
        persistence.saveRoutines(next)
        return addedCount
    }

    public func isProgramImported(_ program: WorkoutProgram) -> Bool {
        let routineIDs = Set(routines.map(\.id))
        return program.days.allSatisfy { routineIDs.contains("prog-\($0.id)") }
    }

    public func pinActiveProgram(
        _ program: WorkoutProgram?,
        appliedSurvey: OnboardingSurveyInput? = nil
    ) {
        if let program {
            if activeProgramState?.programId == program.id && appliedSurvey == nil {
                return
            }
            let next = ActiveProgramState(
                programId: program.id,
                completedDayIDs: activeProgramState?.programId == program.id ? (activeProgramState?.completedDayIDs ?? []) : [],
                completedCycles: activeProgramState?.programId == program.id ? (activeProgramState?.completedCycles ?? 0) : 0,
                startedAt: activeProgramState?.programId == program.id ? (activeProgramState?.startedAt ?? Date()) : Date(),
                appliedSurvey: appliedSurvey
            )
            activeProgramState = next
            persistence.saveActiveProgramState(next)
        } else {
            activeProgramState = nil
            persistence.saveActiveProgramState(nil)
        }
        publishWidgetSnapshot()
    }

    func resolvedBaseProgramAdaptation(for programId: String) -> AdaptedProgramResult? {
        guard let base = ProgramCatalog.program(id: programId) else { return nil }
        let surveyForProgram: OnboardingSurveyInput? = (activeProgramState?.programId == programId)
            ? (activeProgramState?.appliedSurvey ?? lastOnboardingSurvey)
            : nil
        if surveyForProgram != nil || injuryProfile.isActive {
            return ProgramPersonalizer.adapt(
                base,
                for: surveyForProgram,
                injuryProfile: injuryProfile
            )
        }
        return AdaptedProgramResult(program: base)
    }

    public func resolvedProgramAdaptation(for programId: String) -> AdaptedProgramResult? {
        guard let baseResult = resolvedBaseProgramAdaptation(for: programId) else { return nil }
        guard let overrides = programExerciseOverrides[programId], !overrides.isEmpty else {
            return baseResult
        }

        let exMap = Dictionary(uniqueKeysWithValues: appData.exercises.map { ($0.id, $0) })
        let blockUnsafeOverrides = injuryProfile.isActive && injuryProfile.sensitivityMode == .avoidAggravating
        var updatedProgram = baseResult.program
        updatedProgram.days = updatedProgram.days.map { day in
            var updatedDay = day
            updatedDay.prescriptions = day.prescriptions.enumerated().map { idx, rx in
                guard let replacementID = overrides[rx.exerciseId],
                      let replacementDef = exMap[replacementID] else {
                    return rx
                }
                if blockUnsafeOverrides && InjurySafetyEngine.assess(replacementDef, against: injuryProfile).riskLevel == .avoid {
                    return rx
                }
                return swappedPrescription(rx, to: replacementDef, dayId: day.id, index: idx)
            }
            return updatedDay
        }

        return AdaptedProgramResult(
            program: updatedProgram,
            swappedExercisesCount: baseResult.swappedExercisesCount,
            gentleLoadAdjustedCount: baseResult.gentleLoadAdjustedCount,
            swappedDayIDs: baseResult.swappedDayIDs,
            activeInjuryAreas: baseResult.activeInjuryAreas,
            sensitivityMode: baseResult.sensitivityMode
        )
    }

    public func resolvedProgram(id: String) -> WorkoutProgram? {
        resolvedProgramAdaptation(for: id)?.program
    }

    public func resolvedActiveProgramAdaptation() -> AdaptedProgramResult? {
        guard let state = activeProgramState else { return nil }
        return resolvedProgramAdaptation(for: state.programId)
    }

    public func updateInjuryProfile(_ next: InjuryProfile) {
        let previous = injuryProfile
        injuryProfile = next
        persistence.saveInjuryProfile(next)

        if var survey = lastOnboardingSurvey {
            survey.injuryProfile = next
            lastOnboardingSurvey = survey
            persistence.saveOnboardingSurvey(survey)
        }

        if var state = activeProgramState {
            if var applied = state.appliedSurvey {
                applied.injuryProfile = next
                state.appliedSurvey = applied
                activeProgramState = state
                persistence.saveActiveProgramState(state)
            }
        }

        // Re-sync all program-linked routines (not just the currently pinned program)
        var programIDsToSync = Set(routines.compactMap(\.programId))
        if let activeId = activeProgramState?.programId,
           let adapted = resolvedProgram(id: activeId),
           isProgramImported(adapted) {
            programIDsToSync.insert(activeId)
        }
        for pid in programIDsToSync {
            if let adapted = resolvedProgram(id: pid) {
                _ = importProgramToRoutines(adapted)
            }
        }

        adaptActiveDraftForInjuryChange(previous: previous, next: next)
        publishWidgetSnapshot()
    }

    public func markInjuryHealed() {
        updateInjuryProfile(.none)
    }

    public func extendInjuryRecovery(byWeeks weeks: Int, now: Date = Date()) {
        guard injuryProfile.isActive else { return }
        updateInjuryProfile(injuryProfile.extending(byWeeks: weeks, now: now))
    }

    public func markInjuryOngoing() {
        guard injuryProfile.isActive else { return }
        updateInjuryProfile(injuryProfile.markingOngoing())
    }

    public func markActiveProgramDayCompleted(_ dayId: String) {
        guard var state = activeProgramState,
              let program = resolvedProgram(id: state.programId) else {
            return
        }
        if !state.completedDayIDs.contains(dayId) {
            state.completedDayIDs.append(dayId)
        }
        let allIDs = Set(program.days.map(\.id))
        if !allIDs.isEmpty && allIDs.isSubset(of: Set(state.completedDayIDs)) {
            state.completedDayIDs = []
            state.completedCycles += 1
        }
        activeProgramState = state
        persistence.saveActiveProgramState(state)
        publishWidgetSnapshot()
    }

    public func resetActiveProgramWeek() {
        guard var state = activeProgramState else { return }
        state.completedDayIDs = []
        activeProgramState = state
        persistence.saveActiveProgramState(state)
        publishWidgetSnapshot()
    }

    // MARK: - Personal Trainer Coaching Adjustments (Local-Only)

    public func resolvedCoachAdjustment(
        programId: String?,
        programDayId: String? = nil
    ) -> CoachAdjustmentProfile? {
        programCoachState.resolvedProfile(programId: programId, programDayId: programDayId)
    }

    @discardableResult
    public func recordCoachCheckIn(
        sessionId: String,
        programId: String?,
        programDayId: String?,
        feedback: WorkoutEffortFeedback,
        action: CoachAdjustmentAction,
        now: Date = Date()
    ) -> CoachAdjustmentProfile? {
        let targetProgramId = programId ?? activeProgramState?.programId
        var next = programCoachState
        let updated = next.recordCheckIn(
            sessionId: sessionId,
            programId: targetProgramId,
            programDayId: programDayId,
            feedback: feedback,
            action: action,
            now: now
        )
        programCoachState = next
        persistence.saveProgramCoachState(next)
        return updated
    }

    public func resetCoachAdjustments(forProgramId programId: String) {
        var next = programCoachState
        next.resetProgram(programId)
        programCoachState = next
        persistence.saveProgramCoachState(next)
    }

    public func updateActiveProgramPreferences(
        programId: String,
        minutesPerSession: Int,
        includeWarmupAndCooldown: Bool
    ) {
        let clampedMinutes = max(30, min(120, minutesPerSession))
        var nextSurvey = (activeProgramState?.programId == programId ? activeProgramState?.appliedSurvey : nil)
            ?? lastOnboardingSurvey
            ?? .default
        nextSurvey.minutesPerSession = clampedMinutes
        nextSurvey.includeWarmupAndCooldown = includeWarmupAndCooldown
        nextSurvey.injuryProfile = injuryProfile

        lastOnboardingSurvey = nextSurvey
        persistence.saveOnboardingSurvey(nextSurvey)

        if var state = activeProgramState, state.programId == programId {
            state.appliedSurvey = nextSurvey
            activeProgramState = state
            persistence.saveActiveProgramState(state)
        }

        if let adapted = resolvedProgram(id: programId),
           routines.contains(where: { $0.programId == programId }) {
            _ = importProgramToRoutines(adapted)
        }

        publishWidgetSnapshot()
    }
}
