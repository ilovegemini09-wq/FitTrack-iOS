import Foundation
import Observation
#if canImport(WidgetKit)
import WidgetKit
#endif

public struct InjurySwappedPair: Equatable, Hashable, Sendable {
    public let fromExerciseId: String
    public let fromName: String
    public let toExerciseId: String
    public let toName: String

    public init(fromExerciseId: String, fromName: String, toExerciseId: String, toName: String) {
        self.fromExerciseId = fromExerciseId
        self.fromName = fromName
        self.toExerciseId = toExerciseId
        self.toName = toName
    }
}

public struct InjuryAdaptationNotice: Equatable, Sendable {
    public let swappedPairs: [InjurySwappedPair]
    public let flaggedStartedNames: [String]
    public let gentleAdjustedCount: Int
    public let restoredCount: Int
    public let areasLabel: String

    public init(
        swappedPairs: [InjurySwappedPair] = [],
        flaggedStartedNames: [String] = [],
        gentleAdjustedCount: Int = 0,
        restoredCount: Int = 0,
        areasLabel: String = ""
    ) {
        self.swappedPairs = swappedPairs
        self.flaggedStartedNames = flaggedStartedNames
        self.gentleAdjustedCount = gentleAdjustedCount
        self.restoredCount = restoredCount
        self.areasLabel = areasLabel
    }

