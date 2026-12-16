import XCTest
@testable import FitTrack

private actor MockHealthKitClient: HealthKitClientProtocol {
    var available: Bool
    var status: HealthKitAuthRequestStatus
    var payload: HealthKitSyncPayload
    var authError: Error?

    init(
        available: Bool = true,
        status: HealthKitAuthRequestStatus = .shouldRequest,
        payload: HealthKitSyncPayload = HealthKitSyncPayload(),
        authError: Error? = nil
    ) {
        self.available = available
        self.status = status
        self.payload = payload
        self.authError = authError
    }

    func setState(
        available: Bool? = nil,
        status: HealthKitAuthRequestStatus? = nil,
        payload: HealthKitSyncPayload? = nil
    ) {
        if let available { self.available = available }
        if let status { self.status = status }
        if let payload { self.payload = payload }
    }

    func isHealthDataAvailable() async -> Bool { available }
    func authorizationRequestStatus() async -> HealthKitAuthRequestStatus { status }
    func requestReadAuthorization() async throws {
        if let authError {
            throw authError
        }
    }
    func fetchSyncPayload(workouts: [WorkoutSession], now: Date) async -> HealthKitSyncPayload { payload }
    func fetchWorkoutMetrics(for session: WorkoutSession) async -> WorkoutHealthMetrics? {
        payload.workoutMetrics[session.id]
    }
    func fetchDailyHistory(daysBack: Int, now: Date) async -> [HealthKitDailySnapshot] {
        [payload.todaySnapshot]
    }
}

final class HealthKitAndProfileTests: XCTestCase {
    @MainActor
    func testZeroClutterSyncButtonVisibilityStateMachine() async {
        let mock = MockHealthKitClient(available: false, status: .shouldRequest)
        let manager = HealthKitManager(client: mock)

        // 1. Unavailable -> hidden
        await manager.refreshIfAuthorized(workouts: [])
        XCTAssertFalse(manager.shouldShowSyncButton)

        // 2. Available + .shouldRequest -> visible
        await mock.setState(available: true, status: .shouldRequest)
        await manager.refreshIfAuthorized(workouts: [])
        XCTAssertTrue(manager.shouldShowSyncButton)

        // 3. .unnecessary + zero readable data (revoked permissions probe) -> visible
        await mock.setState(
            status: .unnecessary,
            payload: HealthKitSyncPayload(hasReadableData: false)
        )
        await manager.refreshIfAuthorized(workouts: [])
        XCTAssertTrue(manager.shouldShowSyncButton)

        // 4. .unnecessary + readable data flowing -> automatically hidden!
        await mock.setState(
            status: .unnecessary,
            payload: HealthKitSyncPayload(
                todaySnapshot: HealthKitDailySnapshot(steps: 4200, walkingRunningDistanceKm: 3.1, activeEnergyKcal: 220),
                hasReadableData: true
            )
        )
        await manager.refreshIfAuthorized(workouts: [])
        XCTAssertFalse(manager.shouldShowSyncButton)
        XCTAssertEqual(manager.todaySnapshot.steps, 4200)
    }

    @MainActor
    func testAppleHealthAutoFillRespectsManualOverrides() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FitTrackProfileTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dob = Calendar(identifier: .gregorian).date(from: DateComponents(year: 1996, month: 5, day: 12))
        let mock = MockHealthKitClient(
            available: true,
            status: .unnecessary,
            payload: HealthKitSyncPayload(
                todaySnapshot: HealthKitDailySnapshot(steps: 5000),
                bodyMeasurements: HealthKitBodyMeasurements(
                    weightKg: 76.5,
                    heightCm: 178.0,
                    dateOfBirth: dob,
                    gender: .male
                ),
                hasReadableData: true
            )
        )

        let hkManager = HealthKitManager(client: mock)
        let store = DataStore(
            persistence: LocalPersistence(),
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog(),
            healthKit: hkManager
        )

        // Start from clean default profile
        store.updateUserProfile(.default)
        await store.refreshHealthKitOnLaunchOrForeground()

        XCTAssertEqual(store.userProfile.gender, .male)
        XCTAssertEqual(store.userProfile.heightCm, 178.0)
        XCTAssertEqual(store.userProfile.currentWeightKg, 76.5)
        XCTAssertEqual(store.userProfile.dateOfBirth, dob)

