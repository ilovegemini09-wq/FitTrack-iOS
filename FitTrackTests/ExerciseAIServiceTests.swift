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

    func testParseSimpleFitTrackMuscleGroupKey() throws {
        let json = """
        {
          "muscleGroup": "Chest",
          "secondaryMuscles": ["Triceps", "Front delts"],
          "kind": "strength",
          "equipment": "Dumbbell",
          "isUnilateral": false,
          "instructions": [
            "Set the bench to 30 degrees.",
            "Lower dumbbells to chest level.",
            "Press up smoothly."
          ]
        }
        """

        let suggestion = try ExerciseAIService.parseGeminiResponseJSON(json)
        XCTAssertEqual(suggestion.primaryMuscle, .chest)
        XCTAssertEqual(suggestion.secondaryMuscles, [.triceps, .frontDelts])
        XCTAssertEqual(suggestion.kind, .strength)
        XCTAssertEqual(suggestion.equipment, "Dumbbell")
        XCTAssertEqual(suggestion.source, .geminiAI)
    }

    func testGemini3RequestConfigurationAndTimeout() throws {
        let spec = ExerciseAIService.primaryModels[0]
        let req = try ExerciseAIService.makeGeminiRequest(
            exerciseName: "Cable Face Pull",
            spec: spec,
            apiKey: "test-key"
        )
        XCTAssertGreaterThanOrEqual(req.timeoutInterval, 30)
        XCTAssertTrue(req.url?.absoluteString.contains("gemini-3.5-flash-lite:generateContent") == true)
        XCTAssertEqual(req.value(forHTTPHeaderField: "x-goog-api-key"), "test-key")

        let bodyData = try XCTUnwrap(req.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        let genConfig = try XCTUnwrap(json["generationConfig"] as? [String: Any])
        XCTAssertEqual(genConfig["responseMimeType"] as? String, "application/json")
        XCTAssertNil(genConfig["responseSchema"])
        XCTAssertNil(genConfig["temperature"])

        let thinking = try XCTUnwrap(genConfig["thinkingConfig"] as? [String: Any])
        XCTAssertEqual(thinking["thinkingLevel"] as? String, "MINIMAL")

        let proxyReq = try ExerciseAIService.makeProxyRequest(
            exerciseName: "Cable Face Pull",
            url: URL(string: "https://example.com/ai")!
        )
        XCTAssertGreaterThanOrEqual(proxyReq.timeoutInterval, 30)
    }

    func testFriendlyOfflineAndTimeoutErrorMessages() {
        let offline = URLError(.notConnectedToInternet)
        XCTAssertEqual(ExerciseAIService.friendlyErrorMessage(for: offline), "No internet connection")

        let timedOut = URLError(.timedOut)
        XCTAssertEqual(ExerciseAIService.friendlyErrorMessage(for: timedOut), "AI request timed out")
    }

    func testGeminiResponseSkipsThoughtPartAndParsesJSONPart() throws {
        let payload: [String: Any] = [
            "candidates": [
                [
                    "content": [
                        "parts": [
                            ["thought": true, "text": "Thinking about muscle groups..."],
                            ["text": #"{"kind":"strength","muscleGroup":"Chest","secondaryMuscles":["Triceps"],"equipment":"Dumbbell","isUnilateral":false,"instructions":["Set bench flat.","Press up."]}"#],
                        ]
                    ]
                ]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let text = try ExerciseAIService.extractGeminiCandidateText(from: data)
        let suggestion = try ExerciseAIService.parseGeminiResponseJSON(text)
        XCTAssertEqual(suggestion.primaryMuscle, .chest)
        XCTAssertEqual(suggestion.equipment, "Dumbbell")
    }

    func testDefensiveParserCoercesMixedArraysAndSurroundingProse() throws {
        let noisy = """
        Here is the exercise JSON you requested:
        {
          "kind": "strength",
          "muscleGroup": "Lats",
          "secondaryMuscles": ["Biceps", 123, null, "Upper back"],
          "equipment": "Cable",
          "isUnilateral": false,
          "instructions": ["Pull bar to chest.", null, 42, "Control the return."]
        }
        Hope that helps!
        """
        let suggestion = try ExerciseAIService.parseGeminiResponseJSON(noisy)
        XCTAssertEqual(suggestion.primaryMuscle, .lats)
        XCTAssertEqual(suggestion.secondaryMuscles, [.biceps, .upperBack])
        XCTAssertEqual(suggestion.instructions, ["Pull bar to chest.", "Control the return."])
    }

    func testAlternatePrimaryKeysEmptyFallbackAndSynonyms() throws {
        // Empty primaryMuscle should fall through to muscleGroup
        let emptyPrimary = """
        {
          "primaryMuscle": "",
          "muscleGroup": "Chest",
          "secondaryMuscles": ["Triceps"],
          "kind": "strength",
          "equipment": "Dumbbell",
          "instructions": ["Press dumbbells up.", "Lower with control."]
        }
        """
        XCTAssertEqual(try ExerciseAIService.parseGeminiResponseJSON(emptyPrimary).primaryMuscle, .chest)

        // Alternative key primaryMuscleGroup + synonym Pectorals
        let altKey = """
        {
          "primaryMuscleGroup": "Pectorals",
          "secondaryMuscles": ["Triceps", "Anterior delts"],
          "kind": "strength",
          "equipment": "Barbell",
          "instructions": ["Lower bar to chest.", "Press upward."]
        }
        """
        let altParsed = try ExerciseAIService.parseGeminiResponseJSON(altKey)
        XCTAssertEqual(altParsed.primaryMuscle, .chest)
        XCTAssertEqual(altParsed.secondaryMuscles, [.triceps, .frontDelts])

        // Array primaryMuscles + synonym Quads
        let arrayKey = """
        {
          "primary_muscles": ["Quads"],
          "secondary_muscles": ["Glutes"],
          "kind": "strength",
          "equipment": "Machine",
          "instructions": ["Drive through heels.", "Control descent."]
        }
        """
        XCTAssertEqual(try ExerciseAIService.parseGeminiResponseJSON(arrayKey).primaryMuscle, .quadriceps)

        // Nested dict value + Vietnamese synonym
        let nested = """
        {
          "data": {
            "targetMuscle": { "name": "Cơ ngực trên" },
            "secondaryMuscles": ["Vai trước"],
            "kind": "strength",
            "equipment": "Dumbbell",
            "instructions": ["Đẩy tạ lên.", "Hạ tạ chậm."]
          }
        }
        """
        let nestedParsed = try ExerciseAIService.parseGeminiResponseJSON(nested)
        XCTAssertEqual(nestedParsed.primaryMuscle, .chest)
        XCTAssertEqual(nestedParsed.secondaryMuscles, [.frontDelts])

        // explicit Other falls back to smart exerciseName inference and deduplicates secondary
        let fallbackToName = """
        {
          "primaryMuscle": "Other",
          "secondaryMuscles": ["Upper back", "Lats", "Biceps"],
          "kind": "strength",
          "equipment": "Barbell",
          "instructions": ["Hinge flat.", "Pull to torso."]
        }
        """
        let nameFallback = try ExerciseAIService.parseGeminiResponseJSON(fallbackToName, exerciseName: "T-Bar Row")
        XCTAssertEqual(nameFallback.primaryMuscle, .upperBack)
        XCTAssertFalse(nameFallback.secondaryMuscles.contains(.upperBack))
    }

    func testOfflineSmartAnalyzerSpecificRuleOrdering() {
        XCTAssertEqual(ExerciseAIService.offlineAnalyze(exerciseName: "Overhead Tricep Extension").primaryMuscle, .triceps)
        XCTAssertEqual(ExerciseAIService.offlineAnalyze(exerciseName: "Tricep Kickback").primaryMuscle, .triceps)
        XCTAssertEqual(ExerciseAIService.offlineAnalyze(exerciseName: "Reverse Pec Deck").primaryMuscle, .rearDelts)
        XCTAssertEqual(ExerciseAIService.offlineAnalyze(exerciseName: "Nordic Curl").primaryMuscle, .hamstrings)
        XCTAssertEqual(ExerciseAIService.offlineAnalyze(exerciseName: "Hip Abduction").primaryMuscle, .abductors)
        XCTAssertEqual(ExerciseAIService.offlineAnalyze(exerciseName: "Hip Adduction").primaryMuscle, .adductors)
        XCTAssertEqual(ExerciseAIService.offlineAnalyze(exerciseName: "T Bar Row").primaryMuscle, .upperBack)
        XCTAssertEqual(ExerciseAIService.offlineAnalyze(exerciseName: "Pallof Press").primaryMuscle, .abs)
        XCTAssertEqual(ExerciseAIService.offlineAnalyze(exerciseName: "Dead Bug").primaryMuscle, .abs)
    }

    func testGeminiPromptAndParserHandleStressTagsDefensively() throws {
        let req = try ExerciseAIService.makeGeminiRequest(
            exerciseName: "Barbell Good Morning",
            apiKey: "test-key"
        )
        let bodyStr = String(decoding: try XCTUnwrap(req.httpBody), as: UTF8.self)
        XCTAssertTrue(bodyStr.contains("stressTags"))
        XCTAssertTrue(bodyStr.contains("lumbarShearHinge"))

        // Valid + unknown + duplicate tags
        let withMixedTags = """
        {
          "muscleGroup": "Hamstrings",
          "secondaryMuscles": ["Glutes"],
          "kind": "strength",
          "equipment": "Barbell",
          "stressTags": ["lumbarShearHinge", "nonexistent_tag", "cervicalTrapCompression", "lumbarShearHinge"],
          "instructions": ["Hinge at hips.", "Drive back up."]
        }
        """
        let parsedMixed = try ExerciseAIService.parseGeminiResponseJSON(withMixedTags, exerciseName: "Barbell Good Morning")
        XCTAssertEqual(parsedMixed.stressTags, [.lumbarShearHinge, .cervicalTrapCompression])

        // Explicit empty array preserved
        let withEmptyTags = """
        {
          "muscleGroup": "Upper back",
          "secondaryMuscles": ["Lats"],
          "kind": "strength",
          "equipment": "Machine",
          "stressTags": [],
          "instructions": ["Brace chest on pad.", "Pull elbows back."]
        }
        """
        let parsedEmpty = try ExerciseAIService.parseGeminiResponseJSON(withEmptyTags, exerciseName: "Chest-Supported Row")
        XCTAssertEqual(parsedEmpty.stressTags, [])

        // Omitted stressTags falls back to InjurySafetyEngine.inferredStressTags(for:)
        let omittedTags = """
        {
          "muscleGroup": "Upper back",
          "secondaryMuscles": ["Lats"],
          "kind": "strength",
          "equipment": "Barbell",
          "instructions": ["Hinge flat.", "Row to torso."]
        }
        """
        let parsedFallback = try ExerciseAIService.parseGeminiResponseJSON(omittedTags, exerciseName: "Landmine T-Bar Row")
        XCTAssertTrue(parsedFallback.stressTags?.contains(.lumbarShearHinge) == true)
    }
}
