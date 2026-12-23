import XCTest
@testable import FitTrack

final class DurationInputAndLivePRTests: XCTestCase {
    func testDurationDigitShiftFormattingAndParsing() {
        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: ""), "00:00")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: ""), 0)

        // Minutes-first entry: 1 -> 01:00, 12 -> 12:00, 123 -> 12:30, 1235 -> 12:35
        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "1"), "01:00")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "1"), 60)

        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "12"), "12:00")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "12"), 720)

        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "123"), "12:30")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "123"), 750)

        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "1235"), "12:35")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "1235"), 755)

        // Leading zeros preserved for seconds entry
        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "0045"), "00:45")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "0045"), 45)

        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "0130"), "01:30")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "0130"), 90)

        // 00:90 normalizes to 90 seconds -> 01:30
        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "0090"), "00:90")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "0090"), 90)
        XCTAssertEqual(DurationInputFormatter.formatAdaptive(DurationInputFormatter.seconds(fromDigits: "0090")), "01:30")

        // 5 and 6 digits render H:MM:SS and HH:MM:SS
        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "11500"), "1:15:00")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "11500"), 4500)

        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "101530"), "10:15:30")
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "101530"), 36930)

        // Non-digit characters are ignored safely
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "3a0:4b5"), 1845)
        // Clamp to domain bounds max
        XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: "999999"), min(DomainBounds.maxDurationSec, 99 * 3600 + 99 * 60 + 99))
    }

    func testDurationAppendDigitDoubleZeroAndBackspace() {
        var digits = ""
        // Leading zeros are preserved so users can type 00:45
        digits = DurationInputFormatter.appendDigit("0", to: digits)
        XCTAssertEqual(digits, "0")
        digits = DurationInputFormatter.appendDigit("0", to: digits)
        XCTAssertEqual(digits, "00")
        digits = DurationInputFormatter.appendDigit("4", to: digits)
        XCTAssertEqual(digits, "004")
        digits = DurationInputFormatter.appendDigit("5", to: digits)
        XCTAssertEqual(digits, "0045")
        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: digits), "00:45")

        // :00 quick append pads 1-digit minutes ("3" -> "0300") and appends "00" to 2-digit minutes ("30" -> "3000")
        XCTAssertEqual(DurationInputFormatter.appendDoubleZero(to: "3"), "0300")
        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "0300"), "03:00")
        XCTAssertEqual(DurationInputFormatter.appendDoubleZero(to: "30"), "3000")
        XCTAssertEqual(DurationInputFormatter.formatDisplay(digits: "3000"), "30:00")

        // :00 on empty stays empty
        XCTAssertEqual(DurationInputFormatter.appendDoubleZero(to: ""), "")

        // Cap at 6 digits
        XCTAssertEqual(DurationInputFormatter.appendDoubleZero(to: "12345"), "123450")
        XCTAssertEqual(DurationInputFormatter.appendDoubleZero(to: "123456"), "123456")
        XCTAssertEqual(DurationInputFormatter.appendDigit("9", to: "123456"), "123456")

        // Backspace drops last character without stripping leading zeros
        XCTAssertEqual(DurationInputFormatter.backspace(from: "1235"), "123")
        XCTAssertEqual(DurationInputFormatter.backspace(from: "123"), "12")
        XCTAssertEqual(DurationInputFormatter.backspace(from: "12"), "1")
        XCTAssertEqual(DurationInputFormatter.backspace(from: "1"), "")
        XCTAssertEqual(DurationInputFormatter.backspace(from: "0045"), "004")
        XCTAssertEqual(DurationInputFormatter.backspace(from: ""), "")
    }

    func testDurationSecondsRoundTripAndAdjust() {
        for seconds in [0, 5, 45, 90, 720, 1800, 1845, 3600, 4530] {
            let digits = DurationInputFormatter.digits(fromSeconds: seconds)
            XCTAssertEqual(DurationInputFormatter.seconds(fromDigits: digits), seconds)
        }

        XCTAssertEqual(DurationInputFormatter.adjustSeconds(10, deltaSeconds: -60), 0)
        XCTAssertEqual(DurationInputFormatter.adjustSeconds(1800, deltaSeconds: 300), 2100)
        XCTAssertEqual(DurationInputFormatter.adjustSeconds(DomainBounds.maxDurationSec - 10, deltaSeconds: 60), DomainBounds.maxDurationSec)

        XCTAssertEqual(DurationInputFormatter.formatAdaptive(0), "00:00")
        XCTAssertEqual(DurationInputFormatter.formatAdaptive(125), "02:05")
        XCTAssertEqual(DurationInputFormatter.formatAdaptive(3600), "1:00:00")
        XCTAssertEqual(DurationInputFormatter.formatAdaptive(4530), "1:15:30")
    }

    func testLivePRBaselineAndDetection() {
        let strengthEx = ExerciseDefinition(id: "bench", name: "Bench Press", muscleGroup: .chest, equipment: "Barbell", kind: .strength)
        let repsEx = ExerciseDefinition(id: "pullup", name: "Pull Up", muscleGroup: .lats, equipment: "Bodyweight", kind: .reps)
        let cardioEx = ExerciseDefinition(id: "walk", name: "Incline Walk", muscleGroup: .cardio, equipment: "Treadmill", kind: .cardio)
        let exercises = [strengthEx, repsEx, cardioEx]

        // No historical workouts -> never flags a false PR
        let emptyBaselines = AnalyticsEngine.computeExercisePRBaselines(workouts: [], exercises: exercises)
        let firstSet = WorkoutSet(id: "s0", weightKg: 100, reps: 5, completed: true)
        XCTAssertFalse(AnalyticsEngine.isLivePRSet(firstSet, kind: .strength, baseline: emptyBaselines["bench"]))

        // Historical workout with warmup (heavier than working!) and normal working sets
        let history = [
            WorkoutSession(
                id: "w1",
                title: "Push",
                date: "2026-12-01",
                startedAt: "2026-12-01T10:00:00Z",
                durationSec: 2700,
                exercises: [
                    WorkoutExerciseLog(
                        id: "e1",
                        exerciseId: "bench",
                        sets: [
                            WorkoutSet(id: "hw", weightKg: 120, reps: 5, setType: .warmup, completed: true),
                            WorkoutSet(id: "hn", weightKg: 80, reps: 5, setType: .normal, completed: true),
                        ]
                    ),
                    WorkoutExerciseLog(
                        id: "e2",
                        exerciseId: "pullup",
                        sets: [
                            WorkoutSet(id: "pw", weightKg: 0, reps: 20, setType: .warmup, completed: true),
                            WorkoutSet(id: "pn", weightKg: 0, reps: 10, setType: .normal, completed: true),
                        ]
                    ),
                    WorkoutExerciseLog(
                        id: "e3",
                        exerciseId: "walk",
                        sets: [
                            WorkoutSet(id: "cw", weightKg: 0, reps: 0, distanceKm: 3.0, durationSec: 1800, completed: true),
                        ]
                    ),
                ]
            ),
        ]

        let baselines = AnalyticsEngine.computeExercisePRBaselines(workouts: history, exercises: exercises)

        // Strength baseline ignores warmup (120x5) and uses 80x5 (e1RM ~ 93.33)
        let equalSet = WorkoutSet(id: "s1", weightKg: 80, reps: 5, completed: true)
        XCTAssertFalse(AnalyticsEngine.isLivePRSet(equalSet, kind: .strength, baseline: baselines["bench"]))

        let incompletePR = WorkoutSet(id: "s2", weightKg: 90, reps: 5, completed: false)
        XCTAssertFalse(AnalyticsEngine.isLivePRSet(incompletePR, kind: .strength, baseline: baselines["bench"]))

        let warmupPR = WorkoutSet(id: "s3", weightKg: 95, reps: 5, setType: .warmup, completed: true)
        XCTAssertFalse(AnalyticsEngine.isLivePRSet(warmupPR, kind: .strength, baseline: baselines["bench"]))

        let realStrengthPR = WorkoutSet(id: "s4", weightKg: 85, reps: 5, setType: .normal, completed: true)
        XCTAssertTrue(AnalyticsEngine.isLivePRSet(realStrengthPR, kind: .strength, baseline: baselines["bench"]))

        // Reps baseline ignores warmup (20) and uses 10
        XCTAssertFalse(AnalyticsEngine.isLivePRSet(WorkoutSet(id: "r1", weightKg: 0, reps: 10, completed: true), kind: .reps, baseline: baselines["pullup"]))
        XCTAssertTrue(AnalyticsEngine.isLivePRSet(WorkoutSet(id: "r2", weightKg: 0, reps: 11, completed: true), kind: .reps, baseline: baselines["pullup"]))

        // Cardio distance baseline
        XCTAssertFalse(AnalyticsEngine.isLivePRSet(WorkoutSet(id: "c1", weightKg: 0, reps: 0, distanceKm: 3.0, durationSec: 1500, completed: true), kind: .cardio, baseline: baselines["walk"]))
        XCTAssertTrue(AnalyticsEngine.isLivePRSet(WorkoutSet(id: "c2", weightKg: 0, reps: 0, distanceKm: 3.5, durationSec: 2100, completed: true), kind: .cardio, baseline: baselines["walk"]))
    }
}
