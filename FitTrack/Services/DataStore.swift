import Foundation
import Observation
#if canImport(WidgetKit)
import WidgetKit
#endif

@MainActor
@Observable
public final class DataStore {
    public private(set) var appData: AppData
    public private(set) var unitPreferences: UnitPreferences
    public var appearance: AppAppearance {
        didSet { persistence.saveAppearance(appearance) }
    }
    public var appLanguage: AppLanguage {
        didSet {
            persistence.saveAppLanguage(appLanguage)
            restTimer.registerNotificationCategories(locale: resolvedLocale)
            syncLiveActivity()
            publishWidgetSnapshot()
        }
    }
    public var resolvedLocale: Locale {
        AppLocalization.locale(for: appLanguage)
    }
    public var effectiveLanguageCode: String {
        AppLocalization.effectiveLanguageCode(for: appLanguage)
    }
    public var activeDraft: ActiveWorkoutDraft? {
        didSet {
            persistence.saveActiveDraft(activeDraft)
            syncLiveActivity()
            publishWidgetSnapshot()
        }
    }
    public private(set) var routines: [RoutineTemplate]
    public private(set) var activeProgramState: ActiveProgramState?
    public private(set) var programCoachState: ProgramCoachState
    public private(set) var programExerciseOverrides: [String: [String: String]]
    public private(set) var injuryProfile: InjuryProfile
    public private(set) var userProfile: UserProfile
    public private(set) var homeBentoItems: [HomeBentoItem]
    public private(set) var onboardingCompleted: Bool
    public private(set) var lastOnboardingSurvey: OnboardingSurveyInput?

    public var needsOnboarding: Bool { !onboardingCompleted }

    public private(set) var cloudUserUID: String?
    public private(set) var cloudUserEmail: String?
    public var lastSyncDate: Date? { syncCoordinator.lastSuccessfulSyncDate }
    public var syncStatus: CloudSyncStatus { syncCoordinator.status }
    public var hasPendingCloudSync: Bool { syncCoordinator.hasPendingChanges }
    public var completedCelebrationSession: WorkoutSession?
    public var completedCelebrationContext: CompletedWorkoutContext?
    public var pendingNavigationTab: FitTrackTab?
    public var persistenceNotice: PersistenceRecoveryNotice?
    public var storageHealthSummary: LocalStorageHealthSummary { persistence.storageHealthSummary() }

    public let persistence: LocalPersistence
    public let syncService: any CloudSyncTransport
    public private(set) var syncCoordinator: SyncCoordinator!
    public let audioManager: AudioManager
    public let restTimer: RestTimerManager
    public let liveActivityManager: WorkoutLiveActivityManager
    public let diagnostics: DiagnosticsLog
    public let updateChecker: UpdateCheckerService
    public let healthKit: HealthKitManager
    public let pedometer: PedometerManager
    public let spotify: SpotifyRemoteManager
    public let workoutMusic: WorkoutMusicManager

    public var isFirebaseConfigured: Bool { syncService.isConfigured }

    private var isSyncingRestMetadata = false

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    public convenience init() {
        let persistence = LocalPersistence()
        let audio = AudioManager(persistence: persistence)
        self.init(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            audioManager: audio,
            restTimer: RestTimerManager(audioManager: audio),
            liveActivityManager: WorkoutLiveActivityManager(),
            diagnostics: DiagnosticsLog()
        )
    }

