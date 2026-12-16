import XCTest
@testable import FitTrack

final class LockScreenAndLiveActivityTests: XCTestCase {
    private var previousLanguageRaw: String?

    override func setUp() {
        super.setUp()
        previousLanguageRaw = UserDefaults.standard.string(forKey: StorageKeys.appLanguage)
    }

    override func tearDown() {
        if let previousLanguageRaw {
            UserDefaults.standard.set(previousLanguageRaw, forKey: StorageKeys.appLanguage)
        } else {
            UserDefaults.standard.removeObject(forKey: StorageKeys.appLanguage)
        }
        super.tearDown()
    }

    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack_lockscreen_tests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - 1. Shared Snapshot Serialization & Rollover

    func testWidgetSnapshotSerializationRolloverAndProgressClamping() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let snapshot = WidgetSnapshot(
            updatedAt: Date(timeIntervalSince1970: 1_765_432_100),
            dateKey: "2026-12-11",
            languageCode: "vi",
            weeklyWorkoutsCompleted: 5,
            weeklyWorkoutsGoal: 4,
            currentStreakDays: 3,
            hasActiveWorkout: true,
            activeWorkoutTitle: "Upper A · Strength & Chest",
            upNextProgramId: "program-ul-hypertrophy-4d",
            upNextProgramName: "Upper / Lower Hypertrophy",
            upNextDayId: "ul-day-2",
            upNextDayTitle: "Lower A · Quads & Strength",
            upNextDaySubtitle: "Squat pattern, RDL hinge, calves & abs",
            upNextEstimatedMinutes: 55,
            todayActiveKcal: 480,
            todaySteps: 7420
        )

