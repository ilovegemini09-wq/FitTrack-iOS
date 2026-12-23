import Foundation

extension DataStore {
    // MARK: - Workouts, Exercises, Bodyweight, Measurements, Goals

    public func saveWorkout(_ session: WorkoutSession) {
        commitLocalAppData { data in
            data.workouts.removeAll { $0.id == session.id }
            data.workouts.insert(session, at: 0)
            data.workouts.sort { $0.date > $1.date }
        }
    }

    public func deleteWorkout(id: String) {
        commitLocalAppData { data in
            data.workouts.removeAll { $0.id == id }
        }
    }

    public func createExercise(_ exercise: ExerciseDefinition) {
        commitLocalAppData { data in
            data.exercises.append(exercise)
        }
    }

    public func updateExercise(_ updated: ExerciseDefinition) {
        commitLocalAppData { data in
            if let idx = data.exercises.firstIndex(where: { $0.id == updated.id }) {
                data.exercises[idx] = updated
            }
        }
    }

    public func deleteExercise(id: String) {
        if SeedData.defaultExerciseIDs.contains(id) {
            var deletedIDs = persistence.loadDeletedDefaultExerciseIDs()
            if deletedIDs.insert(id).inserted {
                persistence.saveDeletedDefaultExerciseIDs(deletedIDs)
            }
        }
        commitLocalAppData { data in
            data.exercises.removeAll { $0.id == id }
        }
        if var draft = activeDraft {
            draft.exercises.removeAll { $0.exerciseId == id }
            activeDraft = draft
        }
    }

    public func addBodyweight(_ entry: BodyweightEntry) {
        commitLocalAppData { data in
            if let idx = data.bodyweight.firstIndex(where: { $0.date == entry.date }) {
                data.bodyweight[idx].weightKg = entry.weightKg
                if let note = entry.note {
                    data.bodyweight[idx].note = note
                }
            } else {
                data.bodyweight.insert(entry, at: 0)
            }
            data.bodyweight.sort { $0.date > $1.date }
        }
        if appData.bodyweight.first?.date == entry.date {
            var nextProfile = userProfile
            nextProfile.currentWeightKg = entry.weightKg
            userProfile = nextProfile
            persistence.saveUserProfile(nextProfile)
        }
    }

    public func deleteBodyweight(id: String) {
        commitLocalAppData { data in
            data.bodyweight.removeAll { $0.id == id }
        }
    }

    public func addMeasurement(_ entry: MeasurementEntry) {
        commitLocalAppData { data in
            data.measurements.insert(entry, at: 0)
            data.measurements.sort { $0.date > $1.date }
        }
    }

    public func deleteMeasurement(id: String) {
        commitLocalAppData { data in
            data.measurements.removeAll { $0.id == id }
        }
    }

    public func updateGoals(_ goals: UserGoals) {
        commitLocalAppData { data in
            data.goals = goals
        }
    }

    public func importAppData(_ imported: AppData) {
        let deletedIDs = persistence.loadDeletedDefaultExerciseIDs()
        let merged = SeedData.mergingMissingDefaultExercises(into: imported.exercises, excludedIDs: deletedIDs)
        var finalImported = imported
        if merged.addedCount > 0 {
            finalImported.exercises = merged.exercises
        }
        commitLocalAppData { data in
            data = finalImported
        }
        activeDraft = nil
        restTimer.clear()
    }

    public func clearAllLocalData() {
        clearCloudSessionForLocalReset()

        persistence.saveDeletedDefaultExerciseIDs([])
        activeProgramState = nil
        persistence.saveActiveProgramState(nil)
        lastOnboardingSurvey = nil
        persistence.saveOnboardingSurvey(nil)
        programCoachState = .empty
        persistence.saveProgramCoachState(.empty)
        programExerciseOverrides = [:]
        persistence.saveProgramExerciseOverrides([:])
        injuryProfile = .none
        persistence.saveInjuryProfile(.none)
        lastInjuryAdaptationNotice = nil
        pedometer.clearLocalHistory()

        replaceLocalAppDataWithoutCloudSync(SeedData.createEmptyAppData())
        persistence.clearBackup(forKey: StorageKeys.appData)
        activeDraft = nil
        restTimer.clear()
        publishWidgetSnapshot()
        crashReporting.updateContext(
            syncStatus: syncCoordinator.status,
            workoutCount: 0,
            hasPendingSync: syncCoordinator.hasPendingChanges,
            languageCode: effectiveLanguageCode
        )
    }

    public func dismissPersistenceNotice() {
        persistenceNotice = nil
    }

    @discardableResult
    public func clearQuarantinedFiles() -> Int {
        persistence.clearQuarantine()
    }

    // MARK: - Onboarding & Plan Recommendation

    public func markOnboardingCompleted() {
        onboardingCompleted = true
        persistence.saveOnboardingCompleted(true)
        persistence.saveAppData(appData)
    }

