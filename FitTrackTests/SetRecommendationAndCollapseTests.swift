import XCTest
@testable import FitTrack

final class SetRecommendationAndCollapseTests: XCTestCase {
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("FitTrackRecTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func makeBench() -> ExerciseDefinition {
        ExerciseDefinition(id: "bench-press-barbell", name: "Bench Press", muscleGroup: .chest, equipment: "Barbell", kind: .strength)
    }

    private func makePullUp() -> ExerciseDefinition {
        ExerciseDefinition(id: "pull-up", name: "Pull Up", muscleGroup: .lats, equipment: "Bodyweight", kind: .reps)
    }

    private func makeWalk() -> ExerciseDefinition {
        ExerciseDefinition(id: "incline-treadmill-walk", name: "Incline Walk", muscleGroup: .cardio, equipment: "Treadmill", kind: .cardio)
    }

    // MARK: - Layer A: Pre-Workout History Recommendations

    func testEasyRPETriggersPlateRoundedWeightBumpAndPreservesWarmup() {
        let bench = makeBench()
        let history = [
            WorkoutSession(
                id: "w1",
                title: "Push",
                date: "2026-12-10",
                startedAt: "2026-12-10T10:00:00Z",
                durationSec: 2700,
                exercises: [
                    WorkoutExerciseLog(
                        id: "e1",
                        exerciseId: bench.id,
                        sets: [
                            WorkoutSet(id: "w", weightKg: 40, reps: 10, setType: .warmup, completed: true),
                            WorkoutSet(id: "s1", weightKg: 80, reps: 8, rpe: 7.0, setType: .normal, completed: true),
                            WorkoutSet(id: "s2", weightKg: 80, reps: 8, rpe: 7.5, setType: .normal, completed: true),
                        ]
                    )
                ]
            )
        ]

        let res = SetRecommendationEngine.recommendInitialSets(
            for: bench,
            workouts: history,
            unitPreferences: .default
        )
        XCTAssertEqual(res.sets.count, 3)
        XCTAssertEqual(res.sets[0].weightKg, 40, accuracy: 0.001) // Warm-up untouched
        XCTAssertEqual(res.sets[1].weightKg, 82.5, accuracy: 0.001) // +2.5 kg plate bump
        XCTAssertEqual(res.sets[2].weightKg, 82.5, accuracy: 0.001)
        XCTAssertNotNil(res.hintText)
    }

    func testModerateRPETriggersRepBumpAndHighFatigueConsolidates() {
        let bench = makeBench()

        let moderateHistory = [
            WorkoutSession(
                id: "w1",
                title: "Push",
                date: "2026-12-10",
                startedAt: "2026-12-10T10:00:00Z",
                durationSec: 2700,
                exercises: [
                    WorkoutExerciseLog(
                        id: "e1",
                        exerciseId: bench.id,
                        sets: [
                            WorkoutSet(id: "s1", weightKg: 80, reps: 8, rpe: 8.0, setType: .normal, completed: true),
                            WorkoutSet(id: "s2", weightKg: 80, reps: 8, rpe: 8.5, setType: .normal, completed: true),
                        ]
                    )
                ]
            )
        ]

        let modRes = SetRecommendationEngine.recommendInitialSets(for: bench, workouts: moderateHistory)
        XCTAssertEqual(modRes.sets[0].weightKg, 80, accuracy: 0.001)
        XCTAssertEqual(modRes.sets[0].reps, 9)
        XCTAssertEqual(modRes.sets[1].reps, 9)
        XCTAssertNotNil(modRes.hintText)

        let hardHistory = [
            WorkoutSession(
                id: "w2",
                title: "Push",
                date: "2026-12-12",
                startedAt: "2026-12-12T10:00:00Z",
                durationSec: 2700,
                exercises: [
                    WorkoutExerciseLog(
                        id: "e2",
                        exerciseId: bench.id,
                        sets: [
                            WorkoutSet(id: "h1", weightKg: 80, reps: 8, rpe: 9.5, setType: .normal, completed: true),
                            WorkoutSet(id: "h2", weightKg: 80, reps: 7, rpe: 10.0, setType: .failure, completed: true),
                        ]
                    )
                ]
            )
        ]

        let hardRes = SetRecommendationEngine.recommendInitialSets(for: bench, workouts: hardHistory)
        XCTAssertEqual(hardRes.sets[0].weightKg, 80, accuracy: 0.001)
        XCTAssertEqual(hardRes.sets[0].reps, 8)
        XCTAssertEqual(hardRes.sets[1].reps, 7)
        XCTAssertNotNil(hardRes.hintText)
    }

