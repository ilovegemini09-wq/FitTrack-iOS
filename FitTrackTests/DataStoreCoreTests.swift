import XCTest
@testable import FitTrack

final class DataStoreCoreTests: XCTestCase {
    private func makePersistence() -> LocalPersistence {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack-core-tests-\(UUID().uuidString)", isDirectory: true)
        let suite = "fittrack.core.test.\(UUID().uuidString)"
        addTeardownBlock {
            try? FileManager.default.removeItem(at: dir)
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        return LocalPersistence(baseDirectory: dir, userDefaultsSuiteName: suite)
    }

    @MainActor
    private func makeStore(persistence: LocalPersistence? = nil) -> (store: DataStore, persistence: LocalPersistence) {
        let p = persistence ?? makePersistence()
        let store = DataStore(
            persistence: p,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        return (store, p)
    }

    private func makeWorkout(
        id: String,
        title: String = "Push",
        date: String,
        exerciseId: String = "bench-press-barbell",
        weightKg: Double = 80,
        reps: Int = 8,
        completed: Bool = true
    ) -> WorkoutSession {
        WorkoutSession(
            id: id,
            title: title,
            date: date,
            startedAt: "\(date)T09:00:00Z",
            durationSec: 2400,
            exercises: [
                WorkoutExerciseLog(
                    id: "\(id)-e1",
                    exerciseId: exerciseId,
                    sets: [WorkoutSet(id: "\(id)-s1", weightKg: weightKg, reps: reps, completed: completed)]
                )
            ]
        )
    }

    @MainActor
    func testWorkoutCRUDSortsDescendingAndUpdatesExistingIDInPlace() {
        let (store, _) = makeStore()
        store.saveWorkout(makeWorkout(id: "w-old", title: "Old", date: "2026-12-01"))
        store.saveWorkout(makeWorkout(id: "w-new", title: "New", date: "2026-12-05"))
        store.saveWorkout(makeWorkout(id: "w-mid", title: "Mid", date: "2026-12-03"))

        XCTAssertEqual(store.appData.workouts.map(\.id), ["w-new", "w-mid", "w-old"])

        store.saveWorkout(makeWorkout(id: "w-mid", title: "Mid Updated", date: "2026-12-03", weightKg: 90))
        XCTAssertEqual(store.appData.workouts.count, 3)
        XCTAssertEqual(store.appData.workouts[1].title, "Mid Updated")

        store.deleteWorkout(id: "w-mid")
        XCTAssertEqual(store.appData.workouts.map(\.id), ["w-new", "w-old"])
    }

    @MainActor
    func testBodyweightAddUpsertsSameDateAndDeletesByID() {
        let (store, _) = makeStore()
        store.addBodyweight(BodyweightEntry(id: "bw-1", date: "2026-12-10", weightKg: 76.0, note: "Morning"))
        store.addBodyweight(BodyweightEntry(id: "bw-2", date: "2026-12-10", weightKg: 75.4, note: "Updated"))
        store.addBodyweight(BodyweightEntry(id: "bw-3", date: "2026-12-12", weightKg: 75.0))

        XCTAssertEqual(store.appData.bodyweight.count, 2)
        XCTAssertEqual(store.appData.bodyweight[0].date, "2026-12-12")
        XCTAssertEqual(store.appData.bodyweight[1].weightKg, 75.4)
        XCTAssertEqual(store.appData.bodyweight[1].note, "Updated")

        store.deleteBodyweight(id: "bw-3")
        XCTAssertEqual(store.appData.bodyweight.count, 1)
    }

    @MainActor
    func testMeasurementAddAndDeleteSortsDescending() {
        let (store, _) = makeStore()
        store.addMeasurement(MeasurementEntry(id: "m1", date: "2026-12-01", waistCm: 82.0))
        store.addMeasurement(MeasurementEntry(id: "m2", date: "2026-12-08", waistCm: 80.5))

        XCTAssertEqual(store.appData.measurements.map(\.id), ["m2", "m1"])
        store.deleteMeasurement(id: "m2")
        XCTAssertEqual(store.appData.measurements.map(\.id), ["m1"])
    }

    @MainActor
    func testDeleteExerciseRemovesFromActiveDraftAndTracksDeletedDefaultID() {
        let (store, persistence) = makeStore()
        store.startEmptyWorkout()
        store.updateActiveDraft { draft in
            draft.exercises.append(
                WorkoutExerciseLog(
                    id: "log-burpees",
                    exerciseId: "burpees",
                    sets: [WorkoutSet(id: "s1", weightKg: 0, reps: 10, completed: false)]
                )
            )
        }
        XCTAssertTrue(store.activeDraft?.exercises.contains(where: { $0.exerciseId == "burpees" }) == true)

        store.deleteExercise(id: "burpees")
        XCTAssertFalse(store.appData.exercises.contains(where: { $0.id == "burpees" }))
        XCTAssertFalse(store.activeDraft?.exercises.contains(where: { $0.exerciseId == "burpees" }) == true)
        XCTAssertTrue(persistence.loadDeletedDefaultExerciseIDs().contains("burpees"))
    }

    @MainActor
    func testImportAppDataRestoresMissingDefaultsAndClearsActiveDraft() {
        let (store, _) = makeStore()
        store.startEmptyWorkout()
        XCTAssertNotNil(store.activeDraft)

        let imported = AppData(
            schemaVersion: 1,
            exercises: [
                ExerciseDefinition(
                    id: "custom-press",
                    name: "Custom Press",
                    muscleGroup: .chest,
                    equipment: "Machine",
                    kind: .strength,
                    isCustom: true
                )
            ],
            workouts: [makeWorkout(id: "imported-w1", date: "2026-12-04")],
            bodyweight: [],
            measurements: [],
            goals: UserGoals(weeklyWorkouts: 5, weeklyVolumeKg: 30000, targetBodyweightKg: 72, startBodyweightKg: 78)
        )

        store.importAppData(imported)
        XCTAssertNil(store.activeDraft)
        XCTAssertEqual(store.appData.workouts.map(\.id), ["imported-w1"])
        XCTAssertTrue(store.appData.exercises.contains(where: { $0.id == "custom-press" }))
        XCTAssertTrue(store.appData.exercises.contains(where: { $0.id == "bench-press-barbell" }))
    }

    @MainActor
    func testHomeBentoBlockAddResizeRemovePersistsAcrossReload() {
        let persistence = makePersistence()
        let (store1, _) = makeStore(persistence: persistence)
        let initialCount = store1.homeBentoItems.count

        store1.addHomeBentoBlock(.steps, size: .square)
        XCTAssertEqual(store1.homeBentoItems.count, initialCount + 1)
        let added = store1.homeBentoItems.last!
        store1.resizeHomeBentoBlock(id: added.id, to: .wide)

        let (store2, _) = makeStore(persistence: persistence)
        XCTAssertEqual(store2.homeBentoItems.last?.kind, .steps)
        XCTAssertEqual(store2.homeBentoItems.last?.size, .wide)

        store2.removeHomeBentoBlock(id: added.id)
        XCTAssertEqual(store2.homeBentoItems.count, initialCount)
    }

    @MainActor
    func testGoalUpdatePersistsAcrossDataStoreReload() {
        let persistence = makePersistence()
        let (store1, _) = makeStore(persistence: persistence)
        let updatedGoals = UserGoals(weeklyWorkouts: 6, weeklyVolumeKg: 42000, targetBodyweightKg: 70.5, startBodyweightKg: 76.0)
        store1.updateGoals(updatedGoals)

        let (store2, _) = makeStore(persistence: persistence)
        XCTAssertEqual(store2.appData.goals, updatedGoals)
    }

    func testAnalyticsEngineCalendarAnalyticsStreaksAndDaySummaries() {
        let workouts = [
            makeWorkout(id: "w1", title: "Day 1", date: "2026-12-14", weightKg: 100, reps: 5),
            makeWorkout(id: "w2", title: "Day 2", date: "2026-12-15", weightKg: 105, reps: 5),
            makeWorkout(id: "w3", title: "Day 3", date: "2026-12-16", weightKg: 110, reps: 5),
        ]

        let calendar = AnalyticsEngine.computeCalendarAnalytics(
            workouts: workouts,
            exercises: SeedData.defaultExercises,
            weeklyWorkoutGoal: 4,
            todayKey: "2026-12-16"
        )

        XCTAssertEqual(calendar.currentDailyStreak, 3)
        XCTAssertEqual(calendar.bestDailyStreak, 3)
        XCTAssertEqual(calendar.dayMap.count, 3)
        XCTAssertEqual(calendar.dayMap["2026-12-16"]?.sessionsCount, 1)
        XCTAssertEqual(calendar.dayMap["2026-12-16"]?.totalVolumeKg ?? 0, 550, accuracy: 0.01)
    }

    func testAnalyticsEngineCelebrationInsightsDetectsNewPRsAndVolumeDelta() {
        let prev = makeWorkout(id: "w-prev", title: "Prev", date: "2026-12-10", weightKg: 80, reps: 8)
        let curr = makeWorkout(id: "w-curr", title: "Curr", date: "2026-12-15", weightKg: 100, reps: 8)

        let insights = AnalyticsEngine.computeCelebrationInsights(
            session: curr,
            previousWorkouts: [prev],
            exercises: SeedData.defaultExercises,
            goals: UserGoals()
        )

        XCTAssertFalse(insights.brokenPRs.isEmpty)
        XCTAssertEqual(insights.totalVolumeKg, 800, accuracy: 0.01)
        XCTAssertEqual(insights.workingSetsCount, 1)
    }

    func testDateKeyFormatParseAddDaysAndMondayStart() {
        let date = DateKey.parse("2026-12-16") // Wednesday
        XCTAssertEqual(DateKey.format(date), "2026-12-16")
        XCTAssertEqual(DateKey.addDays(2, to: "2026-12-16"), "2026-12-18")
        XCTAssertEqual(DateKey.daysBetween("2026-12-10", "2026-12-16"), 6)
        XCTAssertEqual(DateKey.mondayStartKey(for: "2026-12-16"), "2026-12-14")
        XCTAssertEqual(DateKey.formatDurationMMSS(125), "02:05")
        XCTAssertEqual(DateKey.parseDurationMMSS("02:05"), 125)
    }
}
