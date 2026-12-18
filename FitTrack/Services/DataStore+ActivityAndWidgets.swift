import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

extension DataStore {
    // MARK: - Personal Profile, HealthKit & 3-Tier Calorie Engine

    public func updateUserProfile(
        _ next: UserProfile,
        targetWeightKg: Double? = nil,
        syncBodyweightToLog: Bool = false
    ) {
        userProfile = next
        persistence.saveUserProfile(next)

        if let targetWeightKg, targetWeightKg > 0, targetWeightKg != appData.goals.targetBodyweightKg {
            var updatedGoals = appData.goals
            updatedGoals.targetBodyweightKg = targetWeightKg
            updateGoals(updatedGoals)
        }

        if syncBodyweightToLog, let weightKg = next.currentWeightKg, weightKg > 0 {
            addBodyweight(
                BodyweightEntry(
                    id: "bw_\(Int(Date().timeIntervalSince1970 * 1000))",
                    date: DateKey.format(Date()),
                    weightKg: weightKg
                )
            )
        }
    }

    public func applyHealthKitBodyMeasurementsIfUnoverridden() {
        let hk = healthKit.bodyMeasurements
        var next = userProfile
        var changed = false

        if !next.overrides.genderOverridden || next.gender == .notSpecified,
           let hkGender = hk.gender,
           hkGender != .notSpecified,
           next.gender != hkGender {
            next.gender = hkGender
            changed = true
        }

        if !next.overrides.dateOfBirthOverridden || next.dateOfBirth == nil,
           let hkDOB = hk.dateOfBirth,
           next.dateOfBirth != hkDOB {
            next.dateOfBirth = hkDOB
            changed = true
        }

        if !next.overrides.heightOverridden || next.heightCm == nil,
           let hkHeight = hk.heightCm,
           hkHeight > 0,
           next.heightCm != hkHeight {
            next.heightCm = hkHeight
            changed = true
        }

        if !next.overrides.weightOverridden || next.currentWeightKg == nil,
           let hkWeight = hk.weightKg,
           hkWeight > 0,
           next.currentWeightKg != hkWeight {
            next.currentWeightKg = hkWeight
            changed = true
        }

        if changed {
            userProfile = next
            persistence.saveUserProfile(next)
        }
    }

    public var isHealthKitActivelyAuthorized: Bool {
        healthKit.isHealthDataAvailable
            && healthKit.authorizationRequestStatus == .unnecessary
            && healthKit.hasReadableHealthData
    }

    public var primaryActivitySource: ActivityDataSource {
        if isHealthKitActivelyAuthorized {
            return .healthKit
        }
        if pedometer.authorizationStatus == .authorized || !pedometer.dailyRecordsByDateKey.isEmpty {
            return .coreMotion
        }
        return .none
    }

    public var resolvedDailyActivityHistory: [String: HealthKitDailySnapshot] {
        var hkDaily = healthKit.dailyHistoryByDateKey
        if healthKit.todaySnapshot.hasAnyValue, hkDaily[healthKit.todaySnapshot.dateKey] == nil {
            hkDaily[healthKit.todaySnapshot.dateKey] = healthKit.todaySnapshot
        }
        let treadmillSteps = CardioMetricsEngine.treadmillStepsByDate(
            workouts: appData.workouts,
            exercises: appData.exercises
        )
        return ActivitySnapshotResolver.resolveHistory(
            healthKitAuthorized: isHealthKitActivelyAuthorized,
            healthKitDaily: hkDaily,
            pedometerHistory: pedometer.dailyRecordsByDateKey,
            treadmillStepsByDate: treadmillSteps
        )
    }

    public func resolvedTodayActivitySnapshot(now: Date = Date()) -> HealthKitDailySnapshot {
        let todayKey = DateKey.format(now)
        let hkSnap = healthKit.dailyHistoryByDateKey[todayKey]
            ?? (healthKit.todaySnapshot.dateKey == todayKey ? healthKit.todaySnapshot : nil)
        let treadmillSteps = CardioMetricsEngine.treadmillStepsByDate(
            workouts: appData.workouts,
            exercises: appData.exercises
        )[todayKey] ?? 0
        return ActivitySnapshotResolver.resolveDay(
            dateKey: todayKey,
            healthKitAuthorized: isHealthKitActivelyAuthorized,
            healthKitSnapshot: hkSnap,
            pedometerRecord: pedometer.dailyRecordsByDateKey[todayKey],
            treadmillSteps: treadmillSteps
        )
    }