    public init(
        persistence: LocalPersistence,
        syncService: any CloudSyncTransport,
        audioManager: AudioManager? = nil,
        restTimer: RestTimerManager? = nil,
        liveActivityManager: WorkoutLiveActivityManager? = nil,
        diagnostics: DiagnosticsLog,
        updateChecker: UpdateCheckerService? = nil,
        healthKit: HealthKitManager? = nil,
        pedometer: PedometerManager? = nil,
        spotify: SpotifyRemoteManager? = nil,
        workoutMusic: WorkoutMusicManager? = nil,
        syncDebounceDuration: Duration = .milliseconds(350),
        syncRetryDelays: [Duration] = [.seconds(5), .seconds(15), .seconds(45)],
        enableSyncNetworkMonitor: Bool? = nil
    ) {
        self.persistence = persistence
        self.syncService = syncService
        let audio = audioManager ?? AudioManager(persistence: persistence)
        self.audioManager = audio
        self.restTimer = restTimer ?? RestTimerManager(audioManager: audio)
        self.liveActivityManager = liveActivityManager ?? WorkoutLiveActivityManager()
        self.diagnostics = diagnostics
        self.updateChecker = updateChecker ?? UpdateCheckerService()
        self.healthKit = healthKit ?? HealthKitManager()
        self.pedometer = pedometer ?? PedometerManager(persistence: persistence)
        let spotifyManager = spotify ?? SpotifyRemoteManager()
        self.spotify = spotifyManager
        self.workoutMusic = workoutMusic ?? WorkoutMusicManager(persistence: persistence, spotify: spotifyManager)

        let prepareLoadedAppData: (AppData) -> AppData = { saved in
            let deletedIDs = persistence.loadDeletedDefaultExerciseIDs()
            let merged = SeedData.mergingMissingDefaultExercises(into: saved.exercises, excludedIDs: deletedIDs)
            let finalData: AppData
            if merged.addedCount > 0 {
                var updated = saved
                updated.exercises = merged.exercises
                persistence.saveAppData(updated)
                finalData = updated
            } else {
                finalData = saved
            }
            if !persistence.loadOnboardingCompleted() {
                persistence.saveOnboardingCompleted(true)
            }
            return finalData
        }

        switch persistence.loadAppDataWithRecovery() {
        case .loaded(let saved):
            self.appData = prepareLoadedAppData(saved)
            self.onboardingCompleted = true
        case .recoveredFromBackup(let restored, _):
            let finalData = prepareLoadedAppData(restored)
            self.appData = finalData
            self.onboardingCompleted = true
            self.persistenceNotice = .recoveredFromBackup(workoutCount: finalData.workouts.count)
        case .corruptedUnrecoverable(let quarantinedPath, _):
            self.appData = SeedData.createEmptyAppData()
            self.onboardingCompleted = persistence.loadOnboardingCompleted()
            self.persistenceNotice = .corruptedUnrecoverable(
                quarantinedFileName: quarantinedPath.map { URL(fileURLWithPath: $0).lastPathComponent }
            )
        case .missing:
            self.appData = SeedData.createEmptyAppData()
            self.onboardingCompleted = persistence.loadOnboardingCompleted()
        }

        self.lastOnboardingSurvey = persistence.loadOnboardingSurvey()

        self.unitPreferences = persistence.loadUnitPreferences()
        self.appearance = persistence.loadAppearance()
        self.appLanguage = persistence.loadAppLanguage()
        self.routines = persistence.loadRoutines()
        self.activeProgramState = persistence.loadActiveProgramState()
        self.programCoachState = persistence.loadProgramCoachState()
        self.programExerciseOverrides = persistence.loadProgramExerciseOverrides()
        self.injuryProfile = persistence.loadInjuryProfile()
        self.userProfile = persistence.loadUserProfile()
        self.homeBentoItems = persistence.loadHomeBentoLayout()
        var restoredDraft = persistence.loadActiveDraft()
        if var existing = restoredDraft, let savedEnd = existing.restEndDate, savedEnd <= Date() {
            existing.lastRestExpiredAt = savedEnd
            existing.restEndDate = nil
            restoredDraft = existing
            persistence.saveActiveDraft(existing)
        }
        self.activeDraft = restoredDraft
        if let restoredDraft {
            self.restTimer.restore(
                endDate: restoredDraft.restEndDate,
                totalSeconds: restoredDraft.restTotalSec,
                exerciseName: restoredDraft.restExerciseName
            )
        }

        self.syncCoordinator = nil
        self.syncCoordinator = SyncCoordinator(
            transport: syncService,
            persistence: persistence,
            diagnostics: diagnostics,
            debounceDuration: syncDebounceDuration,
            retryDelays: syncRetryDelays,
            enableNetworkMonitor: enableSyncNetworkMonitor ?? !Self.isRunningUnitTests,
            readAppData: { [weak self] in
                self?.appData ?? SeedData.createEmptyAppData()
            },
            readUnitPreferences: { [weak self] in
                self?.unitPreferences ?? .default
            },
            readPedometerPayload: { [weak self] in
                self?.pedometer.historyPayload ?? PedometerHistoryPayload()
            }
        )

        self.restTimer.registerNotificationCategories(locale: AppLocalization.locale(for: self.appLanguage))
        self.restTimer.onStateChanged = { [weak self] in
            self?.handleRestTimerStateChanged()
        }

        for event in persistence.drainBufferedEvents() {
            diagnostics.record(source: event.diagnosticSource, message: event.diagnosticMessage)
        }
        let diagnosticsLog = self.diagnostics
        persistence.attachEventHandler { event in
            Task { @MainActor in
                diagnosticsLog.record(source: event.diagnosticSource, message: event.diagnosticMessage)
            }
        }

        self.syncLiveActivity()
        self.publishWidgetSnapshot()
    }

