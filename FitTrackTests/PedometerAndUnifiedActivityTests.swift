import XCTest
@testable import FitTrack

private actor MockPedometerClient: PedometerClientProtocol {
    var stepAvailable: Bool
    var distanceAvailable: Bool
    var floorAvailable: Bool
    var status: PedometerAuthStatus
    var buckets: [PedometerDailyRecord]
    var queryError: Error?
    private(set) var queryCallCount: Int = 0
    private(set) var liveStartCount: Int = 0
    private(set) var liveStopCount: Int = 0

    init(
        stepAvailable: Bool = true,
        distanceAvailable: Bool = true,
        floorAvailable: Bool = true,
        status: PedometerAuthStatus = .notDetermined,
        buckets: [PedometerDailyRecord] = [],
        queryError: Error? = nil
    ) {
        self.stepAvailable = stepAvailable
        self.distanceAvailable = distanceAvailable
        self.floorAvailable = floorAvailable
        self.status = status
        self.buckets = buckets
        self.queryError = queryError
    }

    func setState(
        stepAvailable: Bool? = nil,
        status: PedometerAuthStatus? = nil,
        buckets: [PedometerDailyRecord]? = nil,
        queryError: Error? = nil
    ) {
        if let stepAvailable { self.stepAvailable = stepAvailable }
        if let status { self.status = status }
        if let buckets { self.buckets = buckets }
        if let queryError { self.queryError = queryError }
    }

    func isStepCountingAvailable() async -> Bool { stepAvailable }
    func isDistanceAvailable() async -> Bool { distanceAvailable }
    func isFloorCountingAvailable() async -> Bool { floorAvailable }
    func authorizationStatus() async -> PedometerAuthStatus { status }

    func queryDailyBuckets(daysBack: Int, now: Date) async throws -> [PedometerDailyRecord] {
        queryCallCount += 1
        if let queryError {
            throw queryError
        }
        return buckets
    }

    func startLiveTodayUpdates(
        from startOfDay: Date,
        onUpdate: @escaping @Sendable (PedometerDailyRecord) -> Void
    ) async {
        liveStartCount += 1
    }

    func stopLiveUpdates() async {
        liveStopCount += 1
    }
}

private actor StubHealthKitClient: HealthKitClientProtocol {
    var available: Bool
    var status: HealthKitAuthRequestStatus
    var payload: HealthKitSyncPayload

    init(
        available: Bool = false,
        status: HealthKitAuthRequestStatus = .unknown,
        payload: HealthKitSyncPayload = HealthKitSyncPayload()
    ) {
        self.available = available
        self.status = status
        self.payload = payload
    }

    func isHealthDataAvailable() async -> Bool { available }
    func authorizationRequestStatus() async -> HealthKitAuthRequestStatus { status }
    func requestReadAuthorization() async throws {}
    func fetchSyncPayload(workouts: [WorkoutSession], now: Date) async -> HealthKitSyncPayload { payload }
    func fetchWorkoutMetrics(for session: WorkoutSession) async -> WorkoutHealthMetrics? { nil }
    func fetchDailyHistory(daysBack: Int, now: Date) async -> [HealthKitDailySnapshot] {
        payload.hasReadableData ? [payload.todaySnapshot] : []
    }
}

final class PedometerAndUnifiedActivityTests: XCTestCase {
    private func makeIsolatedPersistence() -> (persistence: LocalPersistence, dir: URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FitTrackPedometerTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (LocalPersistence(baseDirectory: dir), dir)
    }

    @MainActor
    func testPassiveLaunchNeverPromptsWhenNotDetermined() async {
        let (persistence, dir) = makeIsolatedPersistence()
        defer { try? FileManager.default.removeItem(at: dir) }

        let client = MockPedometerClient(
            stepAvailable: true,
            status: .notDetermined,
            buckets: [PedometerDailyRecord(dateKey: "2026-12-11", steps: 4200, distanceKm: 3.1, floorsAscended: 5)]
        )
        let manager = PedometerManager(client: client, persistence: persistence)

        let changed = await manager.refreshIfAuthorized(now: DateKey.parse("2026-12-11"))
        XCTAssertFalse(changed)
        XCTAssertEqual(manager.authorizationStatus, .notDetermined)
        let queries = await client.queryCallCount
        XCTAssertEqual(queries, 0, "Passive launch check must never query CoreMotion when authorization is .notDetermined")
        XCTAssertTrue(manager.dailyRecordsByDateKey.isEmpty)
    }

