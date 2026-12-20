import XCTest
@testable import FitTrack

final class AnalyticsEngineTests: XCTestCase {
    func testEpley1RMFormula() {
        XCTAssertEqual(AnalyticsEngine.estimate1RM(weightKg: 100, reps: 1), 100)
        XCTAssertEqual(AnalyticsEngine.estimate1RM(weightKg: 100, reps: 10), 133.3, accuracy: 0.05)
        XCTAssertEqual(AnalyticsEngine.estimate1RM(weightKg: 0, reps: 10), 0)
    }

    func testUnilateralVolumeMultipliesByTwo() {
        let unilateralEx = ExerciseDefinition(
            id: "dumbbell-row",
            name: "Dumbbell Row",
            muscleGroup: .lats,
            equipment: "Dumbbell",
            kind: .strength,
            isUnilateral: true
        )
        let session = WorkoutSession(
            id: "w1",
            title: "Pull",
            date: "2026-12-01",
            startedAt: "2026-12-01T10:00:00Z",
            durationSec: 1800,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "dumbbell-row",
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 30, reps: 10, completed: true),
                        WorkoutSet(id: "s2", weightKg: 30, reps: 10, completed: false),
                    ]
                )
            ]
        )

        let vol = AnalyticsEngine.computeWorkoutVolume(session, exercises: [unilateralEx])
        XCTAssertEqual(vol, 600) // 30 * 10 * 2 (uncompleted set ignored)
    }

    func testWarmupSetsExcludedFromPRs() {
        let bench = ExerciseDefinition(
            id: "bench-press-barbell",
            name: "Bench Press (Barbell)",
            muscleGroup: .chest,
            equipment: "Barbell",
            kind: .strength
        )
        let w1 = WorkoutSession(
            id: "w1",
            title: "Push 1",
            date: "2026-12-01",
            startedAt: "2026-12-01T10:00:00Z",
            durationSec: 2400,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 80, reps: 5, setType: .normal, completed: true)
                    ]
                )
            ]
        )
        let w2 = WorkoutSession(
            id: "w2",
            title: "Push 2",
            date: "2026-12-03",
            startedAt: "2026-12-03T10:00:00Z",
            durationSec: 2400,
            exercises: [
                WorkoutExerciseLog(
                    id: "e2",
                    exerciseId: "bench-press-barbell",
                    sets: [
                        WorkoutSet(id: "s2", weightKg: 120, reps: 5, setType: .warmup, completed: true),
                        WorkoutSet(id: "s3", weightKg: 75, reps: 5, setType: .normal, completed: true),
                    ]
                )
            ]
        )

        let prs = AnalyticsEngine.computePRTimeline([w1, w2], exercises: [bench], window: StatsTimeframe.standard(.all).resolve())
        XCTAssertTrue(prs.isEmpty, "Warmup set must never trigger a PR milestone.")

        let celebration = AnalyticsEngine.computeCelebrationInsights(
            session: w2,
            previousWorkouts: [w1],
            exercises: [bench],
            goals: UserGoals()
        )
        XCTAssertTrue(celebration.brokenPRs.isEmpty, "Warmup set must never appear in celebration PRs.")
    }

    func testBodyweight7DayMovingAverage() {
        let entries = [
            BodyweightEntry(id: "1", date: "2026-12-01", weightKg: 80.0),
            BodyweightEntry(id: "2", date: "2026-12-03", weightKg: 79.0),
            BodyweightEntry(id: "3", date: "2026-12-07", weightKg: 78.0),
        ]
        let series = AnalyticsEngine.computeBodyweightSeries(entries, window: StatsTimeframe.standard(.all).resolve())
        XCTAssertEqual(series.count, 3)
        XCTAssertEqual(series[2].movingAvg7d, 79.0, accuracy: 0.01)
    }

    func testMobilityExercisesExcludedFromMuscleSplitAndPRs() {
        let bench = ExerciseDefinition(id: "bench", name: "Bench", muscleGroup: .chest, equipment: "Barbell", kind: .strength)
        let chestStretch = ExerciseDefinition(id: "doorway-chest-stretch", name: "Doorway Chest Stretch", muscleGroup: .chest, equipment: "Bodyweight", kind: .reps, role: .stretch)

        let session = WorkoutSession(
            id: "w_mob",
            title: "Upper",
            date: "2026-12-10",
            startedAt: "2026-12-10T10:00:00Z",
            durationSec: 3600,
            exercises: [
                WorkoutExerciseLog(
                    id: "l1",
                    exerciseId: "bench",
                    sets: [WorkoutSet(id: "s1", weightKg: 80, reps: 8, completed: true)]
                ),
                WorkoutExerciseLog(
                    id: "l2",
                    exerciseId: "doorway-chest-stretch",
                    sets: [
                        WorkoutSet(id: "s2", weightKg: 0, reps: 1, durationSec: 45, setType: .warmup, completed: true),
                        WorkoutSet(id: "s3", weightKg: 0, reps: 1, durationSec: 45, completed: true),
                    ]
                ),
            ]
        )

        let split = AnalyticsEngine.computeMuscleGroupSplit([session], exercises: [bench, chestStretch], window: StatsTimeframe.standard(.all).resolve())
        XCTAssertEqual(split.count, 1)
        XCTAssertEqual(split[0].sets, 1, "Mobility/stretch sets must not inflate working-set muscle split counts.")

        let prs = AnalyticsEngine.computePRTimeline([session, session], exercises: [bench, chestStretch], window: StatsTimeframe.standard(.all).resolve())
        XCTAssertTrue(prs.allSatisfy { $0.exerciseId != "doorway-chest-stretch" })
    }
}
