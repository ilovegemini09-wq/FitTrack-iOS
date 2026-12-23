import XCTest
@testable import FitTrack

final class ProgramsAndExerciseMergeTests: XCTestCase {
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack_prog_tests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testMergingMissingDefaultExercisesPreservesCustomAndEditedEntries() {
        let editedBench = ExerciseDefinition(
            id: "bench-press-barbell",
            name: "Bench Press (Barbell)",
            muscleGroup: .chest,
            secondaryMuscles: [.triceps, .frontDelts],
            equipment: "Barbell",
            kind: .strength,
            youtubeUrl: "https://youtu.be/dQw4w9WgXcQ",
            instructions: ["Custom cue 1"]
        )
        let customMove = ExerciseDefinition(
            id: "custom-landmine-press",
            name: "Landmine Press",
            muscleGroup: .frontDelts,
            equipment: "Barbell",
            kind: .strength,
            isCustom: true
        )

        let existing = [editedBench, customMove]
        let merged = SeedData.mergingMissingDefaultExercises(
            into: existing,
            excludedIDs: ["burpees"]
        )

        XCTAssertEqual(merged.addedCount, SeedData.defaultExercises.count - 2)
        XCTAssertEqual(merged.exercises.count, SeedData.defaultExercises.count)
        XCTAssertEqual(merged.exercises[0].id, "bench-press-barbell")
        XCTAssertEqual(merged.exercises[0].youtubeUrl, "https://youtu.be/dQw4w9WgXcQ")
        XCTAssertEqual(merged.exercises[0].instructions, ["Custom cue 1"])
        XCTAssertEqual(merged.exercises[1].id, "custom-landmine-press")
        XCTAssertFalse(merged.exercises.contains(where: { $0.id == "burpees" }))
        XCTAssertTrue(merged.exercises.contains(where: { $0.id == "cable-glute-kickback" }))
        XCTAssertTrue(merged.exercises.contains(where: { $0.id == "pec-deck" }))
    }