    @MainActor
    func testSevenDayBucketMergePreservesUnlimitedHistoryAndMaxMerge() async {
        let (persistence, dir) = makeIsolatedPersistence()
        defer { try? FileManager.default.removeItem(at: dir) }

        let oldHistory = PedometerHistoryPayload(
            schemaVersion: 1,
            days: [
                "2026-09-10": PedometerDailyRecord(dateKey: "2026-09-10", steps: 11200, distanceKm: 8.4, floorsAscended: 14, updatedAtMs: 1000),
                "2026-11-11": PedometerDailyRecord(dateKey: "2026-11-11", steps: 7600, distanceKm: 5.5, floorsAscended: 8, updatedAtMs: 2000),
                "2026-12-10": PedometerDailyRecord(dateKey: "2026-12-10", steps: 6400, distanceKm: 4.8, floorsAscended: 9, updatedAtMs: 3000),
                "2026-12-11": PedometerDailyRecord(dateKey: "2026-12-11", steps: 5000, distanceKm: 3.7, floorsAscended: 6, updatedAtMs: 4000),
            ]
        )
        persistence.savePedometerHistory(oldHistory)

        let client = MockPedometerClient(
            stepAvailable: true,
            status: .authorized,
            buckets: [
                // Zero-only day must NOT be inserted
                PedometerDailyRecord(dateKey: "2026-12-08", steps: 0, distanceKm: 0, floorsAscended: 0, updatedAtMs: 5000),
                // New day inside 7-day window
                PedometerDailyRecord(dateKey: "2026-12-09", steps: 8100, distanceKm: 6.1, floorsAscended: 10, updatedAtMs: 5000),
                // Overlapping day with lower steps (e.g. another device) -> keep existing higher values
                PedometerDailyRecord(dateKey: "2026-12-10", steps: 1200, distanceKm: 0.9, floorsAscended: 1, updatedAtMs: 5000),
                // Overlapping today with higher steps & floors -> upsert monotonically
                PedometerDailyRecord(dateKey: "2026-12-11", steps: 7350, distanceKm: 5.4, floorsAscended: 12, updatedAtMs: 6000),
            ]
        )
        let manager = PedometerManager(client: client, persistence: persistence)
        let now = DateKey.parse("2026-12-11")
        let (result, didChange) = await manager.requestAuthorizationAndRefresh(now: now)

        XCTAssertEqual(result, .synced)
        XCTAssertTrue(didChange)

        // Unlimited history (>7 days) preserved untouched
        XCTAssertEqual(manager.dailyRecordsByDateKey["2026-09-10"]?.steps, 11200)
        XCTAssertEqual(manager.dailyRecordsByDateKey["2026-11-11"]?.steps, 7600)

        // Zero-only day skipped
        XCTAssertNil(manager.dailyRecordsByDateKey["2026-12-08"])

        // New day added
        XCTAssertEqual(manager.dailyRecordsByDateKey["2026-12-09"]?.steps, 8100)

        // Overlapping lower bucket did not clobber higher history
        XCTAssertEqual(manager.dailyRecordsByDateKey["2026-12-10"]?.steps, 6400)
        XCTAssertEqual(manager.dailyRecordsByDateKey["2026-12-10"]?.floorsAscended, 9)

        // Today updated monotonically
        XCTAssertEqual(manager.todayRecord(now: now)?.steps, 7350)
        XCTAssertEqual(manager.todayRecord(now: now)?.distanceKm, 5.4)
        XCTAssertEqual(manager.todayRecord(now: now)?.floorsAscended, 12)
    }