    public var hasContent: Bool {
        !swappedPairs.isEmpty || !flaggedStartedNames.isEmpty || gentleAdjustedCount > 0 || restoredCount > 0
    }
}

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
            let widgetKeyChanged = (oldValue != nil) != (activeDraft != nil) || oldValue?.title != activeDraft?.title
            if widgetKeyChanged {
                publishWidgetSnapshot()
            }
        }
    }
    public internal(set) var routines: [RoutineTemplate]
    public internal(set) var activeProgramState: ActiveProgramState?
    public internal(set) var programCoachState: ProgramCoachState
    public internal(set) var programExerciseOverrides: [String: [String: String]]
    public internal(set) var injuryProfile: InjuryProfile
    public internal(set) var lastInjuryAdaptationNotice: InjuryAdaptationNotice?
    public internal(set) var userProfile: UserProfile
    public internal(set) var homeBentoItems: [HomeBentoItem]
    public internal(set) var onboardingCompleted: Bool
    public internal(set) var lastOnboardingSurvey: OnboardingSurveyInput?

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
    public let contentUpdater: ContentUpdateService
    public var contentRevision: Int = 0
    public let healthKit: HealthKitManager
    public let pedometer: PedometerManager
    public let spotify: SpotifyRemoteManager
    public let workoutMusic: WorkoutMusicManager
    public let crashReporting: CrashReportingService

    public var isFirebaseConfigured: Bool { syncService.isConfigured }

    var isSyncingRestMetadata = false

    static var isRunningUnitTests: Bool {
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
            diagnostics: DiagnosticsLog(storageURL: persistence.diagnosticsLogURL)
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
        contentUpdater: ContentUpdateService? = nil,
        healthKit: HealthKitManager? = nil,
        pedometer: PedometerManager? = nil,
        spotify: SpotifyRemoteManager? = nil,
        workoutMusic: WorkoutMusicManager? = nil,
        syncDebounceDuration: Duration = .milliseconds(350),
        syncRetryDelays: [Duration] = [.seconds(5), .seconds(15), .seconds(45)],
        enableSyncNetworkMonitor: Bool? = nil,
        crashReporting: CrashReportingService? = nil
    ) {
        self.persistence = persistence
        self.syncService = syncService
        let audio = audioManager ?? AudioManager(persistence: persistence)
        self.audioManager = audio
        self.restTimer = restTimer ?? RestTimerManager(audioManager: audio)
        self.liveActivityManager = liveActivityManager ?? WorkoutLiveActivityManager()
        self.diagnostics = diagnostics
        self.updateChecker = updateChecker ?? UpdateCheckerService()
        self.contentUpdater = contentUpdater ?? ContentUpdateService()
        self.healthKit = healthKit ?? HealthKitManager()
        self.pedometer = pedometer ?? PedometerManager(persistence: persistence)
        let spotifyManager = spotify ?? SpotifyRemoteManager()
        self.spotify = spotifyManager
        self.workoutMusic = workoutMusic ?? WorkoutMusicManager(persistence: persistence, spotify: spotifyManager)
        self.crashReporting = crashReporting ?? CrashReportingService(
            persistence: persistence,
            diagnostics: diagnostics,
            enableMetricKit: !Self.isRunningUnitTests
        )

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
        self.restTimer.canExtendFromNotification = { [weak self] in
            self?.activeDraft != nil
        }
        self.restTimer.onStateChanged = { [weak self] in
            self?.handleRestTimerStateChanged()
        }

        let crashReportingService = self.crashReporting
        diagnostics.onRecord = { entry in
            crashReportingService.handleDiagnosticEntry(entry)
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

        self.crashReporting.updateContext(
            syncStatus: self.syncCoordinator.status,
            workoutCount: self.appData.workouts.count,
            hasPendingSync: self.syncCoordinator.hasPendingChanges,
            languageCode: self.effectiveLanguageCode
        )

        let diag = self.diagnostics
        let forwardDiagnostic: @MainActor @Sendable (DiagnosticSeverity, String, String, String, Int) -> Void = { severity, source, message, file, line in
            diag.record(source: source, message: message, severity: severity, file: file, line: line)
        }
        self.audioManager.onDiagnostic = forwardDiagnostic
        self.restTimer.onDiagnostic = forwardDiagnostic
        self.updateChecker.onDiagnostic = forwardDiagnostic
        self.contentUpdater.onDiagnostic = forwardDiagnostic
        self.contentUpdater.onContentApplied = { [weak self] in
            guard let self else { return }
            let deletedIDs = self.persistence.loadDeletedDefaultExerciseIDs()
            let merged = SeedData.mergingMissingDefaultExercises(into: self.appData.exercises, excludedIDs: deletedIDs)
            if merged.addedCount > 0 {
                self.appData.exercises = merged.exercises
                self.persistence.saveAppData(self.appData)
            }
            self.contentRevision += 1
        }
        self.healthKit.onDiagnostic = forwardDiagnostic
        self.pedometer.onDiagnostic = forwardDiagnostic
        self.spotify.onDiagnostic = forwardDiagnostic
        self.liveActivityManager.onDiagnostic = forwardDiagnostic

        if !Self.isRunningUnitTests {
            diag.record(
                source: "app.lifecycle",
                message: "Launched \(self.updateChecker.installedDisplayVersion)",
                severity: .info
            )
        }

        self.syncLiveActivity()
        self.publishWidgetSnapshot()
    }

    public func bootstrapCloudSync() {
        syncService.configureIfAvailable()
        crashReporting.configureIfFirebaseReady()
        syncCoordinator.refreshConfigurationStatus()
        syncService.startAuthListener { [weak self] uid, email in
            guard let self else { return }
            self.cloudUserUID = uid
            self.cloudUserEmail = email
            self.syncService.stopAllSubscriptions()
            let didSwitchAccount = self.syncCoordinator.handleAuthChange(uid: uid)
            if didSwitchAccount {
                self.resetLocalUserScopedDataForAccountSwitch()
            }
            self.crashReporting.setUserID(uid)
            self.crashReporting.updateContext(
                syncStatus: self.syncCoordinator.status,
                workoutCount: self.appData.workouts.count,
                hasPendingSync: self.syncCoordinator.hasPendingChanges,
                languageCode: self.effectiveLanguageCode
            )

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
        guard let data = remoteJSON.data(using: .utf8) else {
            diagnostics.record(source: "firestore.remote", message: "Remote UnitPreferences was not valid UTF-8.")
            return
        }
        let decoded: UnitPreferences
        do {
            decoded = try JSONDecoder().decode(UnitPreferences.self, from: data)
        } catch {
            diagnostics.record(
                source: "firestore.remote",
                message: "Skipped invalid remote UnitPreferences: \(error.localizedDescription)"
            )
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

    func commitLocalAppData(_ mutate: (inout AppData) -> Void) {
        var next = appData
        mutate(&next)
        appData = next
        persistence.saveAppData(next)
        publishWidgetSnapshot()
        syncCoordinator.markAppDataDirty()
        crashReporting.updateContext(
            syncStatus: syncCoordinator.status,
            workoutCount: next.workouts.count,
            hasPendingSync: syncCoordinator.hasPendingChanges,
            languageCode: effectiveLanguageCode
        )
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
        let didSwitchAccount = syncCoordinator.handleAuthChange(uid: user.uid)
        if didSwitchAccount {
            resetLocalUserScopedDataForAccountSwitch()
        }
        try await syncCoordinator.flushManualSync()
    }

    func clearCloudSessionForLocalReset() {
        if cloudUserUID != nil {
            syncService.stopAllSubscriptions()
            try? syncService.signOut()
            cloudUserUID = nil
            cloudUserEmail = nil
            crashReporting.setUserID(nil)
        }
        syncCoordinator.handleSignedOutLocalReset()
    }

    func replaceLocalAppDataWithoutCloudSync(_ next: AppData) {
        appData = next
        persistence.saveAppData(next)
    }

    public func dismissInjuryAdaptationNotice() {
        lastInjuryAdaptationNotice = nil
    }

    private func resetLocalUserScopedDataForAccountSwitch() {
        let empty = SeedData.createEmptyAppData()
        appData = empty
        persistence.saveAppData(empty)
        persistence.clearBackup(forKey: StorageKeys.appData)
        persistence.saveDeletedDefaultExerciseIDs([])
        pedometer.clearLocalHistory()
        activeProgramState = nil
        persistence.saveActiveProgramState(nil)
        programCoachState = .empty
        persistence.saveProgramCoachState(.empty)
        programExerciseOverrides = [:]
        persistence.saveProgramExerciseOverrides([:])
        injuryProfile = .none
        persistence.saveInjuryProfile(.none)
        lastInjuryAdaptationNotice = nil
        activeDraft = nil
        restTimer.clear()
        publishWidgetSnapshot()
    }

    public func pushManualSync() async throws {
        try await syncCoordinator.flushManualSync()
    }

    public func signOut() throws {
        try syncService.signOut()
        cloudUserUID = nil
        cloudUserEmail = nil
        syncCoordinator.handleAuthChange(uid: nil)
        crashReporting.setUserID(nil)
    }

    public var supportID: String {
        BugReportGenerator.makeSupportID(uid: cloudUserUID, sessionID: diagnostics.sessionID)
    }

    public func makeBugReportSnapshot(userNote: String? = nil) -> BugReportSnapshot {
        let bundle = Bundle.main
        let version = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? updateChecker.installedVersion
        let build = bundle.infoDictionary?["CFBundleVersion"] as? String ?? updateChecker.installedBuild
        let bundleID = bundle.bundleIdentifier ?? "com.minh.fittrack.native"
        return BugReportSnapshot(
            appVersion: version,
            buildNumber: build,
            bundleID: bundleID,
            appLanguage: effectiveLanguageCode,
            currentSessionID: diagnostics.sessionID,
            supportID: supportID,
            isFirebaseConfigured: isFirebaseConfigured,
            syncStatusLabel: syncStatusLabelForReport(syncStatus),
            hasPendingSync: hasPendingCloudSync,
            crashReportingStatus: crashReporting.statusText(locale: resolvedLocale),
            storageHealth: storageHealthSummary,
            workoutCount: appData.workouts.count,
            exerciseCount: appData.exercises.count,
            bodyweightCount: appData.bodyweight.count,
            hasActiveDraft: activeDraft != nil,
            userNote: userNote,
            entries: diagnostics.entries
        )
    }

    public func buildBugReportText(userNote: String? = nil) -> String {
        BugReportGenerator.renderMarkdown(from: makeBugReportSnapshot(userNote: userNote))
    }

    private func syncStatusLabelForReport(_ status: CloudSyncStatus) -> String {
        switch status {
        case .disabled: return "disabled"
        case .signedOut: return "signed_out"
        case .synced: return "synced"
        case .syncing: return "syncing"
        case .pendingOffline: return "pending_offline"
        case .error(let msg): return "error: \(msg)"
        }
    }


}