    public func bootstrapCloudSync() {
        syncService.configureIfAvailable()
        syncCoordinator.refreshConfigurationStatus()
        syncService.startAuthListener { [weak self] uid, email in
            guard let self else { return }
            self.cloudUserUID = uid
            self.cloudUserEmail = email
            self.syncService.stopAllSubscriptions()
            self.syncCoordinator.handleAuthChange(uid: uid)

            guard let uid else { return }
            self.syncService.subscribeCloudData(
                uid: uid,
                key: StorageKeys.appData,
                onRemoteUpdate: { [weak self] doc in
                    self?.applyRemoteAppData(
                        doc.value,
                        updatedAtMs: doc.updatedAtMs,
                        isFromCache: doc.isFromCache
                    )
                },
                onError: { [weak self] message in
                    self?.syncCoordinator.recordListenerError(key: StorageKeys.appData, message: message)
                }
            )
            self.syncService.subscribeCloudData(
                uid: uid,
                key: StorageKeys.unitPreferences,
                onRemoteUpdate: { [weak self] doc in
                    self?.applyRemoteUnitPreferences(doc.value)
                },
                onError: { [weak self] message in
                    self?.syncCoordinator.recordListenerError(key: StorageKeys.unitPreferences, message: message)
                }
            )
            self.syncService.subscribeCloudData(
                uid: uid,
                key: StorageKeys.pedometerHistory,
                onRemoteUpdate: { [weak self] doc in
                    self?.applyRemotePedometerHistory(doc.value, updatedAtMs: doc.updatedAtMs, isFromCache: doc.isFromCache)
                },
                onError: { [weak self] message in
                    self?.syncCoordinator.recordListenerError(key: StorageKeys.pedometerHistory, message: message)
                }
            )
        }
    }

    public func flushPendingCloudSyncIfNeeded() {
        syncCoordinator.flushIfNeeded(immediate: true)
    }

    // MARK: - Remote Hydration (Never echoes back via commitLocalAppData)

    public func applyRemoteAppData(
        _ remoteJSON: String,
        updatedAtMs: Int64? = nil,
        isFromCache: Bool = false
    ) {
        let deletedIDs = persistence.loadDeletedDefaultExerciseIDs()
        let doc = RemoteCloudDocument(value: remoteJSON, updatedAtMs: updatedAtMs, isFromCache: isFromCache)
        guard let result = syncCoordinator.processRemoteAppData(
            doc,
            currentLocal: appData,
            deletedDefaultExerciseIDs: deletedIDs
        ) else {
            return
        }

        if result.localChanged {
            appData = result.merged
            persistence.saveAppData(result.merged)
            if !onboardingCompleted && (!result.merged.workouts.isEmpty || !result.merged.bodyweight.isEmpty || !result.merged.measurements.isEmpty) {
                onboardingCompleted = true
                persistence.saveOnboardingCompleted(true)
            }
            publishWidgetSnapshot()
        }
    }