    func testHealthKitTakesPrecedenceOverCoreMotionAndEnrichesFloors() {
        let hkDaily: [String: HealthKitDailySnapshot] = [
            // Date with Apple Watch / HealthKit data -> HK wins, floors enriched from CoreMotion
            "2026-12-10": HealthKitDailySnapshot(
                dateKey: "2026-12-10",
                steps: 9800,
                walkingRunningDistanceKm: 7.4,
                activeEnergyKcal: 620
            ),
            // Date where HealthKit has zero/empty -> falls back to CoreMotion
            "2026-12-11": HealthKitDailySnapshot(
                dateKey: "2026-12-11",
                steps: 0,
                walkingRunningDistanceKm: 0,
                activeEnergyKcal: nil
            ),
        ]
        let pmHistory: [String: PedometerDailyRecord] = [
            "2026-12-10": PedometerDailyRecord(dateKey: "2026-12-10", steps: 7100, distanceKm: 5.2, floorsAscended: 11),
            "2026-12-11": PedometerDailyRecord(dateKey: "2026-12-11", steps: 6500, distanceKm: 4.9, floorsAscended: 8),
        ]

        let resolvedAuthorized = ActivitySnapshotResolver.resolveHistory(
            healthKitAuthorized: true,
            healthKitDaily: hkDaily,
            pedometerHistory: pmHistory
        )

        XCTAssertEqual(resolvedAuthorized["2026-12-10"]?.source, .healthKit)
        XCTAssertEqual(resolvedAuthorized["2026-12-10"]?.steps, 9800)
        XCTAssertEqual(resolvedAuthorized["2026-12-10"]?.activeEnergyKcal, 620)
        XCTAssertEqual(resolvedAuthorized["2026-12-10"]?.floorsAscended, 11)

        XCTAssertEqual(resolvedAuthorized["2026-12-11"]?.source, .coreMotion)
        XCTAssertEqual(resolvedAuthorized["2026-12-11"]?.steps, 6500)
        XCTAssertEqual(resolvedAuthorized["2026-12-11"]?.walkingRunningDistanceKm, 4.9)
        XCTAssertEqual(resolvedAuthorized["2026-12-11"]?.floorsAscended, 8)
        XCTAssertNil(resolvedAuthorized["2026-12-11"]?.activeEnergyKcal)

        // When HealthKit is stripped / unauthorized (SideStore), CoreMotion supplies ALL dates
        let resolvedStripped = ActivitySnapshotResolver.resolveHistory(
            healthKitAuthorized: false,
            healthKitDaily: hkDaily,
            pedometerHistory: pmHistory
        )
        XCTAssertEqual(resolvedStripped["2026-12-10"]?.source, .coreMotion)
        XCTAssertEqual(resolvedStripped["2026-12-10"]?.steps, 7100)
        XCTAssertEqual(resolvedStripped["2026-12-11"]?.source, .coreMotion)
        XCTAssertEqual(resolvedStripped["2026-12-11"]?.steps, 6500)

        // Verify CalorieEngine Tier 3 uses CoreMotion distance without HealthKit activeEnergyKcal
        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 178, weightKg: 80)
        let dailyCalories = CalorieEngine.computeDailySummary(
            dateKey: "2026-12-11",
            workouts: [],
            exercises: [],
            biometrics: biometrics,
            dailySnapshot: resolvedStripped["2026-12-11"]!,
            workoutMetricsByID: [:]
        )
        XCTAssertEqual(dailyCalories.tier, .tier3EstimatedMET)
        // 0.65 * 80 * 4.9 = 254.8 -> 255
        XCTAssertEqual(dailyCalories.stepDistanceKcal, 255)
        XCTAssertEqual(dailyCalories.activeKcal, 255)

