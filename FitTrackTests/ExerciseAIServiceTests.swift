import XCTest
@testable import FitTrack

final class ExerciseAIServiceTests: XCTestCase {
    func testParseValidGeminiJSONResponse() throws {
        let json = """
        {
          "kind": "strength",
          "primaryMuscle": "Middle delts",
          "secondaryMuscles": ["Upper back", "Front delts", "Middle delts"],
          "equipment": "Cable",
          "isUnilateral": true,
          "instructions": [
            "1. Set the pulley to the lowest notch and stand sideways.",
            "Step 2: Grip the handle with your outside hand and brace your core.",
            "Sweep your arm out to shoulder height leading with your elbow.",
            "Lower slowly under control without letting the stack slam."
          ]
        }
        """

        let suggestion = try ExerciseAIService.parseGeminiResponseJSON(json)
        XCTAssertEqual(suggestion.kind, .strength)
        XCTAssertEqual(suggestion.primaryMuscle, .middleDelts)
        XCTAssertEqual(suggestion.secondaryMuscles, [.upperBack, .frontDelts])
        XCTAssertEqual(suggestion.equipment, "Cable")
        XCTAssertTrue(suggestion.isUnilateral)
        XCTAssertEqual(suggestion.source, .geminiAI)
        XCTAssertEqual(suggestion.instructions.count, 4)
        XCTAssertEqual(suggestion.instructions[0], "Set the pulley to the lowest notch and stand sideways.")
        XCTAssertEqual(suggestion.instructions[1], "Grip the handle with your outside hand and brace your core.")
    }

    func testParseFencedAndLegacyMuscleNormalization() throws {
        let fenced = """
        ```json
        {
          "kind": "reps",
          "primaryMuscle": "Back",
          "secondaryMuscles": ["Biceps", "Arms", "Back"],
          "equipment": "Bodyweight",
          "isUnilateral": false,
          "instructions": [
            "Hang from the bar with shoulder-width grip.",
            "Pull chest toward bar until chin clears.",
            "Lower slowly to full arm extension."
          ]
        }
        ```
        """

        let suggestion = try ExerciseAIService.parseGeminiResponseJSON(fenced)
        XCTAssertEqual(suggestion.kind, .reps)
        XCTAssertEqual(suggestion.primaryMuscle, .lats)
        XCTAssertEqual(suggestion.secondaryMuscles, [.biceps])
        XCTAssertEqual(suggestion.equipment, "Bodyweight")
        XCTAssertFalse(suggestion.isUnilateral)
    }

    func testOfflineSmartAnalyzerCoversDiverseExercises() {
        let cableLateral = ExerciseAIService.offlineAnalyze(exerciseName: "Single-Arm Cable Lateral Raise")
        XCTAssertEqual(cableLateral.kind, .strength)
        XCTAssertEqual(cableLateral.primaryMuscle, .middleDelts)
        XCTAssertEqual(cableLateral.equipment, "Cable")
        XCTAssertTrue(cableLateral.isUnilateral)
        XCTAssertFalse(cableLateral.instructions.isEmpty)

        let splitSquat = ExerciseAIService.offlineAnalyze(exerciseName: "Dumbbell Bulgarian Split Squat")
        XCTAssertEqual(splitSquat.kind, .strength)
        XCTAssertEqual(splitSquat.primaryMuscle, .quadriceps)
        XCTAssertEqual(splitSquat.equipment, "Dumbbell")
        XCTAssertTrue(splitSquat.isUnilateral)

        let rowing = ExerciseAIService.offlineAnalyze(exerciseName: "Rowing Machine")
        XCTAssertEqual(rowing.kind, .cardio)
        XCTAssertEqual(rowing.primaryMuscle, .cardio)
        XCTAssertEqual(rowing.equipment, "Cardio Machine")

        let kneeRaise = ExerciseAIService.offlineAnalyze(exerciseName: "Hanging Knee Raise")
        XCTAssertEqual(kneeRaise.primaryMuscle, .abs)
        XCTAssertGreaterThanOrEqual(kneeRaise.instructions.count, 4)
    }
}
