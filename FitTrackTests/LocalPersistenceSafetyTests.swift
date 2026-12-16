import XCTest
@testable import FitTrack

final class LocalPersistenceSafetyTests: XCTestCase {
    private func makeTempDirectory() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack-persistence-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: dir)
        }
        return dir
    }

    private func makePersistence(directory: URL? = nil) -> LocalPersistence {
        let dir = directory ?? makeTempDirectory()
        let suite = "fittrack.persistence.test.\(UUID().uuidString)"
        addTeardownBlock {
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        return LocalPersistence(baseDirectory: dir, userDefaultsSuiteName: suite)
    }

    private func makeAppData(workoutIDs: [String]) -> AppData {
        var data = SeedData.createEmptyAppData()
        data.workouts = workoutIDs.map { id in
            WorkoutSession(
                id: id,
                title: "Workout \(id)",
                date: "2026-12-15",
                startedAt: "2026-12-15T09:00:00Z",
                durationSec: 1800,
                exercises: [
                    WorkoutExerciseLog(
                        id: "\(id)-e1",
                        exerciseId: "bench-press-barbell",
                        sets: [WorkoutSet(id: "\(id)-s1", weightKg: 80, reps: 8, completed: true)]
                    )
                ]
            )
        }
        return data
    }

    func testSaveAppDataCreatesRotatingBackupWithPreviousValidSnapshot() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)

        let v1 = makeAppData(workoutIDs: ["w1"])
        let v2 = makeAppData(workoutIDs: ["w1", "w2"])

        persistence.saveAppData(v1)
        let primaryURL = dir.appendingPathComponent("\(StorageKeys.appData).json")
        let backupURL = dir.appendingPathComponent("\(StorageKeys.appData).bak.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: primaryURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupURL.path))

        persistence.saveAppData(v2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.path))

        let backupRaw = try String(contentsOf: backupURL, encoding: .utf8)
        let decodedBackup = try AppDataValidator.validateAndParse(backupRaw).get()
        XCTAssertEqual(decodedBackup.workouts.map(\.id), ["w1"])

        let loaded = try XCTUnwrap(persistence.loadAppData())
        XCTAssertEqual(loaded.workouts.map(\.id), ["w1", "w2"])
    }

    func testCorruptPrimaryAppDataAutoRecoversFromBackupAndQuarantinesCorruptFile() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)

        persistence.saveAppData(makeAppData(workoutIDs: ["w-safe"]))
        persistence.saveAppData(makeAppData(workoutIDs: ["w-safe", "w-latest"]))

        let primaryURL = dir.appendingPathComponent("\(StorageKeys.appData).json")
        try "{corrupt json!!!".write(to: primaryURL, atomically: true, encoding: .utf8)

        let outcome = persistence.loadAppDataWithRecovery()
        guard case .recoveredFromBackup(let restored, let quarantinedPath) = outcome else {
            return XCTFail("Expected .recoveredFromBackup, got \(outcome)")
        }

        XCTAssertEqual(restored.workouts.map(\.id), ["w-safe"])
        let qPath = try XCTUnwrap(quarantinedPath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: qPath))
        XCTAssertEqual(try String(contentsOfFile: qPath, encoding: .utf8), "{corrupt json!!!")

        // Primary file should be restored from backup so subsequent loads succeed cleanly.
        let reloaded = try XCTUnwrap(persistence.loadAppData())
        XCTAssertEqual(reloaded.workouts.map(\.id), ["w-safe"])

        let events = persistence.drainBufferedEvents()
        XCTAssertTrue(events.contains(where: { $0.severity == .error && $0.key == StorageKeys.appData }))
        XCTAssertTrue(events.contains(where: { $0.severity == .recovered && $0.key == StorageKeys.appData }))
    }

    func testMissingPrimaryAppDataRecoversFromBackup() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)

        persistence.saveAppData(makeAppData(workoutIDs: ["w1"]))
        persistence.saveAppData(makeAppData(workoutIDs: ["w1", "w2"]))

        let primaryURL = dir.appendingPathComponent("\(StorageKeys.appData).json")
        try FileManager.default.removeItem(at: primaryURL)

        let outcome = persistence.loadAppDataWithRecovery()
        guard case .recoveredFromBackup(let restored, _) = outcome else {
            return XCTFail("Expected .recoveredFromBackup, got \(outcome)")
        }
        XCTAssertEqual(restored.workouts.map(\.id), ["w1"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: primaryURL.path))
    }

    func testCorruptPrimaryAndBackupReturnsCorruptedUnrecoverableAndQuarantinesBoth() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)

        persistence.saveAppData(makeAppData(workoutIDs: ["w1"]))
        persistence.saveAppData(makeAppData(workoutIDs: ["w2"]))

        let primaryURL = dir.appendingPathComponent("\(StorageKeys.appData).json")
        let backupURL = dir.appendingPathComponent("\(StorageKeys.appData).bak.json")
        try "bad-primary".write(to: primaryURL, atomically: true, encoding: .utf8)
        try "bad-backup".write(to: backupURL, atomically: true, encoding: .utf8)

        let outcome = persistence.loadAppDataWithRecovery()
        guard case .corruptedUnrecoverable(let quarantinedPath, let reason) = outcome else {
            return XCTFail("Expected .corruptedUnrecoverable, got \(outcome)")
        }
        XCTAssertNotNil(quarantinedPath)
        XCTAssertFalse(reason.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: primaryURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupURL.path))
        XCTAssertEqual(persistence.storageHealthSummary().quarantinedFileCount, 2)
    }

    func testCorruptPrimaryNeverOverwritesHealthyBackupOnSave() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)

        persistence.saveAppData(makeAppData(workoutIDs: ["w-good-backup"]))
        persistence.saveAppData(makeAppData(workoutIDs: ["w-v2"]))

        // Corrupt primary on disk before another save occurs.
        let primaryURL = dir.appendingPathComponent("\(StorageKeys.appData).json")
        let backupURL = dir.appendingPathComponent("\(StorageKeys.appData).bak.json")
        try "corrupted-before-save".write(to: primaryURL, atomically: true, encoding: .utf8)

        persistence.saveAppData(makeAppData(workoutIDs: ["w-v3"]))

        // Backup must still contain the previous valid snapshot, NOT "corrupted-before-save".
        let backupRaw = try String(contentsOf: backupURL, encoding: .utf8)
        let decodedBackup = try AppDataValidator.validateAndParse(backupRaw).get()
        XCTAssertEqual(decodedBackup.workouts.map(\.id), ["w-good-backup"])
    }

    func testFreshInstallMissingFilesEmitsNoErrorEvents() {
        let persistence = makePersistence()

        XCTAssertEqual(persistence.loadAppDataWithRecovery(), .missing)
        XCTAssertNil(persistence.loadActiveDraft())
        XCTAssertEqual(persistence.loadRoutines().count, RoutineTemplate.defaults.count)
        XCTAssertTrue(persistence.loadPedometerHistory().days.isEmpty)
        XCTAssertEqual(persistence.loadSyncState(), .empty)
        XCTAssertTrue(persistence.drainBufferedEvents().isEmpty)
    }

    func testSaveActiveDraftNilRemovesBothPrimaryAndBackup() {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)

        let draft1 = ActiveWorkoutDraft(title: "Session 1", startedAt: Date(), exercises: [])
        let draft2 = ActiveWorkoutDraft(title: "Session 2", startedAt: Date(), exercises: [])
        persistence.saveActiveDraft(draft1)
        persistence.saveActiveDraft(draft2)

        let primaryURL = dir.appendingPathComponent("\(StorageKeys.activeDraft).json")
        let backupURL = dir.appendingPathComponent("\(StorageKeys.activeDraft).bak.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: primaryURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.path))

        persistence.saveActiveDraft(nil)
        XCTAssertFalse(FileManager.default.fileExists(atPath: primaryURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupURL.path))
        XCTAssertNil(persistence.loadActiveDraft())
    }

    @MainActor
    func testClearAllLocalDataRemovesAppDataBackup() {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)
        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )

        store.saveWorkout(makeAppData(workoutIDs: ["w1"]).workouts[0])
        store.saveWorkout(makeAppData(workoutIDs: ["w2"]).workouts[0])
        XCTAssertTrue(persistence.storageHealthSummary().hasAppDataBackup)

        store.clearAllLocalData()
        XCTAssertFalse(persistence.storageHealthSummary().hasAppDataBackup)
        XCTAssertTrue(store.appData.workouts.isEmpty)
    }

    func testRoutinesAndPedometerAndSyncStateRecoverFromBackup() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)

        // Routines
        let customRoutine = [RoutineTemplate(id: "r-custom", title: "My Split", subtitle: "Custom", ids: ["bench-press-barbell"])]
        persistence.saveRoutines(customRoutine)
        persistence.saveRoutines([RoutineTemplate(id: "r-v2", title: "Split V2", subtitle: "Custom", ids: ["squat-barbell"])])
        try "bad-routines".write(
            to: dir.appendingPathComponent("\(StorageKeys.routines).json"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(persistence.loadRoutines().map(\.id), ["r-custom"])

        // Pedometer
        let p1 = PedometerHistoryPayload(days: ["2026-12-10": PedometerDailyRecord(dateKey: "2026-12-10", steps: 4200)])
        let p2 = PedometerHistoryPayload(days: ["2026-12-10": PedometerDailyRecord(dateKey: "2026-12-10", steps: 8000)])
        persistence.savePedometerHistory(p1)
        persistence.savePedometerHistory(p2)
        try "bad-pedometer".write(
            to: dir.appendingPathComponent("\(StorageKeys.pedometerHistory).json"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(persistence.loadPedometerHistory().days["2026-12-10"]?.steps, 4200)

        // SyncState
        let s1 = PersistedSyncState(accountUID: "uid-1", hasPendingAppDataSync: true, lastLocalAppDataMutationMs: 12345)
        let s2 = PersistedSyncState(accountUID: "uid-2", hasPendingAppDataSync: false, lastLocalAppDataMutationMs: 67890)
        persistence.saveSyncState(s1)
        persistence.saveSyncState(s2)
        try "bad-sync-state".write(
            to: dir.appendingPathComponent("\(StorageKeys.syncState).json"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(persistence.loadSyncState().accountUID, "uid-1")
    }

    func testQuarantineDirectoryPrunesOldFilesToBoundedLimit() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)
        let primaryURL = dir.appendingPathComponent("\(StorageKeys.appData).json")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        for i in 0..<(LocalPersistence.maxQuarantinedFiles + 4) {
            try "corrupt-\(i)".write(to: primaryURL, atomically: true, encoding: .utf8)
            _ = persistence.loadAppDataWithRecovery()
        }

        XCTAssertEqual(persistence.storageHealthSummary().quarantinedFileCount, LocalPersistence.maxQuarantinedFiles)
        XCTAssertEqual(persistence.clearQuarantine(), LocalPersistence.maxQuarantinedFiles)
        XCTAssertEqual(persistence.storageHealthSummary().quarantinedFileCount, 0)
    }

    func testWriteFailureToReadOnlyPathLogsStructuredErrorEvent() throws {
        // Point baseDirectory at an existing regular file so directory creation & writes deterministically fail.
        let parentDir = makeTempDirectory()
        try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
        let blockerFile = parentDir.appendingPathComponent("not-a-directory", isDirectory: false)
        try Data("blocker".utf8).write(to: blockerFile)

        let persistence = makePersistence(directory: blockerFile)
        persistence.saveAppData(makeAppData(workoutIDs: ["w1"]))

        let events = persistence.drainBufferedEvents()
        XCTAssertTrue(events.contains(where: { $0.severity == .error && $0.key == StorageKeys.appData }))
    }

    @MainActor
    func testDataStoreInitSurfacesRecoveryNoticeAndDrainsDiagnosticsEvents() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)

        persistence.saveAppData(makeAppData(workoutIDs: ["w-recovered"]))
        persistence.saveAppData(makeAppData(workoutIDs: ["w-recovered", "w-lost"]))
        try "corrupt".write(
            to: dir.appendingPathComponent("\(StorageKeys.appData).json"),
            atomically: true,
            encoding: .utf8
        )

        let diagnostics = DiagnosticsLog()
        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: diagnostics
        )

        XCTAssertEqual(store.appData.workouts.map(\.id), ["w-recovered"])
        XCTAssertEqual(store.persistenceNotice, .recoveredFromBackup(workoutCount: 1))
        XCTAssertTrue(diagnostics.entries.contains(where: { $0.source == "persistence.error" }))
        XCTAssertTrue(diagnostics.entries.contains(where: { $0.source == "persistence.recovered" }))
    }

    @MainActor
    func testDataStoreInitCorruptedUnrecoverableSurfacesNoticeWithoutForcingOnboarding() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)
        persistence.saveOnboardingCompleted(true)

        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "corrupt-only-primary".write(
            to: dir.appendingPathComponent("\(StorageKeys.appData).json"),
            atomically: true,
            encoding: .utf8
        )

        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )

        XCTAssertTrue(store.appData.workouts.isEmpty)
        XCTAssertFalse(store.needsOnboarding)
        if case .corruptedUnrecoverable(let fileName) = store.persistenceNotice {
            XCTAssertNotNil(fileName)
        } else {
            XCTFail("Expected .corruptedUnrecoverable notice, got \(String(describing: store.persistenceNotice))")
        }
    }

    func testStorageHealthSummaryReportsSizesBackupAndQuarantineCount() throws {
        let dir = makeTempDirectory()
        let persistence = makePersistence(directory: dir)

        let initial = persistence.storageHealthSummary()
        XCTAssertNil(initial.primaryAppDataBytes)
        XCTAssertFalse(initial.hasAppDataBackup)
        XCTAssertEqual(initial.quarantinedFileCount, 0)

        persistence.saveAppData(makeAppData(workoutIDs: ["w1"]))
        persistence.saveAppData(makeAppData(workoutIDs: ["w1", "w2"]))

        let afterTwoSaves = persistence.storageHealthSummary()
        XCTAssertGreaterThan(afterTwoSaves.primaryAppDataBytes ?? 0, 0)
        XCTAssertTrue(afterTwoSaves.hasAppDataBackup)
        XCTAssertNotNil(afterTwoSaves.appDataBackupModifiedAt)
        XCTAssertEqual(afterTwoSaves.quarantinedFileCount, 0)
    }

    func testStorageHealthSummaryCloudPayloadQuotaThresholds() {
        let empty = LocalStorageHealthSummary(
            primaryAppDataBytes: nil,
            hasAppDataBackup: false,
            appDataBackupModifiedAt: nil,
            quarantinedFileCount: 0
        )
        XCTAssertEqual(empty.cloudPayloadUsageRatio, 0)
        XCTAssertFalse(empty.isApproachingCloudLimit)
        XCTAssertFalse(empty.exceedsCloudLimit)

        let half = LocalStorageHealthSummary(
            primaryAppDataBytes: 500_000,
            hasAppDataBackup: true,
            appDataBackupModifiedAt: nil,
            quarantinedFileCount: 0
        )
        XCTAssertEqual(half.cloudPayloadUsageRatio, 0.5, accuracy: 0.0001)
        XCTAssertFalse(half.isApproachingCloudLimit)
        XCTAssertFalse(half.exceedsCloudLimit)

        let warning = LocalStorageHealthSummary(
            primaryAppDataBytes: 700_000,
            hasAppDataBackup: true,
            appDataBackupModifiedAt: nil,
            quarantinedFileCount: 0
        )
        XCTAssertEqual(warning.cloudPayloadUsageRatio, 0.7, accuracy: 0.0001)
        XCTAssertTrue(warning.isApproachingCloudLimit)
        XCTAssertFalse(warning.exceedsCloudLimit)

        let over = LocalStorageHealthSummary(
            primaryAppDataBytes: 1_000_000,
            hasAppDataBackup: true,
            appDataBackupModifiedAt: nil,
            quarantinedFileCount: 0
        )
        XCTAssertEqual(over.cloudPayloadUsageRatio, 1.0, accuracy: 0.0001)
        XCTAssertTrue(over.isApproachingCloudLimit)
        XCTAssertTrue(over.exceedsCloudLimit)
    }
}
