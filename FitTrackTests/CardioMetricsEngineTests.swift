import XCTest
@testable import FitTrack

final class CardioMetricsEngineTests: XCTestCase {
    private let walkDef = SeedData.defaultExercises.first { $0.id == "incline-treadmill-walk" }!
    private let runDef = SeedData.defaultExercises.first { $0.id == "outdoor-running" }!
    private let cycleDef = SeedData.defaultExercises.first { $0.id == "zone2-cycling" }!

    func testSupportsTreadmillMetricsFiltering() {
        XCTAssertTrue(CardioMetricsEngine.supportsTreadmillMetrics(for: walkDef))
        XCTAssertTrue(CardioMetricsEngine.supportsTreadmillMetrics(for: runDef))
        XCTAssertFalse(CardioMetricsEngine.supportsTreadmillMetrics(for: cycleDef))

        let customWalk = ExerciseDefinition(
            id: "custom-walk",
            name: "12-3-30 Treadmill",
            muscleGroup: .cardio,
            equipment: "Treadmill",
            kind: .cardio
        )
        XCTAssertTrue(CardioMetricsEngine.supportsTreadmillMetrics(for: customWalk))

        let customRow = ExerciseDefinition(
            id: "custom-row",
            name: "Concept2 Rowing",
            muscleGroup: .cardio,
            equipment: "Rowing Machine",
            kind: .cardio
        )
        XCTAssertFalse(CardioMetricsEngine.supportsTreadmillMetrics(for: customRow))
    }

    func testACSMForwardWalkingAndRunningEquations() {
        // 3.0 mph = 80.4 m/min, 5% grade, 70 kg, 30 min
        // VO2_gross = 0.1*80.4 + 1.8*80.4*0.05 + 3.5 = 8.04 + 7.236 + 3.5 = 18.776
        // Gross kcal = 18.776 * 70 * 0.005 * 30 = 197.148
        let walk = CardioMetricsEngine.computeACSMCalories(
            speedMPerMin: 80.4,
            inclinePercent: 5.0,
            weightKg: 70.0,
            durationMinutes: 30.0,
            gait: .walking
        )
        XCTAssertEqual(walk.grossKcal, 197.15, accuracy: 0.5)
        XCTAssertLessThan(walk.activeKcal, walk.grossKcal)

        // Running: 6.0 mph = 160.8 m/min, 0% grade, 70 kg, 30 min
        // VO2_gross = 0.2*160.8 + 3.5 = 35.66 -> Gross = 374.43 kcal
        let run = CardioMetricsEngine.computeACSMCalories(
            speedMPerMin: 160.8,
            inclinePercent: 0.0,
            weightKg: 70.0,
            durationMinutes: 30.0,
            gait: .running
        )
        XCTAssertEqual(run.grossKcal, 374.43, accuracy: 0.5)
    }

    func testInverseACSMRoundTripConsistency() {
        let biometrics = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 178, weightKg: 75)
        // Forward: 2.4 km in 30 min (4.8 km/h = 80 m/min) at 12% incline
        let forwardSet = WorkoutSet(
            id: "s_fwd",
            weightKg: 0,
            reps: 1,
            distanceKm: 2.4,
            durationSec: 1800,
            completed: true,
            inclinePercent: 12.0
        )
        let fwd = CardioMetricsEngine.estimateSet(forwardSet, exercise: walkDef, explicitGait: .walking, biometrics: biometrics)!
        XCTAssertEqual(fwd.method, .distanceAndTime)

