import XCTest
@testable import FitTrack

final class SchemaCompatibilityTests: XCTestCase {
    func testAll22MuscleGroupsRawValues() {
        XCTAssertEqual(MuscleGroup.anatomicalGroups.count, 21)
        XCTAssertEqual(MuscleGroup.allFilterGroups.count, 22)
        XCTAssertTrue(MuscleGroup.allFilterGroups.contains(.cardio))
    }

    func testLegacyMuscleMigrationAndHangingLegRaiseMigration() throws {
        let json = """
        {
          "schemaVersion": 1,
          "exercises": [
            {
              "id": "custom-1",
              "name": "Legacy Row",
              "muscleGroup": "Back",
              "secondaryMuscles": ["Arms", "Back"],
              "equipment": "Barbell",
              "kind": "strength"
            },
            {
              "id": "hanging-leg-raise",
              "name": "Hanging Leg Raise",
              "muscleGroup": "Core",
              "equipment": "Bodyweight",
              "kind": "strength"
            }
          ],
          "workouts": [],
          "bodyweight": [],
          "measurements": []
        }
        """

        let parsed = try AppDataValidator.validateAndParse(json).get()
        XCTAssertEqual(parsed.exercises[0].muscleGroup, .lats)
        XCTAssertEqual(parsed.exercises[0].secondaryMuscles, [.biceps])
        XCTAssertEqual(parsed.exercises[1].muscleGroup, .abs)
        XCTAssertEqual(parsed.exercises[1].kind, .reps)
    }