    public func refreshHealthKitOnLaunchOrForeground() async {
        await healthKit.refreshIfAuthorized(workouts: appData.workouts)
        applyHealthKitBodyMeasurementsIfUnoverridden()
    }

    public func refreshActivitySourcesOnLaunchOrForeground(now: Date = Date()) async {
        await refreshHealthKitOnLaunchOrForeground()
        let changed = await pedometer.refreshIfAuthorized(now: now)
        if changed {
            pushPedometerHistoryToCloudIfSignedIn()
        }
        publishWidgetSnapshot(now: now)
    }

    @discardableResult
    public func syncFromAppleHealth() async -> HealthKitSyncAttemptResult {
        let result = await healthKit.requestAuthorizationAndRefresh(workouts: appData.workouts)
        applyHealthKitBodyMeasurementsIfUnoverridden()
        publishWidgetSnapshot()
        return result
    }

    @discardableResult
    public func syncAppleHealthForOnboarding(explicitGender: BiologicalSexOption) async -> HealthKitSyncAttemptResult {
        if explicitGender != .notSpecified {
            var next = userProfile
            next.gender = explicitGender
            next.overrides.genderOverridden = true
            userProfile = next
            persistence.saveUserProfile(next)
        }
        return await syncFromAppleHealth()
    }

    @discardableResult
    public func syncFromPedometer(now: Date = Date()) async -> PedometerSyncAttemptResult {
        let (result, changed) = await pedometer.requestAuthorizationAndRefresh(now: now)
        if result == .synced && (changed || !pedometer.historyPayload.days.isEmpty) {
            pushPedometerHistoryToCloudIfSignedIn()
        }
        publishWidgetSnapshot(now: now)
        return result
    }

    public func ensureDailyActivityHistory(daysBack: Int, now: Date = Date()) async {
        await healthKit.ensureDailyHistory(daysBack: daysBack, now: now)
        let changed = await pedometer.refreshIfAuthorized(now: now)
        if changed {
            pushPedometerHistoryToCloudIfSignedIn()
        }
    }

    public func handleEnteredBackground() {
        diagnostics.flushToDisk()
        #if canImport(UIKit)
        final class BackgroundTaskBox: @unchecked Sendable {
            var id: UIBackgroundTaskIdentifier = .invalid
        }
        let box = BackgroundTaskBox()
        box.id = UIApplication.shared.beginBackgroundTask(withName: "FitTrackBackgroundFlush") {
            let idToEnd = box.id
            box.id = .invalid
            if idToEnd != .invalid {
                UIApplication.shared.endBackgroundTask(idToEnd)
            }
        }
        #endif
        Task { @MainActor [weak self] in
            #if canImport(UIKit)
            defer {
                let idToEnd = box.id
                box.id = .invalid
                if idToEnd != .invalid {
                    UIApplication.shared.endBackgroundTask(idToEnd)
                }
            }
            #endif
            guard let self else { return }
            if await self.pedometer.handleEnteredBackground() {
                self.pushPedometerHistoryToCloudIfSignedIn()
            }
            self.syncCoordinator.flushIfNeeded(immediate: true)
        }
    }

    private func pushPedometerHistoryToCloudIfSignedIn() {
        guard cloudUserUID != nil, !pedometer.historyPayload.days.isEmpty else {
            return
        }
        syncCoordinator.markPedometerDirty()
    }

    public func resolvedBiometrics(asOf date: Date = Date()) -> BiometricProfileInput {
        BiometricProfileInput.resolve(
            profile: userProfile,
            bodyweightEntries: appData.bodyweight,
            healthMetrics: healthKit.bodyMeasurements,
            asOf: date
        )
    }

    public func todayCalorieSummary(now: Date = Date()) -> DailyCalorieSummary {
        CalorieEngine.computeDailySummary(
            dateKey: DateKey.format(now),
            workouts: appData.workouts,
            exercises: appData.exercises,
            biometrics: resolvedBiometrics(asOf: now),
            dailySnapshot: resolvedTodayActivitySnapshot(now: now),
            workoutMetricsByID: isHealthKitActivelyAuthorized ? healthKit.workoutMetricsByID : [:]
        )
    }