        // Verify HomeDetailAnalytics reflects CoreMotion source & floors badge
        let now = DateKey.parse("2026-12-11")
        let stepsPayload = HomeDetailAnalytics.buildPayload(
            for: .steps,
            timeframe: .sevenDays,
            appData: AppData(exercises: [], workouts: [], bodyweight: [], measurements: [], goals: UserGoals()),
            userProfile: .default,
            healthKitDaily: resolvedStripped,
            healthKitWorkouts: [:],
            bodyMeasurements: HealthKitBodyMeasurements(),
            units: .default,
            now: now
        )
        XCTAssertEqual(stepsPayload.heroValue, UnitConverter.formatInteger(6500))
        XCTAssertEqual(stepsPayload.subtitle, L10n.string("Tracked via iPhone Motion & Fitness"))
        XCTAssertNotNil(stepsPayload.floorsBadgeText)
    }

    func testPedometerHistoryLocalPersistenceRoundTrip() {
        let (persistence, dir) = makeIsolatedPersistence()
        defer { try? FileManager.default.removeItem(at: dir) }

        let payload = PedometerHistoryPayload(
            schemaVersion: 1,
            days: [
                "2026-12-01": PedometerDailyRecord(dateKey: "2026-12-01", steps: 10250, distanceKm: 7.82, floorsAscended: 15, updatedAtMs: 123456),
                "2026-12-11": PedometerDailyRecord(dateKey: "2026-12-11", steps: 4100, distanceKm: 3.05, floorsAscended: 4, updatedAtMs: 789012),
            ]
        )

        persistence.savePedometerHistory(payload)
        let fileURL = dir.appendingPathComponent("\(StorageKeys.pedometerHistory).json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))

        let loaded = persistence.loadPedometerHistory()
        XCTAssertEqual(loaded, payload)
    }

    @MainActor
    func testFirestoreSerializationAndLoopSafeRemoteMerge() throws {
        let (persistence, dir) = makeIsolatedPersistence()
        defer { try? FileManager.default.removeItem(at: dir) }

        let localSeed = PedometerHistoryPayload(
            schemaVersion: 1,
            days: [
                "2026-12-10": PedometerDailyRecord(dateKey: "2026-12-10", steps: 5000, distanceKm: 3.8, floorsAscended: 5, updatedAtMs: 1000),
                "2026-12-11": PedometerDailyRecord(dateKey: "2026-12-11", steps: 6200, distanceKm: 4.5, floorsAscended: 7, updatedAtMs: 2000),
            ]
        )
        persistence.savePedometerHistory(localSeed)

        let compactJSON = try PedometerHistoryPayload.serializeCompactJSON(localSeed)
        let parsed = try XCTUnwrap(PedometerHistoryPayload.parseJSON(compactJSON))
        XCTAssertEqual(parsed, localSeed)

        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog(),
            healthKit: HealthKitManager(client: StubHealthKitClient()),
            pedometer: PedometerManager(client: MockPedometerClient(status: .authorized), persistence: persistence)
        )

        let remotePayload = PedometerHistoryPayload(
            schemaVersion: 1,
            days: [
                // Older date from cloud -> should be merged in
                "2026-12-05": PedometerDailyRecord(dateKey: "2026-12-05", steps: 9400, distanceKm: 7.1, floorsAscended: 12, updatedAtMs: 500),
                // Cloud has lower steps for today -> local 6200 must win
                "2026-12-11": PedometerDailyRecord(dateKey: "2026-12-11", steps: 2100, distanceKm: 1.5, floorsAscended: 2, updatedAtMs: 1500),
            ]
        )
        let remoteJSON = try PedometerHistoryPayload.serializeCompactJSON(remotePayload)
        store.applyRemotePedometerHistory(remoteJSON)

        XCTAssertEqual(store.pedometer.dailyRecordsByDateKey["2026-12-05"]?.steps, 9400)
        XCTAssertEqual(store.pedometer.dailyRecordsByDateKey["2026-12-10"]?.steps, 5000)
        XCTAssertEqual(store.pedometer.dailyRecordsByDateKey["2026-12-11"]?.steps, 6200)
        XCTAssertEqual(store.primaryActivitySource, .coreMotion)
    }

    func testDailyWindowsBuildExactCalendarDayBoundaries() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = Date(timeIntervalSince1970: 1_765_454_400) // 2025-12-11 12:00:00 UTC

        let windows = LivePedometerClient.dailyWindows(daysBack: 7, now: now)
        XCTAssertEqual(windows.count, 7)

        for index in 0..<(windows.count - 1) {
            XCTAssertLessThan(windows[index].start, windows[index].end)
            XCTAssertEqual(windows[index].end, windows[index + 1].start)
        }
        XCTAssertEqual(windows.last?.end, now)
        XCTAssertEqual(windows.last?.dateKey, DateKey.format(now))
    }

    func testTreadmillStepsMergeIntoSnapshotAndLoggedWorkoutSource() {
        let resolved = ActivitySnapshotResolver.resolveDay(
            dateKey: "2026-12-12",
            healthKitAuthorized: false,
            healthKitSnapshot: nil,
            pedometerRecord: nil,
            treadmillSteps: 4200
        )
        XCTAssertEqual(resolved.source, .loggedWorkout)
        XCTAssertEqual(resolved.steps, 4200)
        XCTAssertEqual(resolved.treadmillSteps, 4200)
        XCTAssertNil(resolved.sensorSteps)
        XCTAssertTrue(resolved.hasAnyValue)
    }

    @MainActor
    func testLiveUpdateAfterMidnightRolloverDiscardsStaleDateKey() {
        let (persistence, dir) = makeIsolatedPersistence()
        defer { try? FileManager.default.removeItem(at: dir) }

        let client = MockPedometerClient(stepAvailable: true, status: .authorized)
        let manager = PedometerManager(client: client, persistence: persistence)

        let today = DateKey.parse("2026-12-16")
        let yesterdayRecord = PedometerDailyRecord(dateKey: "2026-12-15", steps: 15_000, distanceKm: 11.0)
        let applied = manager.applyLiveUpdate(yesterdayRecord, now: today)

        XCTAssertFalse(applied)
        XCTAssertNil(manager.dailyRecordsByDateKey["2026-12-15"])
    }
}