    func testSetTypeSupersetAndUnknownFallback() throws {
        let json = """
        [
          { "id": "s1", "weightKg": 60, "reps": 10, "setType": "superset", "completed": true },
          { "id": "s2", "weightKg": 60, "reps": 10, "setType": "future_unknown_type", "completed": true }
        ]
        """
        let data = try XCTUnwrap(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode([WorkoutSet].self, from: data)
        XCTAssertEqual(decoded[0].setType, .superset)
        XCTAssertEqual(decoded[1].setType, .normal)

        let reencoded = try JSONEncoder().encode(decoded[0])
        let reencodedStr = String(decoding: reencoded, as: UTF8.self)
        XCTAssertTrue(reencodedStr.contains("\"setType\":\"superset\""))
    }

    func testAppDataRoundTripMatchesSchema() throws {
        let sample = SeedData.generateSampleData()
        let json = try AppDataValidator.serializeBackupJSON(sample)
        let restored = try AppDataValidator.validateAndParse(json).get()
        XCTAssertEqual(restored.schemaVersion, 1)
        XCTAssertEqual(restored.exercises.count, sample.exercises.count)
        XCTAssertEqual(restored.workouts.count, sample.workouts.count)
        XCTAssertEqual(restored.bodyweight.count, sample.bodyweight.count)
        XCTAssertEqual(restored.measurements.count, sample.measurements.count)
        XCTAssertEqual(restored.goals, sample.goals)
    }

    func testYouTubeVideoIDExtractionAndEmbedHelpers() {
        let validURLs = [
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
            "https://m.youtube.com/watch?v=dQw4w9WgXcQ&t=30s",
            "https://music.youtube.com/watch?v=dQw4w9WgXcQ",
            "https://www.youtube.com/watch/?v=dQw4w9WgXcQ",
            "https://youtu.be/dQw4w9WgXcQ",
            "https://www.youtube.com/shorts/dQw4w9WgXcQ",
            "https://www.youtube.com/embed/dQw4w9WgXcQ",
            "https://www.youtube.com/live/dQw4w9WgXcQ",
        ]

        for raw in validURLs {
            XCTAssertEqual(ExerciseGuides.extractYouTubeVideoID(from: raw), "dQw4w9WgXcQ", "Failed for \(raw)")
        }

        XCTAssertNil(ExerciseGuides.extractYouTubeVideoID(from: nil))
        XCTAssertNil(ExerciseGuides.extractYouTubeVideoID(from: ""))
        XCTAssertNil(ExerciseGuides.extractYouTubeVideoID(from: "https://example.com/video"))
        XCTAssertNil(ExerciseGuides.extractYouTubeVideoID(from: "https://youtu.be/short"))

        let embedURL = ExerciseGuides.youtubeEmbedURL(videoID: "dQw4w9WgXcQ")?.absoluteString
        XCTAssertEqual(embedURL, "https://www.youtube.com/embed/dQw4w9WgXcQ?playsinline=1&rel=0")

        let html = ExerciseGuides.youtubeEmbedHTML(videoID: "dQw4w9WgXcQ")
        XCTAssertTrue(html.contains("strict-origin-when-cross-origin"))
        XCTAssertTrue(html.contains("playsinline=1"))
        XCTAssertTrue(html.contains("dQw4w9WgXcQ"))
    }

    func testCardioInclineCaloriesStepsRoundTripAndLegacyDecoding() throws {
        // Legacy JSON without inclinePercent, caloriesKcal, estimatedSteps, cardioGait, countTowardDailySteps
        let legacyJSON = """
        {
          "schemaVersion": 1,
          "exercises": [],
          "workouts": [
            {
              "id": "wk_legacy",
              "title": "Walk",
              "date": "2026-12-01",
              "startedAt": "2026-12-01T08:00:00Z",
              "durationSec": 1800,
              "exercises": [
                {
                  "id": "we_1",
                  "exerciseId": "walk",
                  "sets": [
                    { "id": "s_1", "weightKg": 0, "reps": 1, "distanceKm": 2.0, "durationSec": 1800, "completed": true }
                  ]
                }
              ]
            }
          ],
          "bodyweight": [],
          "measurements": []
        }
        """
        let decodedLegacy = try AppDataValidator.validateAndParse(legacyJSON).get()
        let legacySet = try XCTUnwrap(decodedLegacy.workouts.first?.exercises.first?.sets.first)
        XCTAssertNil(legacySet.inclinePercent)
        XCTAssertNil(legacySet.caloriesKcal)
        XCTAssertNil(legacySet.estimatedSteps)

        // New fields round-trip
        var updated = decodedLegacy
        updated.workouts[0].exercises[0].cardioGait = .walking
        updated.workouts[0].exercises[0].countTowardDailySteps = true
        updated.workouts[0].exercises[0].sets[0].inclinePercent = 12.0
        updated.workouts[0].exercises[0].sets[0].caloriesKcal = 310
        updated.workouts[0].exercises[0].sets[0].estimatedSteps = 3420

        let serialized = try AppDataValidator.serializeCompactJSON(updated)
        let restored = try AppDataValidator.validateAndParse(serialized).get()
        let restoredEx = try XCTUnwrap(restored.workouts.first?.exercises.first)
        XCTAssertEqual(restoredEx.cardioGait, .walking)
        XCTAssertEqual(restoredEx.countTowardDailySteps, true)
        XCTAssertEqual(restoredEx.sets[0].inclinePercent, 12.0)
        XCTAssertEqual(restoredEx.sets[0].caloriesKcal, 310)
        XCTAssertEqual(restoredEx.sets[0].estimatedSteps, 3420)
    }

    func testExerciseDefinitionStressTagsBackwardCompatibleRoundTrip() throws {
        let json = """
        [
          {
            "id": "legacy-ex",
            "name": "Legacy Curl",
            "muscleGroup": "Biceps",
            "equipment": "Dumbbell",
            "kind": "strength"
          },
          {
            "id": "tagged-ex",
            "name": "Custom T-Bar Row",
            "muscleGroup": "Upper back",
            "equipment": "Barbell",
            "kind": "strength",
            "stressTags": ["lumbarShearHinge", "future_unknown_stress", "lumbarShearHinge"]
          },
          {
            "id": "explicit-empty-ex",
            "name": "Chest-Supported Machine Row",
            "muscleGroup": "Upper back",
            "equipment": "Machine",
            "kind": "strength",
            "stressTags": []
          }
        ]
        """
        let decoded = try JSONDecoder().decode([ExerciseDefinition].self, from: Data(json.utf8))
        XCTAssertNil(decoded[0].stressTags)
        XCTAssertEqual(decoded[1].stressTags, [.lumbarShearHinge])
        XCTAssertEqual(decoded[2].stressTags, [])

        // Encoding nil omits stressTags key for web/Firestore parity
        let encodedLegacy = String(decoding: try JSONEncoder().encode(decoded[0]), as: UTF8.self)
        XCTAssertFalse(encodedLegacy.contains("stressTags"))

        let encodedTagged = String(decoding: try JSONEncoder().encode(decoded[1]), as: UTF8.self)
        XCTAssertTrue(encodedTagged.contains("\"stressTags\":[\"lumbarShearHinge\"]"))

        let encodedEmpty = String(decoding: try JSONEncoder().encode(decoded[2]), as: UTF8.self)
        XCTAssertTrue(encodedEmpty.contains("\"stressTags\":[]"))
    }
}