    public func applyRemoteUnitPreferences(_ remoteJSON: String) {
        guard let data = remoteJSON.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(UnitPreferences.self, from: data) else {
            return
        }
        guard decoded != unitPreferences else { return }
        unitPreferences = decoded
        persistence.saveUnitPreferences(decoded)
    }

    public func applyRemotePedometerHistory(
        _ remoteJSON: String,
        updatedAtMs: Int64? = nil,
        isFromCache: Bool = false
    ) {
        let doc = RemoteCloudDocument(value: remoteJSON, updatedAtMs: updatedAtMs, isFromCache: isFromCache)
        guard syncCoordinator.isNewerOrFreshPedometerSnapshot(doc) else { return }
        _ = pedometer.applyRemoteHistoryJSON(remoteJSON)
    }

    // MARK: - Local Mutations + Cloud Push

    private func commitLocalAppData(_ mutate: (inout AppData) -> Void) {
        var next = appData
        mutate(&next)
        appData = next
        persistence.saveAppData(next)
        publishWidgetSnapshot()
        syncCoordinator.markAppDataDirty()
    }

    public func updateUnitPreferences(_ next: UnitPreferences) {
        unitPreferences = next
        persistence.saveUnitPreferences(next)
        syncLiveActivity()
        syncCoordinator.markUnitPreferencesDirty()
    }

    // MARK: - Auth Actions

