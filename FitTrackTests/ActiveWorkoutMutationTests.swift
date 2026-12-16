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

    @MainActor
    func testReplaceActiveExerciseScopeForTodayVsEntirePlan() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(tempDir: dir)

        let program = try XCTUnwrap(ProgramCatalog.allPrograms.first)
        _ = store.importProgramToRoutines(program)
        store.pinActiveProgram(program)

        let firstDay = try XCTUnwrap(program.days.first)
        let originalExerciseId = try XCTUnwrap(firstDay.prescriptions.first?.exerciseId)
        let replacement = try XCTUnwrap(store.appData.exercises.first { $0.id != originalExerciseId && $0.kind == .strength })
        let thirdExercise = try XCTUnwrap(store.appData.exercises.first {
            $0.id != originalExerciseId && $0.id != replacement.id && $0.kind == .strength
        })

        // Empty workout has no plan scope
        store.startEmptyWorkout()
        let emptyDraft = try XCTUnwrap(store.activeDraft)
        XCTAssertFalse(store.canApplyExerciseSwapToPlan(in: emptyDraft))

        // Program workout has plan scope
        store.startProgramDay(firstDay, program: program)
        let activeDraft = try XCTUnwrap(store.activeDraft)
        XCTAssertTrue(store.canApplyExerciseSwapToPlan(in: activeDraft))
        let firstLogId = try XCTUnwrap(activeDraft.exercises.first?.id)

        // 1. Switch only for today: leaves program & routines untouched
        store.replaceActiveExercise(
            exerciseLogId: firstLogId,
            with: replacement,
            preserveLoggedSets: false,
            applyToPlan: false
        )
        XCTAssertEqual(store.activeDraft?.exercises.first?.exerciseId, replacement.id)
        let untouchedProgram = try XCTUnwrap(store.resolvedProgram(id: program.id))
        XCTAssertEqual(untouchedProgram.days.first?.prescriptions.first?.exerciseId, originalExerciseId)
        let untouchedRoutine = try XCTUnwrap(store.routines.first { $0.programDayId == firstDay.id })
        XCTAssertEqual(untouchedRoutine.ids.first, originalExerciseId)

        // 2. Restart day and switch for entire plan (including subsequent swap & revert)
        store.startProgramDay(firstDay, program: program)
        let restartedDraft = try XCTUnwrap(store.activeDraft)
        let restartedLogId = try XCTUnwrap(restartedDraft.exercises.first?.id)
        store.replaceActiveExercise(
            exerciseLogId: restartedLogId,
            with: replacement,
            preserveLoggedSets: false,
            applyToPlan: true
        )
        XCTAssertEqual(store.activeDraft?.exercises.first?.exerciseId, replacement.id)
        let updatedProgram = try XCTUnwrap(store.resolvedProgram(id: program.id))
        XCTAssertEqual(updatedProgram.days.first?.prescriptions.first?.exerciseId, replacement.id)
        let updatedRoutine = try XCTUnwrap(store.routines.first { $0.programDayId == firstDay.id })
        XCTAssertEqual(updatedRoutine.ids.first, replacement.id)

        // Persists across reload
        let reloadedStore = makeStore(tempDir: dir)
        let reloadedProgram = try XCTUnwrap(reloadedStore.resolvedProgram(id: program.id))
        XCTAssertEqual(reloadedProgram.days.first?.prescriptions.first?.exerciseId, replacement.id)

        // Chained swap (replacement -> thirdExercise) and revert back to original
        reloadedStore.startProgramDay(try XCTUnwrap(reloadedProgram.days.first), program: reloadedProgram)
        let chainedLogId = try XCTUnwrap(reloadedStore.activeDraft?.exercises.first?.id)
        reloadedStore.replaceActiveExercise(
            exerciseLogId: chainedLogId,
            with: thirdExercise,
            preserveLoggedSets: false,
            applyToPlan: true
        )
        XCTAssertEqual(
            reloadedStore.resolvedProgram(id: program.id)?.days.first?.prescriptions.first?.exerciseId,
            thirdExercise.id
        )

        // 3. Standalone routine swap for all
        let customRoutine = RoutineTemplate(
            id: "routine-custom-test",
            title: "Custom Push",
            subtitle: "Test",
            ids: [originalExerciseId, thirdExercise.id]
        )
        reloadedStore.saveRoutine(customRoutine)
        reloadedStore.startRoutine(customRoutine)
        let customDraft = try XCTUnwrap(reloadedStore.activeDraft)
        XCTAssertTrue(reloadedStore.canApplyExerciseSwapToPlan(in: customDraft))
        let customLogId = try XCTUnwrap(customDraft.exercises.first?.id)
        reloadedStore.replaceActiveExercise(
            exerciseLogId: customLogId,
            with: replacement,
            preserveLoggedSets: false,
            applyToPlan: true
        )
        let savedCustom = try XCTUnwrap(reloadedStore.routines.first { $0.id == customRoutine.id })
        XCTAssertEqual(savedCustom.ids, [replacement.id, thirdExercise.id])
    }

    @MainActor
    func testFinishActiveWorkoutDoesNotFabricateOrOverwriteBodyweightAndStartRoutineUsesUniqueSetIDs() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore(tempDir: dir)

        let todayKey = DateKey.format(Date())
        store.addBodyweight(BodyweightEntry(id: "bw-morning", date: todayKey, weightKg: 71.4))

        // Start a routine with 2 fresh exercises and verify set IDs are globally unique
        store.startRoutine(
            title: "Push",
            exerciseIDs: ["bench-press-barbell", "overhead-press"]
        )
        let draft = try XCTUnwrap(store.activeDraft)
        let setIDs = draft.exercises.flatMap { $0.sets.map(\.id) }
        XCTAssertEqual(Set(setIDs).count, setIDs.count)

        store.setWorkoutSetCompleted(
            exerciseLogId: draft.exercises[0].id,
            setId: draft.exercises[0].sets[0].id,
            completed: true
        )
        XCTAssertTrue(store.finishActiveWorkout())

        // Morning bodyweight must remain 71.4 kg (and never fabricate 75.0 kg)
        XCTAssertEqual(store.appData.bodyweight.count, 1)
        XCTAssertEqual(store.appData.bodyweight.first?.weightKg ?? 0, 71.4, accuracy: 0.01)
    }
}