    @discardableResult
    public func applyOnboardingSurvey(
        _ input: OnboardingSurveyInput,
        recommendation: RecommendationResult? = nil,
        selectedProgram: WorkoutProgram? = nil,
        mode: OnboardingCompletionMode = .freshStart,
        importProgramRoutines: Bool = false,
        referenceDate: Date = Date()
    ) -> RecommendationResult {
        let result = recommendation ?? ProgramRecommender.recommend(for: input, asOf: referenceDate)
        let programToPin = selectedProgram ?? result.topProgram

        let effectiveWeeklyWorkouts: Int = {
            if programToPin.id == result.topProgram.id {
                return result.recommendedWeeklyWorkouts
            }
            return max(2, min(6, input.daysPerWeek))
        }()

        let rawProgramToPin = ProgramCatalog.program(id: programToPin.id) ?? programToPin
        let adaptedProgramToPin = ProgramPersonalizer.adapt(
            rawProgramToPin,
            for: input,
            injuryProfile: input.injuryProfile
        ).program

        if appLanguage != input.language {
            appLanguage = input.language
        }
        updateUnitPreferences(input.units)

        let updatedProfile = input.toUserProfile(existing: userProfile)
        userProfile = updatedProfile
        persistence.saveUserProfile(updatedProfile)

        switch mode {
        case .freshStart:
            var fresh = SeedData.createEmptyAppData()
            let weeklyVolumeKg = ProgramRecommender.recommendedWeeklyVolumeKg(
                for: input,
                weeklyWorkouts: effectiveWeeklyWorkouts
            )
            let startWeight: Double = {
                if let w = input.currentWeightKg, w.isFinite, w > 0 {
                    return w
                }
                return fresh.goals.startBodyweightKg
            }()
            let targetWeight: Double = {
                if let tw = input.targetWeightKg, tw.isFinite, tw > 0 {
                    return tw
                }
                return startWeight
            }()
            fresh.goals = UserGoals(
                weeklyWorkouts: effectiveWeeklyWorkouts,
                weeklyVolumeKg: weeklyVolumeKg,
                targetBodyweightKg: targetWeight,
                startBodyweightKg: startWeight
            )
            if let w = input.currentWeightKg, w.isFinite, w > 0 {
                let dateKey = DateKey.format(referenceDate)
                let nowMs = Int(referenceDate.timeIntervalSince1970 * 1000)
                fresh.bodyweight = [
                    BodyweightEntry(id: "bw_onboard_\(nowMs)", date: dateKey, weightKg: w)
                ]
            }
            commitLocalAppData { data in
                data = fresh
            }
        case .demoData:
            let sample = SeedData.generateSampleData(referenceDate: referenceDate)
            commitLocalAppData { data in
                data = sample
            }
        case .retake:
            let weeklyVolumeKg = ProgramRecommender.recommendedWeeklyVolumeKg(
                for: input,
                weeklyWorkouts: effectiveWeeklyWorkouts
            )
            commitLocalAppData { data in
                data.goals.weeklyWorkouts = effectiveWeeklyWorkouts
                data.goals.weeklyVolumeKg = weeklyVolumeKg
                if let tw = input.targetWeightKg, tw.isFinite, tw > 0 {
                    data.goals.targetBodyweightKg = tw
                }
                if data.bodyweight.isEmpty,
                   let w = input.currentWeightKg, w.isFinite, w > 0 {
                    data.goals.startBodyweightKg = w
                }

                if let w = input.currentWeightKg, w.isFinite, w > 0 {
                    let latestLogged = data.bodyweight.sorted(by: { $0.date > $1.date }).first?.weightKg
                    if latestLogged == nil || abs(w - (latestLogged ?? w)) >= 0.05 {
                        let dateKey = DateKey.format(referenceDate)
                        if let idx = data.bodyweight.firstIndex(where: { $0.date == dateKey }) {
                            data.bodyweight[idx].weightKg = w
                        } else {
                            let nowMs = Int(referenceDate.timeIntervalSince1970 * 1000)
                            data.bodyweight.insert(
                                BodyweightEntry(id: "bw_retake_\(nowMs)", date: dateKey, weightKg: w),
                                at: 0
                            )
                        }
                        data.bodyweight.sort { $0.date > $1.date }
                    }
                }
            }
        }

        injuryProfile = input.injuryProfile
        persistence.saveInjuryProfile(input.injuryProfile)

        pinActiveProgram(adaptedProgramToPin, appliedSurvey: input)
        if importProgramRoutines {
            _ = importProgramToRoutines(adaptedProgramToPin)
        }

        lastOnboardingSurvey = input
        persistence.saveOnboardingSurvey(input)
        onboardingCompleted = true
        persistence.saveOnboardingCompleted(true)
        publishWidgetSnapshot(now: referenceDate)

        return result
    }

    public func loadDemoModeForOnboarding(
        language: AppLanguage? = nil,
        units: UnitPreferences? = nil,
        referenceDate: Date = Date()
    ) {
        if let language, appLanguage != language {
            appLanguage = language
        }
        if let units {
            updateUnitPreferences(units)
        }
        let sample = SeedData.generateSampleData(referenceDate: referenceDate)
        commitLocalAppData { data in
            data = sample
        }
        onboardingCompleted = true
        persistence.saveOnboardingCompleted(true)
        publishWidgetSnapshot(now: referenceDate)
    }
}