        XCTAssertTrue(SharedAppGroup.writeSnapshot(snapshot, to: tempDir))
        let loaded = try XCTUnwrap(SharedAppGroup.readSnapshot(from: tempDir))
        XCTAssertEqual(loaded, snapshot)
        XCTAssertEqual(loaded.weeklyProgressFraction, 1.0, accuracy: 0.0001)
        XCTAssertEqual(loaded.effectiveTodayActiveKcal(forDateKey: "2026-12-11"), 480)
        XCTAssertEqual(loaded.effectiveTodaySteps(forDateKey: "2026-12-11"), 7420)
        XCTAssertEqual(loaded.effectiveTodayActiveKcal(forDateKey: "2026-12-12"), 0)
        XCTAssertEqual(loaded.effectiveTodaySteps(forDateKey: "2026-12-12"), 0)
    }

    func testSharedAppGroupCandidateIdentifiersIncludeCanonical() {
        let candidates = SharedAppGroup.candidateIdentifiers()
        XCTAssertTrue(candidates.contains(SharedAppGroup.canonicalIdentifier))
        XCTAssertFalse(candidates.isEmpty)
    }

    // MARK: - 2. Deep Links

    func testFitTrackDeepLinkRoundTripAndSchemeFiltering() {
        let links: [FitTrackDeepLink] = [
            .home,
            .activeWorkout,
            .quickStart,
            .startUpNextProgramDay(programId: "program-ul-hypertrophy-4d", dayId: "ul-day-1"),
            .startUpNextProgramDay(programId: nil, dayId: nil),
        ]

        for link in links {
            let url = FitTrackDeepLink.url(for: link)
            XCTAssertEqual(FitTrackDeepLink.parse(url), link)
        }

        XCTAssertNil(FitTrackDeepLink.parse(URL(string: "fittrack-spotify://callback")!))
        XCTAssertNil(FitTrackDeepLink.parse(URL(string: "https://example.com/workout")!))
    }

    // MARK: - 3. Interactive Rest Notification Actions

    func testRestNotificationActionParsing() {
        let extend = RestTimerManager.parseNotificationAction(
            actionIdentifier: RestTimerManager.actionExtend30Identifier,
            requestIdentifier: RestTimerManager.notificationIdentifier,
            exerciseName: "Bench Press"
        )
        XCTAssertEqual(extend, .extend(seconds: 30, exerciseName: "Bench Press"))

        let skip = RestTimerManager.parseNotificationAction(
            actionIdentifier: RestTimerManager.actionSkipIdentifier,
            requestIdentifier: RestTimerManager.notificationIdentifier,
            exerciseName: nil
        )
        XCTAssertEqual(skip, .skip)

        let dismiss = RestTimerManager.parseNotificationAction(
            actionIdentifier: RestTimerManager.actionDismissIdentifier,
            requestIdentifier: RestTimerManager.notificationIdentifier,
            exerciseName: nil
        )
        XCTAssertEqual(dismiss, .dismiss)

        let unrelated = RestTimerManager.parseNotificationAction(
            actionIdentifier: RestTimerManager.actionExtend30Identifier,
            requestIdentifier: "other.notification.id",
            exerciseName: "Squat"
        )
        XCTAssertNil(unrelated)
    }

    @MainActor
    func testRestTimerExtendFromNotificationActiveAndExpiredAndSkip() {
        let persistence = LocalPersistence()
        let audio = AudioManager(persistence: persistence)
        let manager = RestTimerManager(audioManager: audio)

        var stateChangeCount = 0
        manager.onStateChanged = {
            stateChangeCount += 1
        }

        // Case A: Extend after timer already expired (delivered Lock Screen alert tapped late)
        let now = Date()
        manager.extendFromNotification(by: 30, exerciseName: "Bench Press (Barbell)", now: now)
        XCTAssertEqual(manager.exerciseName, "Bench Press (Barbell)")
        XCTAssertEqual(manager.totalSeconds, 30)
        XCTAssertEqual(manager.remainingSeconds(at: now), 30)
        XCTAssertEqual(stateChangeCount, 1)

        // Case B: Extend while timer still has 30s remaining -> jumps to ~60s
        manager.extendFromNotification(by: 30, exerciseName: nil, now: now)
        XCTAssertEqual(manager.totalSeconds, 60)
        XCTAssertEqual(manager.remainingSeconds(at: now), 60)
        XCTAssertEqual(manager.exerciseName, "Bench Press (Barbell)")
        XCTAssertEqual(stateChangeCount, 2)

        // Case C: Skip clears active timer and fires callback
        manager.handleNotificationAction(.skip, now: now)
        XCTAssertNil(manager.endDate)
        XCTAssertEqual(manager.remainingSeconds(at: now), 0)
        XCTAssertEqual(stateChangeCount, 3)
    }

    // MARK: - 4. Live Activity State Mapping

    func testWorkoutLiveActivityStateBuilderStrengthCardioAndRestStates() {
        let en = Locale(identifier: "en")
        let vi = Locale(identifier: "vi")
        let bench = SeedData.defaultExercises.first { $0.id == "bench-press-barbell" }!
        let running = SeedData.defaultExercises.first { $0.id == "outdoor-running" }!

        let draft = ActiveWorkoutDraft(
            title: "Push Day",
            startedAt: Date().addingTimeInterval(-600),
            exercises: [
                WorkoutExerciseLog(
                    id: "we_1",
                    exerciseId: bench.id,
                    restSec: 90,
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 60, reps: 10, setType: .warmup, completed: true),
                        WorkoutSet(id: "s2", weightKg: 80, reps: 8, setType: .normal, completed: false),
                    ]
                ),
                WorkoutExerciseLog(
                    id: "we_2",
                    exerciseId: running.id,
                    restSec: 0,
                    sets: [
                        WorkoutSet(id: "s3", weightKg: 0, reps: 1, distanceKm: 5.0, durationSec: 1500, completed: false),
                    ]
                ),
            ]
        )

        let now = Date()
        let liftingState = WorkoutLiveActivityStateBuilder.makeContentState(
            draft: draft,
            exercises: SeedData.defaultExercises,
            restEndDate: nil,
            restTotalSec: nil,
            restExerciseName: nil,
            unitPreferences: UnitPreferences(weight: .kg, distance: .km, length: .cm),
            locale: en,
            now: now
        )
        XCTAssertEqual(liftingState.workoutTitle, "Push Day")
        XCTAssertEqual(liftingState.currentExerciseName, "Bench Press (Barbell)")
        XCTAssertEqual(liftingState.completedSets, 1)
        XCTAssertEqual(liftingState.totalSets, 3)
        XCTAssertTrue(liftingState.hasUncompletedSet)
        XCTAssertEqual(liftingState.nextSetSummary, "Set 2 · 80 kg × 8")
        XCTAssertFalse(liftingState.isResting(at: now))
        XCTAssertEqual(liftingState.languageCode, "en")

        // Resting state with lbs unit preference and Vietnamese locale
        let restEnd = now.addingTimeInterval(75)
        let restingState = WorkoutLiveActivityStateBuilder.makeContentState(
            draft: draft,
            exercises: SeedData.defaultExercises,
            restEndDate: restEnd,
            restTotalSec: 90,
            restExerciseName: "Bench Press (Barbell)",
            unitPreferences: UnitPreferences(weight: .lbs, distance: .miles, length: .in),
            locale: vi,
            now: now
        )
        XCTAssertTrue(restingState.isResting(at: now))
        XCTAssertEqual(restingState.restTotalSec, 90)
        XCTAssertNotNil(restingState.restStartDate)
        XCTAssertEqual(restingState.languageCode, "vi")
        XCTAssertTrue(restingState.nextSetSummary.contains("lbs"))

        // All sets completed -> hasUncompletedSet == false
        var allDoneDraft = draft
        for i in allDoneDraft.exercises.indices {
            for j in allDoneDraft.exercises[i].sets.indices {
                allDoneDraft.exercises[i].sets[j].completed = true
            }
        }
        let doneState = WorkoutLiveActivityStateBuilder.makeContentState(
            draft: allDoneDraft,
            exercises: SeedData.defaultExercises,
            restEndDate: nil,
            restTotalSec: nil,
            restExerciseName: nil,
            unitPreferences: .default,
            locale: en,
            now: now
        )
        XCTAssertFalse(doneState.hasUncompletedSet)
        XCTAssertEqual(doneState.completedSets, 3)
        XCTAssertEqual(doneState.nextSetSummary, "All sets logged")
    }

    // MARK: - 5. DataStore Integration (Log Set, Deep Links, Control Intents & Snapshot)

    @MainActor
    func testDataStoreLiveActivityLogSetRespectsDropSetChainsAndDeepLinkProtection() async throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = LocalPersistence(baseDirectory: tempDir)
        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        store.appLanguage = .english

        // Pin program for Smart Start / WidgetSnapshot test
        let program = try XCTUnwrap(ProgramCatalog.program(id: "program-ul-hypertrophy-4d"))
        store.pinActiveProgram(program)

        // Start draft with a working set followed by an uncompleted drop set, then a normal set
        store.activeDraft = ActiveWorkoutDraft(
            title: "Chest & Arms",
            startedAt: Date(),
            exercises: [
                WorkoutExerciseLog(
                    id: "we_drop",
                    exerciseId: "bench-press-barbell",
                    restSec: 90,
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 80, reps: 8, setType: .normal, completed: false),
                        WorkoutSet(id: "s2", weightKg: 60, reps: 10, setType: .drop, completed: false),
                        WorkoutSet(id: "s3", weightKg: 80, reps: 8, setType: .normal, completed: false),
                    ]
                )
            ]
        )

        // First Log Set completes s1 (followed by drop set s2) -> should NOT start rest timer
        XCTAssertTrue(store.completeNextUncompletedSetFromLiveActivity())
        XCTAssertEqual(store.activeDraft?.exercises.first?.sets[0].completed, true)
        XCTAssertFalse(store.restTimer.isActive)

        // Second Log Set completes s2 (end of drop chain) -> SHOULD start 90s rest timer
        XCTAssertTrue(store.completeNextUncompletedSetFromLiveActivity())
        XCTAssertEqual(store.activeDraft?.exercises.first?.sets[1].completed, true)
        XCTAssertTrue(store.restTimer.isActive)
        XCTAssertEqual(store.activeDraft?.restTotalSec, 90)

        // Active workout protection: deep link to quickStart or program-next must NOT clobber activeDraft
        let tab = store.handleDeepLink(.startUpNextProgramDay(programId: program.id, dayId: "ul-day-2"))
        XCTAssertEqual(tab, .workout)
        XCTAssertEqual(store.activeDraft?.title, "Chest & Arms")

        await store.handleLiveActivityAction(.launchFromControl(.quickWorkout))
        XCTAssertEqual(store.activeDraft?.title, "Chest & Arms")
        XCTAssertEqual(store.pendingNavigationTab, .workout)

        // Snapshot includes active workout and pinned Up Next day
        let snap = store.makeWidgetSnapshot()
        XCTAssertTrue(snap.hasActiveWorkout)
        XCTAssertEqual(snap.activeWorkoutTitle, "Chest & Arms")
        XCTAssertEqual(snap.upNextProgramId, program.id)
        XCTAssertEqual(snap.upNextDayId, "ul-day-1")

        // When no workout is active, Smart Start launches pinned program's next day
        store.discardActiveWorkout()
        await store.handleLiveActivityAction(.launchFromControl(.smartStart))
        XCTAssertEqual(store.activeDraft?.programId, program.id)
        XCTAssertEqual(store.activeDraft?.programDayId, "ul-day-1")

        store.discardActiveWorkout()
    }

    @MainActor
    func testLiveActivityBridgeFallbackBootstrapInvokesHandlerAndAwaitsCompletion() async {
        let prevHandler = LiveActivityActionBridge.handler
        let prevBootstrap = LiveActivityActionBridge.fallbackBootstrap
        defer {
            LiveActivityActionBridge.handler = prevHandler
            LiveActivityActionBridge.fallbackBootstrap = prevBootstrap
        }

        var received: [LiveActivityAction] = []
        LiveActivityActionBridge.handler = nil
        LiveActivityActionBridge.fallbackBootstrap = {
            LiveActivityActionBridge.handler = { action in
                try? await Task.sleep(for: .milliseconds(10))
                received.append(action)
            }
        }

        await LiveActivityActionBridge.dispatch(.adjustRest(deltaSeconds: 15))
        XCTAssertEqual(received, [.adjustRest(deltaSeconds: 15)])
    }

    func testPostRestContentStateShowsNextExerciseNameWhenSwitchingExercises() {
        let bench = SeedData.defaultExercises.first { $0.id == "bench-press-barbell" }!
        let row = SeedData.defaultExercises.first { $0.id == "barbell-row" }!
        let now = Date()
        let draft = ActiveWorkoutDraft(
            title: "Upper",
            startedAt: now.addingTimeInterval(-300),
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: bench.id,
                    sets: [WorkoutSet(id: "s1", weightKg: 80, reps: 8, completed: true)]
                ),
                WorkoutExerciseLog(
                    id: "e2",
                    exerciseId: row.id,
                    sets: [WorkoutSet(id: "s2", weightKg: 70, reps: 10, completed: false)]
                ),
            ]
        )

        let state = WorkoutLiveActivityStateBuilder.makeContentState(
            draft: draft,
            exercises: SeedData.defaultExercises,
            restEndDate: now.addingTimeInterval(60),
            restTotalSec: 90,
            restExerciseName: bench.name,
            unitPreferences: .default,
            locale: Locale(identifier: "en"),
            now: now
        )
        XCTAssertEqual(state.currentExerciseName, bench.name)
        XCTAssertEqual(state.displayNextExerciseName, row.name)
    }
}
