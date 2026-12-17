import XCTest
@testable import FitTrack

@MainActor
final class MockCloudSyncTransport: CloudSyncTransport {
    struct PushRecord: Equatable {
        let uid: String
        let key: String
        let jsonValue: String
        let updatedAtMs: Int64
    }

    var isConfigured: Bool = true
    private var authHandler: (@MainActor (String?, String?) -> Void)?
    private var remoteHandlers: [String: @MainActor (RemoteCloudDocument) -> Void] = [:]
    private var errorHandlers: [String: @MainActor (String) -> Void] = [:]

    private(set) var pushHistory: [PushRecord] = []
    private(set) var inFlightPushCount: Int = 0
    private(set) var maxConcurrentPushCount: Int = 0

    var nextPushError: Error?
    var alwaysFailPushError: Error?

    private var pushGateContinuations: [CheckedContinuation<Void, Never>] = []
    var holdAllPushes: Bool = false

    func configureIfAvailable() {}

    func startAuthListener(onChange: @escaping @MainActor (String?, String?) -> Void) {
        authHandler = onChange
    }

    func simulateAuth(uid: String?, email: String? = nil) {
        authHandler?(uid, email)
    }

    func signIn(email: String, password: String) async throws -> (uid: String, email: String?) {
        let uid = "uid-\(email)"
        authHandler?(uid, email)
        return (uid, email)
    }

    func register(email: String, password: String) async throws -> (uid: String, email: String?) {
        let uid = "uid-\(email)"
        authHandler?(uid, email)
        return (uid, email)
    }

    func signOut() throws {
        stopAllSubscriptions()
        authHandler?(nil, nil)
    }

    func pushCloudData(uid: String, key: String, jsonValue: String, updatedAtMs: Int64) async throws {
        inFlightPushCount += 1
        maxConcurrentPushCount = max(maxConcurrentPushCount, inFlightPushCount)
        defer { inFlightPushCount -= 1 }

        if holdAllPushes {
            await withCheckedContinuation { continuation in
                pushGateContinuations.append(continuation)
            }
        }

        if let err = alwaysFailPushError {
            throw err
        }
        if let err = nextPushError {
            nextPushError = nil
            throw err
        }

        pushHistory.append(PushRecord(uid: uid, key: key, jsonValue: jsonValue, updatedAtMs: updatedAtMs))
    }

    func releaseNextHeldPush() {
        guard !pushGateContinuations.isEmpty else { return }
        let cont = pushGateContinuations.removeFirst()
        cont.resume()
    }

    func releaseAllHeldPushes() {
        holdAllPushes = false
        let all = pushGateContinuations
        pushGateContinuations.removeAll()
        for cont in all {
            cont.resume()
        }
    }

    var heldPushCount: Int {
        pushGateContinuations.count
    }

    func subscribeCloudData(
        uid: String,
        key: String,
        onRemoteUpdate: @escaping @MainActor (RemoteCloudDocument) -> Void,
        onError: @escaping @MainActor (String) -> Void
    ) {
        remoteHandlers[key] = onRemoteUpdate
        errorHandlers[key] = onError
    }

    func stopAllSubscriptions() {
        remoteHandlers.removeAll()
        errorHandlers.removeAll()
    }

    func emitRemote(key: String, value: String, updatedAtMs: Int64? = nil, isFromCache: Bool = false) {
        remoteHandlers[key]?(RemoteCloudDocument(value: value, updatedAtMs: updatedAtMs, isFromCache: isFromCache))
    }

    func emitError(key: String, message: String) {
        errorHandlers[key]?(message)
    }
}