    func testRepsAndCardioHistoryProgression() {
        let pullup = makePullUp()
        let repsHistory = [
            WorkoutSession(
                id: "w1",
                title: "Pull",
                date: "2026-12-10",
                startedAt: "2026-12-10T10:00:00Z",
                durationSec: 2400,
                exercises: [
                    WorkoutExerciseLog(
                        id: "e1",
                        exerciseId: pullup.id,
                        sets: [
                            WorkoutSet(id: "r1", weightKg: 0, reps: 10, rpe: 7.5, completed: true),
                            WorkoutSet(id: "r2", weightKg: 0, reps: 10, rpe: 8.0, completed: true),
                        ]
                    )
                ]
            )
        ]
        let repsRes = SetRecommendationEngine.recommendInitialSets(for: pullup, workouts: repsHistory)
        XCTAssertEqual(repsRes.sets[0].reps, 11)
        XCTAssertEqual(repsRes.sets[1].reps, 11)

        let walk = makeWalk()
        let cardioDistHistory = [
            WorkoutSession(
                id: "w2",
                title: "Cardio",
                date: "2026-12-11",
                startedAt: "2026-12-11T10:00:00Z",
                durationSec: 1800,
                exercises: [
                    WorkoutExerciseLog(
                        id: "c1",
                        exerciseId: walk.id,
                        sets: [
                            WorkoutSet(id: "cs1", weightKg: 0, reps: 1, distanceKm: 4.0, durationSec: 1800, rpe: 7.0, completed: true),
                        ]
                    )
                ]
            )
        ]
        let distRes = SetRecommendationEngine.recommendInitialSets(for: walk, workouts: cardioDistHistory)
        XCTAssertEqual(distRes.sets[0].distanceKm ?? 0, 4.2, accuracy: 0.01)

        let cardioDurHistory = [
            WorkoutSession(
                id: "w3",
                title: "Cardio",
                date: "2026-12-12",
                startedAt: "2026-12-12T10:00:00Z",
                durationSec: 1800,
                exercises: [
                    WorkoutExerciseLog(
                        id: "c2",
                        exerciseId: walk.id,
                        sets: [
                            WorkoutSet(id: "cs2", weightKg: 0, reps: 1, distanceKm: 0, durationSec: 1800, rpe: 6.5, completed: true),
                        ]
                    )
                ]
            )
        ]
        let durRes = SetRecommendationEngine.recommendInitialSets(for: walk, workouts: cardioDurHistory)
        XCTAssertEqual(durRes.sets[0].durationSec, 1920)
    }

    // MARK: - Layer B: Live Intra-Session Adaptation

