import XCTest
@testable import FitTrack

final class ActiveWorkoutMutationTests: XCTestCase {
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack_active_mut_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @MainActor
    private func makeStore(tempDir: URL) -> DataStore {
        DataStore(
            persistence: LocalPersistence(baseDirectory: tempDir),
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
    }

    @MainActor
    func testMoveAndReorderActiveExercisesWithBoundsSafety() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(tempDir: dir)

        store.activeDraft = ActiveWorkoutDraft(
            title: "Upper",
            exercises: [
                WorkoutExerciseLog(id: "ex1", exerciseId: "bench-press-barbell", sets: [WorkoutSet(id: "s1", weightKg: 60, reps: 8, completed: false)]),
                WorkoutExerciseLog(id: "ex2", exerciseId: "barbell-row", sets: [WorkoutSet(id: "s2", weightKg: 60, reps: 8, completed: false)]),
                WorkoutExerciseLog(id: "ex3", exerciseId: "overhead-press", sets: [WorkoutSet(id: "s3", weightKg: 40, reps: 8, completed: false)]),
            ]
        )

        // Out-of-bounds move up on first item is no-op
        store.moveActiveExercise(id: "ex1", direction: -1)
        XCTAssertEqual(store.activeDraft?.exercises.map(\.id), ["ex1", "ex2", "ex3"])

        // Move ex2 up
        store.moveActiveExercise(id: "ex2", direction: -1)
        XCTAssertEqual(store.activeDraft?.exercises.map(\.id), ["ex2", "ex1", "ex3"])

        // Drag reorder ex3 to index 0
        store.reorderActiveExercises(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(store.activeDraft?.exercises.map(\.id), ["ex3", "ex2", "ex1"])
    }

    @MainActor
    func testReplaceActiveExerciseSmartPrefillAndCrossKindSwap() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(tempDir: dir)

        let dbBench = store.appData.exercises.first { $0.id == "bench-press-dumbbell" }!
        let inclineWalk = store.appData.exercises.first { $0.id == "incline-treadmill-walk" }!

        store.activeDraft = ActiveWorkoutDraft(
            title: "Push",
            exercises: [
                WorkoutExerciseLog(
                    id: "ex1",
                    exerciseId: "bench-press-barbell",
                    restSec: 120,
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 80, reps: 8, completed: true),
                        WorkoutSet(id: "s2", weightKg: 80, reps: 8, completed: false),
                    ]
                )
            ]
        )

        // Preserve completed sets when swapping same kind
        store.replaceActiveExercise(exerciseLogId: "ex1", with: dbBench, preserveLoggedSets: true)
        XCTAssertEqual(store.activeDraft?.exercises[0].exerciseId, "bench-press-dumbbell")
        XCTAssertEqual(store.activeDraft?.exercises[0].sets.count, 2)
        XCTAssertEqual(store.activeDraft?.exercises[0].sets[0].completed, true)
        XCTAssertEqual(store.activeDraft?.exercises[0].sets[0].weightKg, 80)
        XCTAssertEqual(store.activeDraft?.exercises[0].sets[1].completed, false)

        // Cross-kind swap to treadmill resets sets, restSec=0, countTowardDailySteps=true
        store.replaceActiveExercise(exerciseLogId: "ex1", with: inclineWalk, preserveLoggedSets: false)
        XCTAssertEqual(store.activeDraft?.exercises[0].exerciseId, "incline-treadmill-walk")
        XCTAssertEqual(store.activeDraft?.exercises[0].restSec, 0)
        XCTAssertEqual(store.activeDraft?.exercises[0].countTowardDailySteps, true)
    }

    @MainActor
    func testFinishActiveWorkoutFreezesEstimatedSteps() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(tempDir: dir)

        store.activeDraft = ActiveWorkoutDraft(
            title: "Cardio",
            startedAt: Date().addingTimeInterval(-1800),
            exercises: [
                WorkoutExerciseLog(
                    id: "ex_walk",
                    exerciseId: "incline-treadmill-walk",
                    restSec: 0,
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 0, reps: 1, distanceKm: 2.4, durationSec: 1800, completed: true, inclinePercent: 12.0)
                    ],
                    countTowardDailySteps: true
                )
            ]
        )

        XCTAssertTrue(store.finishActiveWorkout())
        let saved = try XCTUnwrap(store.appData.workouts.first)
        let savedSteps = try XCTUnwrap(saved.exercises.first?.sets.first?.estimatedSteps)
        XCTAssertGreaterThan(savedSteps, 3000)

        let todaySnap = store.resolvedTodayActivitySnapshot()
        XCTAssertEqual(todaySnap.treadmillSteps, Double(savedSteps))
    }
}