final class CloudSyncSafetyTests: XCTestCase {
    private func makePersistence() -> LocalPersistence {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fittrack-sync-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: dir)
        }
        let suite = "fittrack.sync.test.\(UUID().uuidString)"
        return LocalPersistence(baseDirectory: dir, userDefaultsSuiteName: suite)
    }

    @MainActor
    private func makeStore(
        persistence: LocalPersistence? = nil,
        transport: MockCloudSyncTransport = MockCloudSyncTransport(),
        debounce: Duration = .zero,
        retryDelays: [Duration] = []
    ) -> (store: DataStore, persistence: LocalPersistence, transport: MockCloudSyncTransport) {
        let p = persistence ?? makePersistence()
        let store = DataStore(
            persistence: p,
            syncService: transport,
            diagnostics: DiagnosticsLog(),
            syncDebounceDuration: debounce,
            syncRetryDelays: retryDelays,
            enableSyncNetworkMonitor: false
        )
        return (store, p, transport)
    }

    private func makeWorkout(
        id: String,
        title: String = "Push",
        date: String = "2026-12-10",
        completedSets: Int = 1,
        weightKg: Double = 80
    ) -> WorkoutSession {
        let sets = (0..<max(1, completedSets)).map { idx in
            WorkoutSet(id: "\(id)-s\(idx)", weightKg: weightKg, reps: 8, completed: idx < completedSets)
        }
        return WorkoutSession(
            id: id,
            title: title,
            date: date,
            startedAt: "\(date)T09:00:00Z",
            durationSec: 2400,
            exercises: [
                WorkoutExerciseLog(id: "\(id)-e1", exerciseId: "bench-press-barbell", sets: sets)
            ]
        )
    }

    @MainActor
    private func waitUntil(
        timeout: Duration = .seconds(2),
        condition: @escaping @MainActor () -> Bool
    ) async {
        let deadline = ContinuousClock.now + timeout
        while !condition() && ContinuousClock.now < deadline {
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    // MARK: - 3-Way Merge Tests

    func testThreeWayMergePreservesDisjointLocalAndRemoteAdditions() {
        var base = SeedData.createEmptyAppData()
        base.workouts = [makeWorkout(id: "w-base", date: "2026-12-01")]

        var local = base
        local.workouts.append(makeWorkout(id: "w-local", title: "Local Pull", date: "2026-12-02"))
        local.bodyweight.append(BodyweightEntry(id: "bw-local", date: "2026-12-02", weightKg: 75.0))

        var remote = base
        remote.workouts.append(makeWorkout(id: "w-remote", title: "Remote Legs", date: "2026-12-03"))
        remote.measurements.append(MeasurementEntry(id: "m-remote", date: "2026-12-03", waistCm: 80.5))

        let result = AppDataSyncMerger.merge(
            base: base,
            local: local,
            remote: remote,
            preferLocalOnConflict: true
        )

        XCTAssertEqual(Set(result.merged.workouts.map(\.id)), ["w-base", "w-local", "w-remote"])
        XCTAssertEqual(result.merged.bodyweight.map(\.id), ["bw-local"])
        XCTAssertEqual(result.merged.measurements.map(\.id), ["m-remote"])
        XCTAssertTrue(result.localChanged)
        XCTAssertTrue(result.needsCloudPush)
    }

    func testThreeWayMergePropagatesDeletesWhenOtherSideUnchanged() {
        var base = SeedData.createEmptyAppData()
        base.workouts = [
            makeWorkout(id: "w-1", date: "2026-12-01"),
            makeWorkout(id: "w-2", date: "2026-12-02"),
        ]

        // Remote deleted w-1; local kept both unchanged
        var remote = base
        remote.workouts.removeAll { $0.id == "w-1" }

        let result = AppDataSyncMerger.merge(
            base: base,
            local: base,
            remote: remote,
            preferLocalOnConflict: true
        )

        XCTAssertEqual(result.merged.workouts.map(\.id), ["w-2"])
        XCTAssertTrue(result.localChanged)
        XCTAssertFalse(result.needsCloudPush)
    }

    func testThreeWayMergeModifyBeatsDeleteOnBothSides() {
        var base = SeedData.createEmptyAppData()
        base.workouts = [
            makeWorkout(id: "w-1", title: "Original 1", date: "2026-12-01"),
            makeWorkout(id: "w-2", title: "Original 2", date: "2026-12-02"),
        ]

        // Local deletes w-1, modifies w-2
        var local = base
        local.workouts.removeAll { $0.id == "w-1" }
        local.workouts[0].title = "Edited Locally"

        // Remote modifies w-1, deletes w-2
        var remote = base
        remote.workouts[0].title = "Edited Remotely"
        remote.workouts.removeAll { $0.id == "w-2" }

        let result = AppDataSyncMerger.merge(
            base: base,
            local: local,
            remote: remote,
            preferLocalOnConflict: false
        )

        let byID = Dictionary(uniqueKeysWithValues: result.merged.workouts.map { ($0.id, $0.title) })
        XCTAssertEqual(byID["w-1"], "Edited Remotely")
        XCTAssertEqual(byID["w-2"], "Edited Locally")
        XCTAssertEqual(result.stats.modifyBeatDeleteCount, 2)
        XCTAssertTrue(result.needsCloudPush)
    }

    func testThreeWayMergeConcurrentWorkoutConflictUsesTimestampAndSetCountTieBreaker() {
        var base = SeedData.createEmptyAppData()
        base.workouts = [makeWorkout(id: "w-1", title: "Base", completedSets: 1)]

        var local = base
        local.workouts[0] = makeWorkout(id: "w-1", title: "Local Richer", completedSets: 4)

        var remote = base
        remote.workouts[0] = makeWorkout(id: "w-1", title: "Remote Fewer", completedSets: 2)

        // Newer remote wins when timestamps differ
        let remoteNewer = AppDataSyncMerger.merge(
            base: base,
            local: local,
            remote: remote,
            preferLocalOnConflict: false,
            timestampsEqual: false
        )
        XCTAssertEqual(remoteNewer.merged.workouts.first?.title, "Remote Fewer")

        // Equal timestamps tie-break to more completed sets
        let tied = AppDataSyncMerger.merge(
            base: base,
            local: local,
            remote: remote,
            preferLocalOnConflict: false,
            timestampsEqual: true
        )
        XCTAssertEqual(tied.merged.workouts.first?.title, "Local Richer")
    }

    func testThreeWayMergeGoalsPerFieldPreservesDisjointEdits() {
        let base = SeedData.createEmptyAppData()
        var local = base
        local.goals.weeklyWorkouts = 5

        var remote = base
        remote.goals.targetBodyweightKg = 70.0

        let result = AppDataSyncMerger.merge(
            base: base,
            local: local,
            remote: remote,
            preferLocalOnConflict: true
        )

        XCTAssertEqual(result.merged.goals.weeklyWorkouts, 5)
        XCTAssertEqual(result.merged.goals.targetBodyweightKg, 70.0)
        XCTAssertEqual(result.merged.goals.weeklyVolumeKg, base.goals.weeklyVolumeKg)
    }

    func testFirstSignInWithExistingLocalHistoryUnionMergesAndMarksPushNeeded() {
        var local = SeedData.createEmptyAppData()
        local.workouts = [makeWorkout(id: "w-local-only", title: "Offline Local", date: "2026-12-05")]

        var remote = SeedData.createEmptyAppData()
        remote.workouts = [makeWorkout(id: "w-cloud-only", title: "Web Cloud", date: "2026-12-04")]

        let result = AppDataSyncMerger.merge(
            base: nil,
            local: local,
            remote: remote,
            preferLocalOnConflict: true
        )

        XCTAssertEqual(Set(result.merged.workouts.map(\.id)), ["w-local-only", "w-cloud-only"])
        XCTAssertTrue(result.localChanged)
        XCTAssertTrue(result.needsCloudPush)
    }

    func testFreshInstallEmptyLocalHydratesRemoteWithoutPush() {
        let local = SeedData.createEmptyAppData()
        var remote = SeedData.createEmptyAppData()
        remote.workouts = [makeWorkout(id: "w-cloud", title: "Cloud Workout", date: "2026-12-04")]

        let result = AppDataSyncMerger.merge(
            base: nil,
            local: local,
            remote: remote,
            preferLocalOnConflict: false
        )

        XCTAssertEqual(result.merged.workouts.map(\.id), ["w-cloud"])
        XCTAssertTrue(result.localChanged)
        XCTAssertFalse(result.needsCloudPush)
    }

    func testBodyweightSameDateDeduplicationDuringMerge() {
        let base = SeedData.createEmptyAppData()
        var local = base
        local.bodyweight = [BodyweightEntry(id: "bw-ios", date: "2026-12-10", weightKg: 74.2)]

        var remote = base
        remote.bodyweight = [BodyweightEntry(id: "bw-web", date: "2026-12-10", weightKg: 74.8)]

        let result = AppDataSyncMerger.merge(
            base: base,
            local: local,
            remote: remote,
            preferLocalOnConflict: true
        )

        XCTAssertEqual(result.merged.bodyweight.count, 1)
        XCTAssertEqual(result.merged.bodyweight.first?.id, "bw-ios")
        XCTAssertEqual(result.merged.bodyweight.first?.weightKg, 74.2)
    }

    func testDeletedDefaultExercisesRemainExcludedAfterMerge() {
        let base = SeedData.createEmptyAppData()
        let remote = SeedData.createEmptyAppData()
        var local = base
        local.exercises.removeAll { $0.id == "burpees" }

        let result = AppDataSyncMerger.merge(
            base: base,
            local: local,
            remote: remote,
            preferLocalOnConflict: true,
            deletedDefaultExerciseIDs: ["burpees"]
        )

        XCTAssertFalse(result.merged.exercises.contains(where: { $0.id == "burpees" }))
    }

    // MARK: - Coordinator & DataStore Integration Tests

    @MainActor
    func testRapidMutationsSerializeWithoutOutOfOrderClobbering() async throws {
        let (store, _, transport) = makeStore()
        store.bootstrapCloudSync()
        transport.simulateAuth(uid: "user-1", email: "user@test.com")
        transport.holdAllPushes = true

        store.saveWorkout(makeWorkout(id: "w-1", title: "First", date: "2026-12-01"))
        await waitUntil { transport.heldPushCount == 1 }
        XCTAssertEqual(transport.maxConcurrentPushCount, 1)

        // Mutate twice more while the first push is in-flight
        store.saveWorkout(makeWorkout(id: "w-2", title: "Second", date: "2026-12-02"))
        store.saveWorkout(makeWorkout(id: "w-3", title: "Third", date: "2026-12-03"))

        // Still only 1 push in flight (serialized!)
        XCTAssertEqual(transport.inFlightPushCount, 1)
        XCTAssertEqual(transport.maxConcurrentPushCount, 1)

        transport.releaseAllHeldPushes()
        await waitUntil { !store.hasPendingCloudSync && transport.pushHistory.count >= 2 }

        XCTAssertEqual(transport.maxConcurrentPushCount, 1)
        let lastPush = try XCTUnwrap(transport.pushHistory.last(where: { $0.key == StorageKeys.appData }))
        let pushedAppData = try AppDataValidator.validateAndParse(lastPush.jsonValue).get()
        XCTAssertEqual(Set(pushedAppData.workouts.map(\.id)), ["w-1", "w-2", "w-3"])
    }

    @MainActor
    func testOfflinePushFailurePersistsPendingStateAcrossRestartAndFlushesOnReconnect() async throws {
        let persistence = makePersistence()
        let transport1 = MockCloudSyncTransport()
        transport1.alwaysFailPushError = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)

        let (store1, _, _) = makeStore(persistence: persistence, transport: transport1, retryDelays: [])
        store1.bootstrapCloudSync()
        transport1.simulateAuth(uid: "user-offline", email: "offline@test.com")

        store1.saveWorkout(makeWorkout(id: "w-offline", title: "Offline Session", date: "2026-12-11"))
        await waitUntil { store1.syncStatus == .pendingOffline }
        XCTAssertTrue(store1.hasPendingCloudSync)
        XCTAssertTrue(persistence.loadSyncState().hasPendingAppDataSync)

        // Simulate app restart with a fresh DataStore & online transport
        let transport2 = MockCloudSyncTransport()
        let (store2, _, _) = makeStore(persistence: persistence, transport: transport2, retryDelays: [])
        store2.bootstrapCloudSync()
        transport2.simulateAuth(uid: "user-offline", email: "offline@test.com")

        await waitUntil { !store2.hasPendingCloudSync && !transport2.pushHistory.isEmpty }

        let pushed = try XCTUnwrap(transport2.pushHistory.first(where: { $0.key == StorageKeys.appData }))
        let decoded = try AppDataValidator.validateAndParse(pushed.jsonValue).get()
        XCTAssertEqual(decoded.workouts.map(\.id), ["w-offline"])
        if case .synced = store2.syncStatus {
            // Expected
        } else {
            XCTFail("Expected .synced status after reconnect flush, got \(store2.syncStatus)")
        }
    }

    @MainActor
    func testRemoteSnapshotDuringPendingOfflineEditsMergesAndConvergesWithoutEchoLoop() async throws {
        let (store, _, transport) = makeStore()
        store.bootstrapCloudSync()
        transport.simulateAuth(uid: "user-merge", email: "merge@test.com")

        // Offline local edit fails to push
        transport.nextPushError = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        store.saveWorkout(makeWorkout(id: "w-ios", title: "iOS Offline", date: "2026-12-12"))
        await waitUntil {
            store.diagnostics.entries.contains(where: { $0.source == "firestore.push" })
        }

        // Remote snapshot arrives from web with a different workout
        var webData = SeedData.createEmptyAppData()
        webData.workouts = [makeWorkout(id: "w-web", title: "Web Workout", date: "2026-12-11")]
        let webJSON = try AppDataValidator.serializeCompactJSON(webData)
        transport.emitRemote(key: StorageKeys.appData, value: webJSON, updatedAtMs: 1_000, isFromCache: false)

        await waitUntil { !store.hasPendingCloudSync && !transport.pushHistory.isEmpty }

        XCTAssertEqual(Set(store.appData.workouts.map(\.id)), ["w-ios", "w-web"])
        XCTAssertEqual(transport.pushHistory.filter { $0.key == StorageKeys.appData }.count, 1)

        // Simulate Firestore echoing our pushed merged JSON back to the listener -> no second push
        let pushedJSON = try XCTUnwrap(transport.pushHistory.last?.jsonValue)
        let pushedTs = try XCTUnwrap(transport.pushHistory.last?.updatedAtMs)
        transport.emitRemote(key: StorageKeys.appData, value: pushedJSON, updatedAtMs: pushedTs, isFromCache: false)
        await Task.yield()
        XCTAssertEqual(transport.pushHistory.filter { $0.key == StorageKeys.appData }.count, 1)
    }

    @MainActor
    func testStaleCacheSnapshotIgnoredWhilePendingLocalChangesExist() async throws {
        let (store, _, transport) = makeStore()
        store.bootstrapCloudSync()
        transport.simulateAuth(uid: "user-cache", email: "cache@test.com")

        transport.nextPushError = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        store.saveWorkout(makeWorkout(id: "w-local", title: "Local", date: "2026-12-12"))
        await waitUntil { store.syncStatus == .pendingOffline }

        var staleCache = SeedData.createEmptyAppData()
        staleCache.workouts = [makeWorkout(id: "w-stale-cache", title: "Stale Cache", date: "2026-12-01")]
        let staleJSON = try AppDataValidator.serializeCompactJSON(staleCache)

        transport.emitRemote(key: StorageKeys.appData, value: staleJSON, updatedAtMs: 500, isFromCache: true)
        await Task.yield()

        XCTAssertFalse(store.appData.workouts.contains(where: { $0.id == "w-stale-cache" }))
        XCTAssertTrue(store.appData.workouts.contains(where: { $0.id == "w-local" }))
    }

    @MainActor
    func testAccountSwitchClearsSyncBaseSoPreviousUserCannotDeleteNewUserData() async throws {
        let (store, persistence, transport) = makeStore()
        store.bootstrapCloudSync()

        // User A signs in and syncs w-A
        transport.simulateAuth(uid: "user-A", email: "a@test.com")
        store.saveWorkout(makeWorkout(id: "w-A", title: "User A", date: "2026-12-10"))
        await waitUntil { !store.hasPendingCloudSync && !transport.pushHistory.isEmpty }
        XCTAssertNotNil(persistence.loadSyncState().baseAppData)

        // Sign out and switch to User B
        try store.signOut()
        transport.simulateAuth(uid: "user-B", email: "b@test.com")
        XCTAssertNil(persistence.loadSyncState().baseAppData)

        // User B receives cloud workout w-B; must NOT be treated as deleted even though it wasn't in User A's base
        var userBCloud = SeedData.createEmptyAppData()
        userBCloud.workouts = [makeWorkout(id: "w-B", title: "User B", date: "2026-12-11")]
        let userBJSON = try AppDataValidator.serializeCompactJSON(userBCloud)
        transport.emitRemote(key: StorageKeys.appData, value: userBJSON, updatedAtMs: 2_000, isFromCache: false)

        XCTAssertTrue(store.appData.workouts.contains(where: { $0.id == "w-B" }))
    }

    @MainActor
    func testPayloadExceedingOneMegabyteFailsCleanlyWithErrorStatus() async {
        let (store, _, transport) = makeStore()
        store.bootstrapCloudSync()
        transport.simulateAuth(uid: "user-big", email: "big@test.com")

        // Construct a workout with a > 1 MB note so compact JSON exceeds 1,000,000 bytes
        var huge = makeWorkout(id: "w-huge", title: "Huge", date: "2026-12-12")
        huge.note = String(repeating: "A", count: 1_050_000)
        store.saveWorkout(huge)

        await waitUntil {
            if case .error = store.syncStatus { return true }
            return false
        }

        if case .error = store.syncStatus {
            // Expected
        } else {
            XCTFail("Expected .error status for oversized payload, got \(store.syncStatus)")
        }
        XCTAssertTrue(transport.pushHistory.isEmpty)
        XCTAssertTrue(store.diagnostics.entries.contains(where: { $0.source == "firestore.payload_limit" }))
    }

    @MainActor
    func testFirestoreListenerErrorRecordedInDiagnostics() {
        let (store, _, transport) = makeStore()
        store.bootstrapCloudSync()
        transport.simulateAuth(uid: "user-err", email: "err@test.com")

        transport.emitError(key: StorageKeys.appData, message: "Missing or insufficient permissions.")

        XCTAssertTrue(store.diagnostics.entries.contains(where: {
            $0.source == "firestore.listener.\(StorageKeys.appData)" &&
            $0.message.contains("Missing or insufficient permissions")
        }))
        XCTAssertEqual(store.syncStatus, .error("Missing or insufficient permissions."))
    }

    @MainActor
    func testLaggingClockRemoteSnapshotStillMergesInsteadOfDropping() async throws {
        let (store, _, transport) = makeStore()
        store.bootstrapCloudSync()
        transport.simulateAuth(uid: "user-clock", email: "clock@test.com")

        // iOS saves w-ios at a high remote timestamp
        store.saveWorkout(makeWorkout(id: "w-ios", title: "iOS", date: "2026-12-15"))
        await waitUntil { !store.hasPendingCloudSync && !transport.pushHistory.isEmpty }
        let iosPush = try XCTUnwrap(transport.pushHistory.last(where: { $0.key == StorageKeys.appData }))
        transport.emitRemote(key: StorageKeys.appData, value: iosPush.jsonValue, updatedAtMs: 50_000, isFromCache: false)

        // Web with lagging clock pushes w-web at updatedAtMs = 10_000 (< 50_000)
        var webData = SeedData.createEmptyAppData()
        webData.workouts = [
            makeWorkout(id: "w-ios", title: "iOS", date: "2026-12-15"),
            makeWorkout(id: "w-web", title: "Web Lagging Clock", date: "2026-12-16"),
        ]
        let webJSON = try AppDataValidator.serializeCompactJSON(webData)
        transport.emitRemote(key: StorageKeys.appData, value: webJSON, updatedAtMs: 10_000, isFromCache: false)

        XCTAssertEqual(Set(store.appData.workouts.map(\.id)), ["w-ios", "w-web"])
    }

    @MainActor
    func testAccountSwitchIsolatesPreviousUsersLocalDataFromNewAccount() async throws {
        let (store, _, transport) = makeStore()
        store.bootstrapCloudSync()

        transport.simulateAuth(uid: "user-A", email: "a@test.com")
        store.saveWorkout(makeWorkout(id: "w-userA", title: "User A", date: "2026-12-10"))
        await waitUntil { !store.hasPendingCloudSync && !transport.pushHistory.isEmpty }

        let pushesBeforeSwitch = transport.pushHistory.count
        try store.signOut()
        transport.simulateAuth(uid: "user-B", email: "b@test.com")

        XCTAssertFalse(store.appData.workouts.contains(where: { $0.id == "w-userA" }))
        XCTAssertEqual(transport.pushHistory.count, pushesBeforeSwitch)

        var userBCloud = SeedData.createEmptyAppData()
        userBCloud.workouts = [makeWorkout(id: "w-userB", title: "User B", date: "2026-12-11")]
        let userBJSON = try AppDataValidator.serializeCompactJSON(userBCloud)
        transport.emitRemote(key: StorageKeys.appData, value: userBJSON, updatedAtMs: 2_000, isFromCache: false)

        XCTAssertEqual(store.appData.workouts.map(\.id), ["w-userB"])
    }

    @MainActor
    func testClearAllLocalDataDoesNotPushEmptyDocumentToCloud() async throws {
        let (store, _, transport) = makeStore()
        store.bootstrapCloudSync()
        transport.simulateAuth(uid: "user-reset", email: "reset@test.com")

        store.saveWorkout(makeWorkout(id: "w-keep-in-cloud", title: "Cloud Workout", date: "2026-12-15"))
        await waitUntil { !store.hasPendingCloudSync && !transport.pushHistory.isEmpty }
        let pushCountBeforeReset = transport.pushHistory.count

        store.clearAllLocalData()
        try? await Task.sleep(for: .milliseconds(50))

        XCTAssertTrue(store.appData.workouts.isEmpty)
        XCTAssertNil(store.cloudUserUID)
        XCTAssertFalse(store.hasPendingCloudSync)
        XCTAssertEqual(transport.pushHistory.count, pushCountBeforeReset)
    }

    func testPedometerCloudPayloadTrimsOldestDaysUnderMaxBytes() throws {
        var days: [String: PedometerDailyRecord] = [:]
        for i in 0..<4000 {
            let day = DateKey.addDays(-i, to: "2026-12-16")
            days[day] = PedometerDailyRecord(dateKey: day, steps: 5000 + Double(i), distanceKm: 4.2, floorsAscended: 8)
        }
        let payload = PedometerHistoryPayload(schemaVersion: 1, days: days)
        let full = try PedometerHistoryPayload.serializeCompactJSON(payload)
        XCTAssertGreaterThan(full.utf8.count, SyncCoordinator.pedometerMaxBytes)

        let trimmedJSON = try SyncCoordinator.trimmedPedometerJSONForCloud(payload)
        XCTAssertLessThanOrEqual(trimmedJSON.utf8.count, SyncCoordinator.pedometerMaxBytes)
        let decoded = try XCTUnwrap(PedometerHistoryPayload.parseJSON(trimmedJSON))
        XCTAssertNotNil(decoded.days["2026-12-16"])
    }

    @MainActor
    func testAccountSwitchCancellationDoesNotRecordSyncError() async throws {
        let (store, _, transport) = makeStore()
        store.bootstrapCloudSync()
        transport.simulateAuth(uid: "user-1", email: "1@test.com")
        transport.holdAllPushes = true

        store.saveWorkout(makeWorkout(id: "w-1", title: "Hold", date: "2026-12-16"))
        await waitUntil { transport.heldPushCount == 1 }

        try store.signOut()
        transport.simulateAuth(uid: "user-2", email: "2@test.com")
        transport.releaseAllHeldPushes()
        try? await Task.sleep(for: .milliseconds(50))

        XCTAssertFalse(store.diagnostics.entries.contains(where: { $0.source == "firestore.push" }))
    }
}