    func testAdaptRemainingSetsHandlesWeightAnchorPyramidDropSetsAndManualEdits() {
        // 1. Anchor heavier than planned + pyramid delta preserved + manual edit protected
        let hist = [
            WorkoutSet(id: "h1", weightKg: 60, reps: 10, setType: .normal, completed: true),
            WorkoutSet(id: "h2", weightKg: 70, reps: 10, setType: .normal, completed: true),
            WorkoutSet(id: "h3", weightKg: 80, reps: 10, setType: .normal, completed: true),
            WorkoutSet(id: "h4", weightKg: 64, reps: 12, setType: .drop, completed: true),
        ]
        let current = [
            WorkoutSet(id: "s1", weightKg: 65, reps: 10, setType: .normal, completed: true),
            WorkoutSet(id: "s2", weightKg: 70, reps: 10, setType: .normal, completed: false),
            WorkoutSet(id: "s3", weightKg: 99, reps: 6, setType: .normal, completed: false), // manually edited
            WorkoutSet(id: "s4", weightKg: 50, reps: 10, setType: .drop, completed: false),
        ]

        let res = SetRecommendationEngine.adaptRemainingSets(
            in: current,
            afterCompletedIndex: 0,
            kind: .strength,
            historicalSets: hist,
            manuallyEditedSetIDs: ["s3"]
        )
        XCTAssertEqual(res.sets[1].weightKg, 75, accuracy: 0.01) // 65 + (70 - 60) pyramid delta
        XCTAssertEqual(res.sets[2].weightKg, 99, accuracy: 0.01) // Manual edit preserved!
        XCTAssertEqual(res.sets[2].reps, 6)
        XCTAssertEqual(res.sets[3].weightKg, 52.5, accuracy: 0.01) // ~80% of 65 rounded to 2.5
        XCTAssertEqual(res.sets[3].reps, 12) // +2 reps
        XCTAssertNotNil(res.hintText)

        // 2. Easy RPE (<= 6.5) nudges next working set up
        let easyCurrent = [
            WorkoutSet(id: "e1", weightKg: 80, reps: 10, rpe: 6.0, setType: .normal, completed: true),
            WorkoutSet(id: "e2", weightKg: 80, reps: 10, setType: .normal, completed: false),
        ]
        let easyRes = SetRecommendationEngine.adaptRemainingSets(
            in: easyCurrent,
            afterCompletedIndex: 0,
            kind: .strength,
            historicalSets: [],
            manuallyEditedSetIDs: []
        )
        XCTAssertEqual(easyRes.sets[1].weightKg, 82.5, accuracy: 0.01)

        // 3. Max effort RPE 10 on heavy weight reduces next set by 5% rounded
        let maxCurrent = [
            WorkoutSet(id: "m1", weightKg: 100, reps: 5, rpe: 10.0, setType: .normal, completed: true),
            WorkoutSet(id: "m2", weightKg: 100, reps: 5, setType: .normal, completed: false),
        ]
        let maxRes = SetRecommendationEngine.adaptRemainingSets(
            in: maxCurrent,
            afterCompletedIndex: 0,
            kind: .strength,
            historicalSets: [],
            manuallyEditedSetIDs: []
        )
        XCTAssertEqual(maxRes.sets[1].weightKg, 95, accuracy: 0.01)
    }

    // MARK: - Smart Focus Mode Collapse & DataStore Integration

    @MainActor
    func testSmartFocusModeInitialCollapseToggleAndAutoAdvance() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = DataStore(
            persistence: LocalPersistence(baseDirectory: tempDir),
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        store.startRoutine(
            title: "Upper Test",
            exerciseIDs: ["bench-press-barbell", "barbell-row", "overhead-press"]
        )

        let draft = try XCTUnwrap(store.activeDraft)
        XCTAssertEqual(draft.exercises.count, 3)
        // Smart Focus Mode: first expanded, others minimized
        XCTAssertEqual(draft.collapsedExerciseIDs, [draft.exercises[1].id, draft.exercises[2].id])

        // Manual toggle works both ways
        store.toggleExerciseCollapsed(exerciseLogId: draft.exercises[1].id)
        XCTAssertFalse(store.activeDraft?.collapsedExerciseIDs.contains(draft.exercises[1].id) ?? true)
        store.toggleExerciseCollapsed(exerciseLogId: draft.exercises[1].id)
        XCTAssertTrue(store.activeDraft?.collapsedExerciseIDs.contains(draft.exercises[1].id) ?? false)

        // autoAdvanceAfterExerciseFinished is a no-op if exercise still has incomplete sets
        let ex0Id = draft.exercises[0].id
        store.autoAdvanceAfterExerciseFinished(exerciseLogId: ex0Id)
        XCTAssertFalse(store.activeDraft?.collapsedExerciseIDs.contains(ex0Id) ?? true)

        // Complete all sets of ex0 -> auto-advance collapses ex0 and opens ex1
        for s in draft.exercises[0].sets {
            store.setWorkoutSetCompleted(exerciseLogId: ex0Id, setId: s.id, completed: true)
        }
        store.autoAdvanceAfterExerciseFinished(exerciseLogId: ex0Id)
        XCTAssertTrue(store.activeDraft?.collapsedExerciseIDs.contains(ex0Id) ?? false)
        XCTAssertFalse(store.activeDraft?.collapsedExerciseIDs.contains(draft.exercises[1].id) ?? true)
    }

    func testActiveWorkoutDraftLegacyJSONDecodeDefaultsNewFields() throws {
        let legacyJSON = """
        {
          "title": "Legacy Draft",
          "startedAt": 756000000,
          "exercises": []
        }
        """
        let decoded = try JSONDecoder().decode(ActiveWorkoutDraft.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.collapsedExerciseIDs, [])
        XCTAssertEqual(decoded.manuallyEditedSetIDs, [])
        XCTAssertEqual(decoded.recommendationHintsByExerciseID, [:])
    }
}