        // Manually override height and weight
        var edited = store.userProfile
        edited.heightCm = 181.0
        edited.currentWeightKg = 74.0
        edited.overrides.heightOverridden = true
        edited.overrides.weightOverridden = true
        store.updateUserProfile(edited)

        // Subsequent HealthKit refresh must NOT clobber manual overrides
        await store.refreshHealthKitOnLaunchOrForeground()
        XCTAssertEqual(store.userProfile.heightCm, 181.0)
        XCTAssertEqual(store.userProfile.currentWeightKg, 74.0)
    }

    func testHeightFeetInchesConversions() {
        let fi = UnitConverter.heightToFeetInches(178.0)
        XCTAssertEqual(fi.feet, 5)
        XCTAssertEqual(fi.inches, 10)
        XCTAssertEqual(UnitConverter.feetInchesToCm(feet: 5, inches: 10), 177.8, accuracy: 0.1)
        XCTAssertEqual(UnitConverter.formatHeight(178.0, unit: .cm), "178 cm")
        XCTAssertEqual(UnitConverter.formatHeight(178.0, unit: .in), "5'10\"")
    }

    func testUserProfilePersistenceRoundTrip() {
        let persistence = LocalPersistence()
        let original = persistence.loadUserProfile()
        defer { persistence.saveUserProfile(original) }

        var profile = UserProfile(
            displayName: "Minh",
            gender: .male,
            manualAgeYears: 29,
            heightCm: 178.5,
            currentWeightKg: 74.2,
            activityLevel: .veryActive,
            overrides: UserProfileOverrides(heightOverridden: true)
        )
        profile.avatar.style = .symbol
        persistence.saveUserProfile(profile)

        let loaded = persistence.loadUserProfile()
        XCTAssertEqual(loaded, profile)
    }

    @MainActor
    func testMissingEntitlementErrorMapsCleanly() async {
        let entitlementError = NSError(
            domain: "com.apple.healthkit",
            code: 4,
            userInfo: [NSLocalizedDescriptionKey: "Missing com.apple.developer.healthkit entitlement."]
        )
        let mock = MockHealthKitClient(
            available: true,
            status: .shouldRequest,
            authError: entitlementError
        )
        let manager = HealthKitManager(client: mock)
        let result = await manager.requestAuthorizationAndRefresh(workouts: [])
        XCTAssertEqual(result, .missingEntitlement)
    }

    @MainActor
    func testLockedDeviceDatabaseErrorPreservesCachedHistoryAndRevocationClearsWorkoutMetrics() async {
        let mock = MockHealthKitClient(
            available: true,
            status: .unnecessary,
            payload: HealthKitSyncPayload(
                todaySnapshot: HealthKitDailySnapshot(dateKey: "2026-12-16", steps: 6400, activeEnergyKcal: 310),
                workoutMetrics: ["w1": WorkoutHealthMetrics(workoutId: "w1", activeEnergyKcal: 250)],
                hasReadableData: true
            )
        )
        let manager = HealthKitManager(client: mock)
        await manager.refreshIfAuthorized(workouts: [])
        XCTAssertEqual(manager.todaySnapshot.steps, 6400)
        XCTAssertNotNil(manager.workoutMetricsByID["w1"])

        // Locked device database error must preserve cached data
        await mock.setState(
            payload: HealthKitSyncPayload(
                todaySnapshot: HealthKitDailySnapshot(dateKey: "2026-12-16"),
                hasReadableData: false,
                hadDatabaseAccessError: true
            )
        )
        await manager.refreshIfAuthorized(workouts: [])
        XCTAssertEqual(manager.todaySnapshot.steps, 6400)
        XCTAssertNotNil(manager.workoutMetricsByID["w1"])

        // Confirmed revocation (non-error !hasReadableData) clears cached workoutMetrics
        await mock.setState(
            payload: HealthKitSyncPayload(
                todaySnapshot: HealthKitDailySnapshot(dateKey: "2026-12-16"),
                hasReadableData: false,
                hadDatabaseAccessError: false
            )
        )
        await manager.refreshIfAuthorized(workouts: [])
        XCTAssertNil(manager.todaySnapshot.steps)
        XCTAssertTrue(manager.workoutMetricsByID.isEmpty)
    }
}