    public func signIn(email: String, password: String) async throws {
        let user = try await syncService.signIn(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
        cloudUserUID = user.uid
        cloudUserEmail = user.email
    }

    public func registerAndUpload(email: String, password: String) async throws {
        let user = try await syncService.register(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
        cloudUserUID = user.uid
        cloudUserEmail = user.email
        syncCoordinator.handleAuthChange(uid: user.uid)
        try await syncCoordinator.flushManualSync()
    }

    public func pushManualSync() async throws {
        try await syncCoordinator.flushManualSync()
    }

    public func signOut() throws {
        try syncService.signOut()
        cloudUserUID = nil
        cloudUserEmail = nil
        syncCoordinator.handleAuthChange(uid: nil)
    }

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
        persistence.saveDeletedDefaultExerciseIDs([])
        programCoachState = .empty
        persistence.saveProgramCoachState(.empty)
        programExerciseOverrides = [:]
        persistence.saveProgramExerciseOverrides([:])
        injuryProfile = .none
        persistence.saveInjuryProfile(.none)
        if cloudUserUID == nil {
            syncCoordinator.handleSignedOutLocalReset()
        }
        commitLocalAppData { data in
            data = SeedData.createEmptyAppData()
        }
        persistence.clearBackup(forKey: StorageKeys.appData)
        activeDraft = nil
        restTimer.clear()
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

    // MARK: - Active Workout Draft & Routines

    public func startEmptyWorkout() {
        audioManager.configureAudioSession()
        activeDraft = ActiveWorkoutDraft(title: L10n.string("Quick Workout"), startedAt: Date(), exercises: [])
    }

    public func startRoutine(
        title: String,
        exerciseIDs: [String],
        prescriptions: [ProgramExercisePrescription]? = nil,
        programId: String? = nil,
        programDayId: String? = nil,
        routineId: String? = nil
    ) {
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
            let isTreadmill = CardioMetricsEngine.supportsTreadmillMetrics(for: def)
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
            routineId: routineId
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
            programDayId: day.id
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
                id: "set_\(nowMs)_0",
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
                WorkoutSet(id: "set_\(nowMs)_\(idx)", weightKg: 0, reps: targetReps, completed: false)
            }
        case .strength:
            let baseReps = prescription?.defaultRepsValue ?? 10
            let targetReps = coachAdjustment?.adjustedReps(baseReps: baseReps, kind: .strength) ?? baseReps
            let targetWeight = coachAdjustment?.adjustedWeightKg(baseWeightKg: 20, kind: .strength) ?? 20
            return (0..<targetCount).map { idx in
                WorkoutSet(id: "set_\(nowMs)_\(idx)", weightKg: targetWeight, reps: targetReps, completed: false)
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
            draft.exercises[idx].countTowardDailySteps = CardioMetricsEngine.supportsTreadmillMetrics(for: newExercise) ? true : nil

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

    private func swappedPrescription(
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

    private func applyRestTimerMetadata(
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
                if isHighEffort,
                   !draft.countedHighEffortSetIDs.contains(targetSet.id),
                   LiveWorkoutCoachEngine.isFirstHalfOfSession(draft: draft, exercises: appData.exercises) {
                    draft.highEffortEarlyCount += 1
                    draft.countedHighEffortSetIDs.append(targetSet.id)
                }

                draft.lastSetCompletedAt = now
                draft.lastRestExpiredAt = nil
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
                syncRestTimerMetadataToDraft(now: now)
            } else {
                syncLiveActivity(now: now)
            }
        } else {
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

        if nextSet.completed {
            let kind = def?.kind ?? .strength
            if LiveWorkoutCoachEngine.isWorkingSet(nextSet, kind: kind) {
                let isHighEffort = (nextSet.setType == .failure) || ((nextSet.rpe ?? 0) >= 9.5)
                if isHighEffort,
                   !draft.countedHighEffortSetIDs.contains(nextSet.id),
                   LiveWorkoutCoachEngine.isFirstHalfOfSession(draft: draft, exercises: appData.exercises) {
                    draft.highEffortEarlyCount += 1
                    draft.countedHighEffortSetIDs.append(nextSet.id)
                }

                if let newRPE = nextSet.rpe, newRPE > 6.5, (prevSet.rpe ?? 0) <= 6.5 {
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
            if draft.exercises.count > 1,
               let dropIdx = draft.exercises.lastIndex(where: { !$0.sets.contains(where: \.completed) }) {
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
        let latestBw = userProfile.currentWeightKg ?? appData.bodyweight.first?.weightKg ?? 75.0
        addBodyweight(BodyweightEntry(id: "bw_\(Int(now.timeIntervalSince1970 * 1000))", date: DateKey.format(now), weightKg: latestBw))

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

    private func resolvedBaseProgramAdaptation(for programId: String) -> AdaptedProgramResult? {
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
        var updatedProgram = baseResult.program
        updatedProgram.days = updatedProgram.days.map { day in
            var updatedDay = day
            updatedDay.prescriptions = day.prescriptions.enumerated().map { idx, rx in
                guard let replacementID = overrides[rx.exerciseId],
                      let replacementDef = exMap[replacementID] else {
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
            if let base = ProgramCatalog.program(id: state.programId),
               isProgramImported(base),
               let adapted = resolvedProgram(id: state.programId) {
                _ = importProgramToRoutines(adapted)
            }
        }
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
        Task { @MainActor [weak self] in
            guard let self else { return }
            if await self.pedometer.handleEnteredBackground() {
                self.pushPedometerHistoryToCloudIfSignedIn()
            }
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
            workoutMetricsByID: healthKit.workoutMetricsByID
        )
    }

    public func workoutCalorieEstimate(for session: WorkoutSession) -> WorkoutCalorieEstimate {
        CalorieEngine.estimateWorkoutBurn(
            session: session,
            exercises: appData.exercises,
            biometrics: resolvedBiometrics(),
            healthMetrics: healthKit.workoutMetricsByID[session.id]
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

    private func handleRestTimerStateChanged() {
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
            todayActiveKcal: Int(calorieSummary.activeKcal.rounded()),
            todaySteps: Int((activitySnapshot.steps ?? 0).rounded())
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
