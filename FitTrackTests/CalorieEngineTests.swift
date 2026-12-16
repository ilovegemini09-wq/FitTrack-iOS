import XCTest
@testable import FitTrack

final class CalorieEngineTests: XCTestCase {
    private let benchDef = ExerciseDefinition(
        id: "bench-press-barbell",
        name: "Bench Press (Barbell)",
        muscleGroup: .chest,
        equipment: "Barbell",
        kind: .strength
    )

    private let runDef = ExerciseDefinition(
        id: "running-treadmill",
        name: "Running",
        muscleGroup: .cardio,
        equipment: "Cardio",
        kind: .cardio
    )

    func testMifflinStJeorBMRAndTDEE() {
        let male = BiometricProfileInput(
            gender: .male,
            ageYears: 30,
            heightCm: 180,
            weightKg: 80,
            activityLevel: .moderatelyActive
        )
        // 10*80 + 6.25*180 - 5*30 + 5 = 800 + 1125 - 150 + 5 = 1780
        XCTAssertEqual(CalorieEngine.computeBMR(biometrics: male), 1780)
        XCTAssertEqual(CalorieEngine.computeTDEE(biometrics: male), (1780 * 1.55).rounded())

        let female = BiometricProfileInput(
            gender: .female,
            ageYears: 28,
            heightCm: 165,
            weightKg: 60,
            activityLevel: .lightlyActive
        )
        // 10*60 + 6.25*165 - 5*28 - 161 = 600 + 1031.25 - 140 - 161 = 1330.25 -> 1330
        XCTAssertEqual(CalorieEngine.computeBMR(biometrics: female), 1330)
    }