    @MainActor
    func testDataStoreInitAndRemoteHydrationSafelyMergeNewDefaultExercises() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = LocalPersistence(baseDirectory: tempDir)
        let legacyData = AppData(
            schemaVersion: 1,
            exercises: [
                SeedData.defaultExercises[0],
                ExerciseDefinition(
                    id: "custom-belt-squat",
                    name: "Belt Squat",
                    muscleGroup: .quadriceps,
                    equipment: "Machine",
                    kind: .strength,
                    isCustom: true
                ),
            ],
            workouts: [],
            bodyweight: [],
            measurements: [],
            goals: UserGoals()
        )
        persistence.saveAppData(legacyData)

        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )

        XCTAssertEqual(store.appData.exercises.count, SeedData.defaultExercises.count + 1)
        XCTAssertTrue(store.appData.exercises.contains(where: { $0.id == "custom-belt-squat" }))
        XCTAssertTrue(store.appData.exercises.contains(where: { $0.id == "stair-climber" }))

        // Delete a built-in exercise and ensure reload respects the deletion
        store.deleteExercise(id: "burpees")
        XCTAssertFalse(store.appData.exercises.contains(where: { $0.id == "burpees" }))

        let reloadedStore = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        XCTAssertFalse(reloadedStore.appData.exercises.contains(where: { $0.id == "burpees" }))

        // Remote hydration from older web client still preserves local merge & schema parity
        let remoteLegacyJSON = try AppDataValidator.serializeCompactJSON(legacyData)
        reloadedStore.applyRemoteAppData(remoteLegacyJSON)
        XCTAssertTrue(reloadedStore.appData.exercises.contains(where: { $0.id == "custom-belt-squat" }))
        XCTAssertTrue(reloadedStore.appData.exercises.contains(where: { $0.id == "cable-glute-kickback" }))
        XCTAssertFalse(reloadedStore.appData.exercises.contains(where: { $0.id == "burpees" }))

        // Clear all restores full default catalog
        reloadedStore.clearAllLocalData()
        XCTAssertEqual(reloadedStore.appData.exercises.count, SeedData.defaultExercises.count)
        XCTAssertTrue(reloadedStore.appData.exercises.contains(where: { $0.id == "burpees" }))
    }

    func testProgramCatalogIntegrityAndSeedLookup() {
        let programs = ProgramCatalog.allPrograms
        XCTAssertEqual(programs.count, 8)
        XCTAssertEqual(ProgramCatalog.programs(for: .fullGym).count, 8)
        XCTAssertEqual(ProgramCatalog.programs(for: .homeDumbbells).count, 2)
        XCTAssertEqual(ProgramCatalog.programs(for: .bodyweightOnly).count, 1)

        let programIDs = programs.map(\.id)
        XCTAssertEqual(Set(programIDs).count, programIDs.count, "Duplicate program IDs detected")

        let exerciseByID = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })
        let validRestOptions: Set<Int> = [0, 60, 90, 120, 180]
        var allDayIDs: [String] = []

        for program in programs {
            XCTAssertFalse(program.days.isEmpty, "Program \(program.id) has no days")
            for day in program.days {
                allDayIDs.append(day.id)
                XCTAssertFalse(day.prescriptions.isEmpty, "Day \(day.id) has no exercises")
                for prescription in day.prescriptions {
                    let def = exerciseByID[prescription.exerciseId]
                    XCTAssertNotNil(
                        def,
                        "Program \(program.id) day \(day.id) references unknown exercise \(prescription.exerciseId)"
                    )
                    if let def {
                        switch program.requiredEquipment {
                        case .bodyweightOnly:
                            XCTAssertTrue(
                                ["Bodyweight", "Outdoor / Treadmill"].contains(def.equipment),
                                "Bodyweight program \(program.id) uses non-bodyweight exercise \(def.id) (\(def.equipment))"
                            )
                        case .homeDumbbells:
                            XCTAssertTrue(
                                ["Dumbbell", "Bodyweight", "Outdoor / Treadmill"].contains(def.equipment),
                                "Home dumbbell program \(program.id) uses unsupported equipment \(def.equipment) in \(def.id)"
                            )
                        case .fullGym:
                            break
                        }
                    }
                    XCTAssertGreaterThan(prescription.sets, 0)
                    XCTAssertFalse(prescription.repRange.isEmpty)
                    XCTAssertTrue(
                        validRestOptions.contains(prescription.restSec),
                        "Unsupported restSec \(prescription.restSec) in \(day.id) / \(prescription.exerciseId)"
                    )
                }
            }
        }

        XCTAssertEqual(Set(allDayIDs).count, allDayIDs.count, "Duplicate program day IDs detected")
    }

    func testAllProgramsAndDaysHaveVietnameseLocalizations() {
        let vi = Locale(identifier: "vi")
        let en = Locale(identifier: "en")

        for goal in ProgramGoal.allCases {
            XCTAssertNotEqual(goal.localizedTitle(locale: vi), goal.localizedTitle(locale: en))
        }
        for level in ProgramLevel.allCases {
            XCTAssertNotEqual(level.localizedTitle(locale: vi), level.localizedTitle(locale: en))
        }

        let intentionalVIENLoanwordPrograms: Set<String> = ["program-ppl-3d6d"]
        for program in ProgramCatalog.allPrograms {
            if !intentionalVIENLoanwordPrograms.contains(program.id) {
                XCTAssertNotEqual(program.localizedTitle(locale: vi), program.localizedTitle(locale: en), "Missing VI title for \(program.id)")
            } else {
                XCTAssertFalse(program.localizedTitle(locale: vi).isEmpty, "Empty VI title for \(program.id)")
            }
            XCTAssertNotEqual(program.localizedSubtitle(locale: vi), program.localizedSubtitle(locale: en), "Missing VI subtitle for \(program.id)")
            XCTAssertNotEqual(program.localizedOverview(locale: vi), program.localizedOverview(locale: en), "Missing VI overview for \(program.id)")
            XCTAssertNotEqual(program.localizedScheduleBadge(locale: vi), program.localizedScheduleBadge(locale: en), "Missing VI schedule for \(program.id)")
            XCTAssertNotEqual(program.localizedAudienceTag(locale: vi), program.localizedAudienceTag(locale: en), "Missing VI audience for \(program.id)")

            for day in program.days {
                XCTAssertNotEqual(day.localizedTitle(locale: vi), day.localizedTitle(locale: en), "Missing VI day title for \(day.id)")
                XCTAssertNotEqual(day.localizedFocus(locale: vi), day.localizedFocus(locale: en), "Missing VI day focus for \(day.id)")
            }
        }
    }

    @MainActor
    func testStartProgramDayImportIdempotencyAndActiveProgramProgress() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = LocalPersistence(baseDirectory: tempDir)
        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )

        let program = try XCTUnwrap(ProgramCatalog.program(id: "program-glute-lower-toning-4d"))
        let day1 = try XCTUnwrap(program.days.first)

        // Pin active program and start Day 1
        store.pinActiveProgram(program)
        XCTAssertEqual(store.activeProgramState?.programId, program.id)
        XCTAssertEqual(store.activeProgramState?.nextDay(in: program)?.id, day1.id)

        store.startProgramDay(day1, program: program)
        let draft = try XCTUnwrap(store.activeDraft)
        XCTAssertEqual(draft.programId, program.id)
        XCTAssertEqual(draft.programDayId, day1.id)
        XCTAssertEqual(draft.exercises.count, day1.prescriptions.count)
        XCTAssertEqual(draft.exercises[0].restSec, day1.prescriptions[0].restSec)
        XCTAssertEqual(draft.exercises[0].sets.count, day1.prescriptions[0].sets)
        XCTAssertFalse(draft.exercises[0].note?.isEmpty ?? true)

        // Complete a set and finish workout -> auto-advances ActiveProgramState to Day 2
        store.updateActiveDraft { d in
            d.exercises[0].sets[0].completed = true
        }
        XCTAssertTrue(store.finishActiveWorkout())
        XCTAssertEqual(store.activeProgramState?.completedDayIDs, [day1.id])
        XCTAssertEqual(store.activeProgramState?.nextDay(in: program)?.dayNumber, 2)

        // Import idempotency
        let initialCount = store.routines.count
        let firstAdded = store.importProgramToRoutines(program)
        XCTAssertEqual(firstAdded, program.days.count)
        XCTAssertEqual(store.routines.count, initialCount + program.days.count)
        XCTAssertTrue(store.isProgramImported(program))

        let secondAdded = store.importProgramToRoutines(program)
        XCTAssertEqual(secondAdded, 0)
        XCTAssertEqual(store.routines.count, initialCount + program.days.count)
    }

    func testBackwardCompatibleRoutineTemplateDecodingWithoutPrescriptions() throws {
        let legacyJSON = """
        [
          {
            "id": "routine-custom-1",
            "title": "My Legacy Split",
            "subtitle": "Bench, Row",
            "ids": ["bench-press-barbell", "barbell-row"]
          }
        ]
        """
        let data = try XCTUnwrap(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode([RoutineTemplate].self, from: data)
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded[0].id, "routine-custom-1")
        XCTAssertNil(decoded[0].programId)
        XCTAssertNil(decoded[0].prescriptions)
    }
}