        // Inverse: same gross calories + time + incline, NO distance
        let inverseSet = WorkoutSet(
            id: "s_inv",
            weightKg: 0,
            reps: 1,
            distanceKm: nil,
            durationSec: 1800,
            completed: true,
            inclinePercent: 12.0,
            caloriesKcal: fwd.estimatedGrossKcal
        )
        let inv = CardioMetricsEngine.estimateSet(inverseSet, exercise: walkDef, explicitGait: .walking, biometrics: biometrics)!
        XCTAssertEqual(inv.method, .caloriesInvertedACSM)
        let diffRatio = abs(Double(inv.steps - fwd.steps)) / Double(max(1, fwd.steps))
        XCTAssertLessThanOrEqual(diffRatio, 0.02)
    }

    func testAllFiveFallbackPathsAndBiometricScaling() {
        let tallMale = BiometricProfileInput(gender: .male, ageYears: 28, heightCm: 190, weightKg: 85)
        let shortFemale = BiometricProfileInput(gender: .female, ageYears: 28, heightCm: 158, weightKg: 55)

        let distOnly = CardioMetricsEngine.estimateSet(
            WorkoutSet(id: "1", weightKg: 0, reps: 1, distanceKm: 3.0, durationSec: nil, completed: true),
            exercise: walkDef,
            explicitGait: nil,
            biometrics: tallMale
        )!
        XCTAssertEqual(distOnly.method, .distanceOnly)
        XCTAssertGreaterThan(distOnly.steps, 3000)

        let distOnlyShort = CardioMetricsEngine.estimateSet(
            WorkoutSet(id: "2", weightKg: 0, reps: 1, distanceKm: 3.0, durationSec: nil, completed: true),
            exercise: walkDef,
            explicitGait: nil,
            biometrics: shortFemale
        )!
        XCTAssertGreaterThan(distOnlyShort.steps, distOnly.steps)

        let calOnly = CardioMetricsEngine.estimateSet(
            WorkoutSet(id: "3", weightKg: 0, reps: 1, distanceKm: nil, durationSec: nil, completed: true, inclinePercent: 10, caloriesKcal: 250),
            exercise: walkDef,
            explicitGait: nil,
            biometrics: tallMale
        )!
        XCTAssertEqual(calOnly.method, .caloriesOnly)
        XCTAssertGreaterThan(calOnly.steps, 1000)

        let timeOnly = CardioMetricsEngine.estimateSet(
            WorkoutSet(id: "4", weightKg: 0, reps: 1, distanceKm: nil, durationSec: 1200, completed: true),
            exercise: walkDef,
            explicitGait: nil,
            biometrics: tallMale
        )!
        XCTAssertEqual(timeOnly.method, .timeOnly)
        XCTAssertGreaterThan(timeOnly.steps, 1500)
    }

    func testUphillGradeShortensStepLengthAndIncreasesStepCount() {
        let bio = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 175, weightKg: 75)
        let flat = CardioMetricsEngine.estimateSet(
            WorkoutSet(id: "f", weightKg: 0, reps: 1, distanceKm: 2.5, durationSec: 1800, completed: true, inclinePercent: 0),
            exercise: walkDef,
            explicitGait: .walking,
            biometrics: bio
        )!
        let steep = CardioMetricsEngine.estimateSet(
            WorkoutSet(id: "s", weightKg: 0, reps: 1, distanceKm: 2.5, durationSec: 1800, completed: true, inclinePercent: 15),
            exercise: walkDef,
            explicitGait: .walking,
            biometrics: bio
        )!
        XCTAssertLessThan(steep.stepLengthMeters, flat.stepLengthMeters)
        XCTAssertGreaterThan(steep.steps, flat.steps)
    }

    func testZeroAndNaNEdgeCases() {
        let bio = BiometricProfileInput(gender: .notSpecified, ageYears: 30, heightCm: 172, weightKg: 75)
        let empty = CardioMetricsEngine.estimateSet(
            WorkoutSet(id: "e", weightKg: 0, reps: 1, distanceKm: 0, durationSec: 0, completed: false, inclinePercent: .nan, caloriesKcal: nil),
            exercise: walkDef,
            explicitGait: nil,
            biometrics: bio
        )
        XCTAssertNil(empty)

        let clamped = CardioMetricsEngine.estimateSet(
            WorkoutSet(id: "c", weightKg: 0, reps: 1, distanceKm: 2.0, durationSec: 1800, completed: true, inclinePercent: 95),
            exercise: walkDef,
            explicitGait: nil,
            biometrics: bio
        )
        XCTAssertNotNil(clamped)
        XCTAssertGreaterThan(clamped!.steps, 2000)
    }

    func testExtremeDoubleInputsNeverTrapInCardioFormattingOrDurationParsing() {
        let bio = BiometricProfileInput(gender: .male, ageYears: 30, heightCm: 175, weightKg: 75)
        let hugeSet = WorkoutSet(
            id: "huge",
            weightKg: 1e308,
            reps: 1,
            distanceKm: 1e25,
            durationSec: 1_000_000,
            completed: true,
            inclinePercent: 1e18,
            caloriesKcal: 1e308
        )
        let est = CardioMetricsEngine.estimateSet(hugeSet, exercise: walkDef, explicitGait: nil, biometrics: bio)
        XCTAssertNotNil(est)
        XCTAssertLessThanOrEqual(est?.steps ?? 0, DomainBounds.maxSteps)

        XCTAssertEqual(DateKey.parseDurationMMSS("999999999999999999:00"), DomainBounds.maxDurationSec)
        XCTAssertEqual(DateKey.parseDurationMMSS("1e25"), DomainBounds.maxDurationSec)

        XCTAssertEqual(UnitConverter.round1(.infinity), 0)
        XCTAssertTrue(UnitConverter.round1(1e308).isFinite)
        XCTAssertFalse(UnitConverter.formatNumber(1e25).isEmpty)
        XCTAssertEqual(UnitConverter.formatInteger(.nan), "0")
        XCTAssertFalse(UnitConverter.formatHeight(1e25, unit: .cm).isEmpty)
    }

    func testOutdoorRunningDoesNotDefaultToOffBodyTreadmillSteps() {
        XCTAssertTrue(CardioMetricsEngine.defaultsToOffBodyTreadmill(for: walkDef))
        XCTAssertFalse(CardioMetricsEngine.defaultsToOffBodyTreadmill(for: runDef))
        let plainWalk = SeedData.defaultExercises.first { $0.id == "walk" }
        XCTAssertFalse(CardioMetricsEngine.defaultsToOffBodyTreadmill(for: plainWalk))
        XCTAssertFalse(CardioMetricsEngine.defaultsToOffBodyTreadmill(for: cycleDef))
    }
}