    func testTier1ActiveEnergyTakesPrecedenceAndAvoidsDoubleCounting() {
        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 178, weightKg: 78)
        let session = WorkoutSession(
            id: "w1",
            title: "Push",
            date: "2026-12-06",
            startedAt: "2026-12-06T09:00:00Z",
            durationSec: 3600,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 100, reps: 5, rpe: 9.0, completed: true)
                    ]
                )
            ]
        )

        let workoutMetrics = WorkoutHealthMetrics(
            workoutId: "w1",
            activeEnergyKcal: 412,
            averageHeartRateBpm: 142
        )

        let workoutEst = CalorieEngine.estimateWorkoutBurn(
            session: session,
            exercises: [benchDef],
            biometrics: biometrics,
            healthMetrics: workoutMetrics
        )
        XCTAssertEqual(workoutEst.tier, .tier1ActiveEnergy)
        XCTAssertEqual(workoutEst.caloriesKcal, 412)

        // Daily summary with HealthKit activeEnergyBurned must use HK directly without adding workoutKcal on top
        let snapshot = HealthKitDailySnapshot(
            dateKey: "2026-12-06",
            steps: 9000,
            walkingRunningDistanceKm: 6.5,
            activeEnergyKcal: 650
        )
        let daily = CalorieEngine.computeDailySummary(
            dateKey: "2026-12-06",
            workouts: [session],
            exercises: [benchDef],
            biometrics: biometrics,
            dailySnapshot: snapshot,
            workoutMetricsByID: ["w1": workoutMetrics]
        )
        XCTAssertEqual(daily.tier, .tier1ActiveEnergy)
        XCTAssertEqual(daily.activeKcal, 650)
        XCTAssertEqual(daily.totalEstimatedKcal, daily.bmrKcal + 650)
    }

    func testTier2KeytelHeartRateFormulaWhenActiveEnergyMissing() {
        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 180, weightKg: 80)
        let session = WorkoutSession(
            id: "w_hr",
            title: "Pull",
            date: "2026-12-06",
            startedAt: "2026-12-06T10:00:00Z",
            durationSec: 3600,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    sets: [WorkoutSet(id: "s1", weightKg: 80, reps: 8, completed: true)]
                )
            ]
        )
        let hrOnlyMetrics = WorkoutHealthMetrics(
            workoutId: "w_hr",
            activeEnergyKcal: nil,
            averageHeartRateBpm: 140
        )

        let est = CalorieEngine.estimateWorkoutBurn(
            session: session,
            exercises: [benchDef],
            biometrics: biometrics,
            healthMetrics: hrOnlyMetrics
        )
        XCTAssertEqual(est.tier, .tier2HeartRateKeytel)
        XCTAssertEqual(est.averageHeartRateBpm, 140)

        // Expected male Keytel: (-55.0969 + 0.6309*140 + 0.1988*80 + 0.2017*30) / 4.184 * 60
        let hrTerm: Double = 0.6309 * 140.0
        let weightTerm: Double = 0.1988 * 80.0
        let ageTerm: Double = 0.2017 * 30.0
        let kcalPerMin: Double = (-55.0969 + hrTerm + weightTerm + ageTerm) / 4.184
        let expected: Double = (kcalPerMin * 60.0).rounded()
        XCTAssertEqual(est.caloriesKcal, expected)

        // Female Keytel should differ from Male Keytel
        let femaleKcal = CalorieEngine.computeKeytelCalories(
            gender: .female,
            ageYears: 30,
            weightKg: 65,
            averageHeartRateBpm: 140,
            durationSeconds: 3600
        )
        XCTAssertGreaterThan(femaleKcal, 0)
    }

    func testTier3DynamicMETScalingByRPEAndWarmupExclusion() {
        let lightSession = WorkoutSession(
            id: "w_light",
            title: "Light",
            date: "2026-12-06",
            startedAt: "2026-12-06T08:00:00Z",
            durationSec: 3600,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 50, reps: 10, rpe: 5.0, setType: .normal, completed: true)
                    ]
                )
            ]
        )
        XCTAssertEqual(CalorieEngine.computeDynamicMET(for: lightSession, exercises: [benchDef]), 3.5)

        let moderateSession = WorkoutSession(
            id: "w_mod",
            title: "Moderate",
            date: "2026-12-06",
            startedAt: "2026-12-06T08:00:00Z",
            durationSec: 3600,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    sets: [
                        // Warmup RPE 4 should be ignored
                        WorkoutSet(id: "s0", weightKg: 40, reps: 10, rpe: 4.0, setType: .warmup, completed: true),
                        WorkoutSet(id: "s1", weightKg: 80, reps: 8, rpe: 7.0, setType: .normal, completed: true),
                    ]
                )
            ]
        )
        XCTAssertEqual(CalorieEngine.computeDynamicMET(for: moderateSession, exercises: [benchDef]), 5.0)

        let heavySession = WorkoutSession(
            id: "w_heavy",
            title: "Heavy",
            date: "2026-12-06",
            startedAt: "2026-12-06T08:00:00Z",
            durationSec: 3600,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 110, reps: 3, rpe: 8.5, setType: .normal, completed: true)
                    ]
                )
            ]
        )
        XCTAssertEqual(CalorieEngine.computeDynamicMET(for: heavySession, exercises: [benchDef]), 6.0)

        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 175, weightKg: 80)
        let est = CalorieEngine.estimateWorkoutBurn(
            session: heavySession,
            exercises: [benchDef],
            biometrics: biometrics,
            healthMetrics: nil
        )
        XCTAssertEqual(est.tier, .tier3EstimatedMET)
        XCTAssertEqual(est.metUsed, 6.0)
        XCTAssertEqual(est.caloriesKcal, 480) // 6.0 * 80 * 1.0 hr
    }

    func testTier3StepAndDistanceCombinedWithoutCardioDoubleCount() {
        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 180, weightKg: 80)
        let cardioSession = WorkoutSession(
            id: "w_run",
            title: "Run",
            date: "2026-12-06",
            startedAt: "2026-12-06T07:00:00Z",
            durationSec: 1800,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "running-treadmill",
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 0, reps: 1, distanceKm: 5.0, durationSec: 1800, completed: true)
                    ]
                )
            ]
        )

        // Total daily walking+running distance is 8.0 km, of which 5.0 km was already logged in cardioSession -> net 3.0 km
        let snapshot = HealthKitDailySnapshot(
            dateKey: "2026-12-06",
            steps: 10000,
            walkingRunningDistanceKm: 8.0,
            activeEnergyKcal: nil
        )

        let daily = CalorieEngine.computeDailySummary(
            dateKey: "2026-12-06",
            workouts: [cardioSession],
            exercises: [runDef],
            biometrics: biometrics,
            dailySnapshot: snapshot,
            workoutMetricsByID: [:]
        )

        XCTAssertEqual(daily.tier, .tier3EstimatedMET)
        // Net step/distance burn: 0.65 * 80 * (8.0 - 5.0) = 156 kcal
        XCTAssertEqual(daily.stepDistanceKcal, 156)
        XCTAssertEqual(daily.activeKcal, daily.workoutKcal + 156)
    }

    func testManualTreadmillCaloriesAndZeroDoubleCountWithDailySteps() {
        let walkDef = SeedData.defaultExercises.first { $0.id == "incline-treadmill-walk" }!
        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 178, weightKg: 75)
        let session = WorkoutSession(
            id: "w_treadmill",
            title: "Incline Walk",
            date: "2026-12-12",
            startedAt: "2026-12-12T08:00:00Z",
            durationSec: 1800,
            exercises: [
                WorkoutExerciseLog(
                    id: "e_walk",
                    exerciseId: "incline-treadmill-walk",
                    sets: [
                        WorkoutSet(
                            id: "s1",
                            weightKg: 0,
                            reps: 1,
                            distanceKm: 2.4,
                            durationSec: 1800,
                            completed: true,
                            inclinePercent: 12.0,
                            caloriesKcal: 340,
                            estimatedSteps: 3650
                        )
                    ],
                    countTowardDailySteps: true
                )
            ]
        )

        let workoutEst = CalorieEngine.estimateWorkoutBurn(
            session: session,
            exercises: [walkDef],
            biometrics: biometrics,
            healthMetrics: nil
        )
        XCTAssertEqual(workoutEst.caloriesKcal, 340)

        // Everyday CoreMotion walking was 2.0 km (2600 steps), plus 3650 treadmill steps merged in.
        // Daily summary must use sensorSteps (2600) and NOT subtract off-body treadmill distance from 2.0 km.
        let mergedSnapshot = ActivitySnapshotResolver.resolveDay(
            dateKey: "2026-12-12",
            healthKitAuthorized: false,
            healthKitSnapshot: nil,
            pedometerRecord: PedometerDailyRecord(dateKey: "2026-12-12", steps: 2600, distanceKm: 2.0),
            treadmillSteps: 3650
        )
        XCTAssertEqual(mergedSnapshot.steps, 6250)
        XCTAssertEqual(mergedSnapshot.sensorSteps, 2600)
        XCTAssertEqual(mergedSnapshot.treadmillSteps, 3650)

        let daily = CalorieEngine.computeDailySummary(
            dateKey: "2026-12-12",
            workouts: [session],
            exercises: [walkDef],
            biometrics: biometrics,
            dailySnapshot: mergedSnapshot,
            workoutMetricsByID: [:]
        )
        // Everyday walking burn: 0.65 * 75 * 2.0 = 97.5 -> 98 kcal
        XCTAssertEqual(daily.stepDistanceKcal, 98)
        XCTAssertEqual(daily.workoutKcal, 340)
        XCTAssertEqual(daily.activeKcal, 438)
    }

    func testTier1TopsUpUnrecordedFitTrackWorkoutWhilePreservingRecordedOnes() {
        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 178, weightKg: 80)
        let recordedSession = WorkoutSession(
            id: "w_watch",
            title: "Morning Run",
            date: "2026-12-16",
            startedAt: "2026-12-16T07:00:00Z",
            durationSec: 1800,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "running-treadmill",
                    sets: [WorkoutSet(id: "s1", weightKg: 0, reps: 1, distanceKm: 4.0, durationSec: 1800, completed: true)]
                )
            ]
        )
        let unrecordedStrength = WorkoutSession(
            id: "w_evening_lift",
            title: "Evening Lift",
            date: "2026-12-16",
            startedAt: "2026-12-16T18:00:00Z",
            durationSec: 3600,
            exercises: [
                WorkoutExerciseLog(
                    id: "e2",
                    exerciseId: "bench-press-barbell",
                    sets: [WorkoutSet(id: "s2", weightKg: 100, reps: 5, rpe: 8.5, completed: true)]
                )
            ]
        )
        let snapshot = HealthKitDailySnapshot(dateKey: "2026-12-16", steps: 7000, activeEnergyKcal: 350)
        let metricsByID = [
            "w_watch": WorkoutHealthMetrics(workoutId: "w_watch", activeEnergyKcal: 250, averageHeartRateBpm: 150)
        ]

        let daily = CalorieEngine.computeDailySummary(
            dateKey: "2026-12-16",
            workouts: [recordedSession, unrecordedStrength],
            exercises: [benchDef, runDef],
            biometrics: biometrics,
            dailySnapshot: snapshot,
            workoutMetricsByID: metricsByID
        )

        // Evening lift (6.0 MET * 80 * 1h = 480 kcal) has no HK metrics, so it tops up HK's 350 kcal -> 830 kcal
        XCTAssertEqual(daily.tier, .tier1ActiveEnergy)
        XCTAssertEqual(daily.workoutKcal, 250 + 480)
        XCTAssertEqual(daily.activeKcal, 350 + 480)
    }

    func testLoggedWorkoutTreadmillModeDoesNotDoubleCountOwnSteps() {
        let walkDef = SeedData.defaultExercises.first { $0.id == "incline-treadmill-walk" }!
        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 178, weightKg: 75)
        let session = WorkoutSession(
            id: "w_only_treadmill",
            title: "Treadmill",
            date: "2026-12-16",
            startedAt: "2026-12-16T08:00:00Z",
            durationSec: 1800,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "incline-treadmill-walk",
                    sets: [
                        WorkoutSet(
                            id: "s1",
                            weightKg: 0,
                            reps: 1,
                            distanceKm: 2.4,
                            durationSec: 1800,
                            completed: true,
                            inclinePercent: 10.0,
                            caloriesKcal: 300,
                            estimatedSteps: 3600
                        )
                    ],
                    countTowardDailySteps: true
                )
            ]
        )

        let loggedOnlySnapshot = ActivitySnapshotResolver.resolveDay(
            dateKey: "2026-12-16",
            healthKitAuthorized: false,
            healthKitSnapshot: nil,
            pedometerRecord: nil,
            treadmillSteps: 3600
        )
        XCTAssertEqual(loggedOnlySnapshot.source, .loggedWorkout)

        let daily = CalorieEngine.computeDailySummary(
            dateKey: "2026-12-16",
            workouts: [session],
            exercises: [walkDef],
            biometrics: biometrics,
            dailySnapshot: loggedOnlySnapshot,
            workoutMetricsByID: [:]
        )
        XCTAssertEqual(daily.stepDistanceKcal, 0)
        XCTAssertEqual(daily.workoutKcal, 300)
        XCTAssertEqual(daily.activeKcal, 300)
    }

    func testPureCardioZeroInclineUsesCardioSetDurationAndKeytelZeroFallsBackToMET() {
        let biometrics = BiometricProfileInput(gender: .female, ageYears: 35, heightCm: 165, weightKg: 75)
        let quickLoggedRun = WorkoutSession(
            id: "w_quick_run",
            title: "Run",
            date: "2026-12-16",
            startedAt: "2026-12-16T09:00:00Z",
            durationSec: 120, // logged in 2 min
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "running-treadmill",
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 0, reps: 1, distanceKm: 5.0, durationSec: 1800, completed: true, inclinePercent: 0)
                    ]
                )
            ]
        )
        let runEst = CalorieEngine.estimateWorkoutBurn(
            session: quickLoggedRun,
            exercises: [runDef],
            biometrics: biometrics,
            healthMetrics: nil
        )
        XCTAssertGreaterThan(runEst.caloriesKcal, 200)

        // Low HR (55 bpm) where Keytel yields 0 -> falls back to Tier 3 MET
        let lowHRSession = WorkoutSession(
            id: "w_low_hr",
            title: "Lift",
            date: "2026-12-16",
            startedAt: "2026-12-16T10:00:00Z",
            durationSec: 3600,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    sets: [WorkoutSet(id: "s1", weightKg: 60, reps: 8, completed: true)]
                )
            ]
        )
        let lowHREst = CalorieEngine.estimateWorkoutBurn(
            session: lowHRSession,
            exercises: [benchDef],
            biometrics: biometrics,
            healthMetrics: WorkoutHealthMetrics(workoutId: "w_low_hr", averageHeartRateBpm: 55)
        )
        XCTAssertEqual(lowHREst.tier, .tier3EstimatedMET)
        XCTAssertGreaterThan(lowHREst.caloriesKcal, 200)
    }

    func testMultiDayForgottenWorkoutDurationClampedToFourHours() {
        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 178, weightKg: 80)
        let forgotten = WorkoutSession(
            id: "w_forgotten",
            title: "Forgotten",
            date: "2026-12-16",
            startedAt: "2026-12-13T09:00:00Z",
            durationSec: 72 * 3600,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    sets: [WorkoutSet(id: "s1", weightKg: 80, reps: 8, completed: true)]
                )
            ]
        )
        let est = CalorieEngine.estimateWorkoutBurn(
            session: forgotten,
            exercises: [benchDef],
            biometrics: biometrics,
            healthMetrics: nil
        )
        // Clamped to 4h max: <= 6.0 * 80 * 4 = 1920 kcal
        XCTAssertLessThanOrEqual(est.caloriesKcal, 2000)
    }
}