    public func workoutCalorieEstimate(for session: WorkoutSession) -> WorkoutCalorieEstimate {
        CalorieEngine.estimateWorkoutBurn(
            session: session,
            exercises: appData.exercises,
            biometrics: resolvedBiometrics(),
            healthMetrics: isHealthKitActivelyAuthorized ? healthKit.workoutMetricsByID[session.id] : nil
        )
    }

    // MARK: - Home Bento Grid Layout

    public func updateHomeBentoItems(_ next: [HomeBentoItem]) {
        homeBentoItems = next
        persistence.saveHomeBentoLayout(next)
    }

    public func addHomeBentoBlock(_ kind: HomeBlockKind, size: HomeBlockSize? = nil) {
        let defaultExId: String? = (kind == .exercise1RM)
            ? (appData.workouts.first?.exercises.first?.exerciseId ?? appData.exercises.first?.id ?? "bench-press-barbell")
            : nil
        let newItem = HomeBentoItem(kind: kind, size: size ?? kind.defaultSize, exerciseId: defaultExId)
        var next = homeBentoItems
        next.append(newItem)
        updateHomeBentoItems(next)
    }

    public func removeHomeBentoBlock(id: UUID) {
        let next = homeBentoItems.filter { $0.id != id }
        updateHomeBentoItems(next)
    }

    public func resizeHomeBentoBlock(id: UUID, to size: HomeBlockSize) {
        var next = homeBentoItems
        guard let idx = next.firstIndex(where: { $0.id == id }), next[idx].size != size else { return }
        next[idx].size = size
        updateHomeBentoItems(next)
    }

    public func moveHomeBentoBlock(id: UUID, toIndex: Int) {
        var next = homeBentoItems
        guard let fromIndex = next.firstIndex(where: { $0.id == id }) else { return }
        let clamped = max(0, min(next.count - 1, toIndex))
        guard fromIndex != clamped else { return }
        let moved = next.remove(at: fromIndex)
        next.insert(moved, at: clamped)
        updateHomeBentoItems(next)
    }

    public func updateExercise1RMBlock(id: UUID, exerciseId: String) {
        var next = homeBentoItems
        guard let idx = next.firstIndex(where: { $0.id == id }) else { return }
        next[idx].exerciseId = exerciseId
        updateHomeBentoItems(next)
    }

    public func resetHomeBentoLayout() {
        updateHomeBentoItems(HomeBentoItem.defaultLayout)
    }

    // MARK: - Lock Screen, Live Activity, Deep Links & Widget Snapshot

    func handleRestTimerStateChanged() {
        guard !isSyncingRestMetadata else { return }
        isSyncingRestMetadata = true
        syncRestTimerMetadataToDraft()
        isSyncingRestMetadata = false
        syncLiveActivity()
    }

    public func syncLiveActivity(now: Date = Date()) {
        guard !Self.isRunningUnitTests else { return }
        guard let draft = activeDraft else {
            liveActivityManager.sync(draft: nil, state: nil)
            return
        }
        let state = WorkoutLiveActivityStateBuilder.makeContentState(
            draft: draft,
            exercises: appData.exercises,
            restEndDate: restTimer.endDate,
            restTotalSec: restTimer.totalSeconds,
            restExerciseName: restTimer.exerciseName,
            unitPreferences: unitPreferences,
            locale: resolvedLocale,
            now: now
        )
        liveActivityManager.sync(draft: draft, state: state)
    }

    @discardableResult
    public func completeNextUncompletedSetFromLiveActivity() -> Bool {
        guard let draft = activeDraft else { return false }

        for log in draft.exercises {
            if let set = log.sets.first(where: { !$0.completed }) {
                setWorkoutSetCompleted(exerciseLogId: log.id, setId: set.id, completed: true)
                return true
            }
        }
        return false
    }

    public func handleLiveActivityAction(_ action: LiveActivityAction) async {
        switch action {
        case .adjustRest(let deltaSeconds):
            restTimer.adjust(by: deltaSeconds)
        case .skipRest:
            restTimer.clear()
        case .logNextSet:
            _ = completeNextUncompletedSetFromLiveActivity()
        case .launchFromControl(let mode):
            if activeDraft != nil {
                pendingNavigationTab = .workout
                return
            }
            switch mode {
            case .smartStart:
                if let state = activeProgramState,
                   let program = resolvedProgram(id: state.programId),
                   let nextDay = state.nextDay(in: program) {
                    startProgramDay(nextDay, program: program)
                } else {
                    startEmptyWorkout()
                }
            case .quickWorkout:
                startEmptyWorkout()
            }
            pendingNavigationTab = .workout
        }
        await restTimer.awaitPendingNotificationScheduling()
        await liveActivityManager.waitForPendingOperations()
    }

    @discardableResult
    public func handleDeepLink(_ link: FitTrackDeepLink) -> FitTrackTab? {
        switch link {
        case .home:
            return .home
        case .activeWorkout:
            return .workout
        case .quickStart:
            if activeDraft == nil {
                startEmptyWorkout()
            }
            return .workout
        case .startUpNextProgramDay(let programId, let dayId):
            if activeDraft != nil {
                return .workout
            }
            if let programId, let dayId,
               let program = resolvedProgram(id: programId),
               let day = program.days.first(where: { $0.id == dayId }) {
                startProgramDay(day, program: program)
            } else if let state = activeProgramState,
                      let program = resolvedProgram(id: state.programId),
                      let nextDay = state.nextDay(in: program) {
                startProgramDay(nextDay, program: program)
            } else {
                startEmptyWorkout()
            }
            return .workout
        }
    }

    public func makeWidgetSnapshot(now: Date = Date()) -> WidgetSnapshot {
        let todayKey = DateKey.format(now)
        let goalProgress = AnalyticsEngine.computeGoalProgress(
            workouts: appData.workouts,
            bodyweight: appData.bodyweight,
            goals: appData.goals,
            exercises: appData.exercises,
            now: now
        )
        let calendarAnalytics = AnalyticsEngine.computeCalendarAnalytics(
            workouts: appData.workouts,
            exercises: appData.exercises,
            weeklyWorkoutGoal: appData.goals.weeklyWorkouts,
            todayKey: todayKey
        )
        let calorieSummary = todayCalorieSummary(now: now)
        let activitySnapshot = resolvedTodayActivitySnapshot(now: now)

        var upNextProgramId: String?
        var upNextProgramName: String?
        var upNextDayId: String?
        var upNextDayTitle: String?
        var upNextDaySubtitle: String?
        var upNextEstimatedMinutes: Int?

        if let state = activeProgramState,
           let program = resolvedProgram(id: state.programId),
           let day = state.nextDay(in: program) {
            upNextProgramId = program.id
            upNextProgramName = program.localizedTitle(locale: resolvedLocale)
            upNextDayId = day.id
            upNextDayTitle = day.localizedTitle(locale: resolvedLocale)
            upNextDaySubtitle = day.localizedFocus(locale: resolvedLocale)
            upNextEstimatedMinutes = day.estimatedMinutes
        }

        return WidgetSnapshot(
            updatedAt: now,
            dateKey: todayKey,
            languageCode: effectiveLanguageCode,
            weeklyWorkoutsCompleted: goalProgress.weekSessionsDone,
            weeklyWorkoutsGoal: goalProgress.weekSessionsTarget,
            currentStreakDays: calendarAnalytics.currentDailyStreak,
            hasActiveWorkout: activeDraft != nil,
            activeWorkoutTitle: activeDraft?.title,
            upNextProgramId: upNextProgramId,
            upNextProgramName: upNextProgramName,
            upNextDayId: upNextDayId,
            upNextDayTitle: upNextDayTitle,
            upNextDaySubtitle: upNextDaySubtitle,
            upNextEstimatedMinutes: upNextEstimatedMinutes,
            todayActiveKcal: calorieSummary.activeKcal.clampedInt(min: 0, max: 500_000),
            todaySteps: (activitySnapshot.steps ?? 0).clampedInt(min: 0, max: 500_000)
        )
    }

    public func publishWidgetSnapshot(now: Date = Date(), to directoryURL: URL? = nil) {
        let snapshot = makeWidgetSnapshot(now: now)
        _ = SharedAppGroup.writeSnapshot(snapshot, to: directoryURL)
        #if canImport(WidgetKit)
        if directoryURL == nil && !Self.isRunningUnitTests {
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }
}
