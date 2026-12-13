import XCTest
@testable import FitTrack

final class CoachExperienceTests: XCTestCase {
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack_coach_tests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testProgramCoachStatePersistenceAndAppDataSchemaParity() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = LocalPersistence(baseDirectory: tempDir)
        XCTAssertTrue(persistence.loadProgramCoachState().isEmpty)

        var state = ProgramCoachState.empty
        let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)
        _ = state.recordCheckIn(
            sessionId: "wk_1",
            programId: "program-ul-hypertrophy-4d",
            programDayId: "ul-day-1",
            feedback: .hard,
            action: .increaseRest,
            now: fixedDate
        )
        persistence.saveProgramCoachState(state)

        let reloaded = persistence.loadProgramCoachState()
        XCTAssertEqual(reloaded, state)
        XCTAssertEqual(reloaded.resolvedProfile(programId: "program-ul-hypertrophy-4d")?.restDeltaSec, 30)
        XCTAssertEqual(reloaded.checkIn(forSessionId: "wk_1")?.feedback, .hard)
        XCTAssertEqual(reloaded.checkIn(forSessionId: "wk_1")?.action, .increaseRest)

        // Verify AppData Firestore JSON stays untouched and contains no coach fields
        let appData = SeedData.createEmptyAppData()
        persistence.saveAppData(appData)
        let compactJSON = try AppDataValidator.serializeCompactJSON(appData)
        XCTAssertFalse(compactJSON.contains("coach"))
        XCTAssertFalse(compactJSON.contains("programProfiles"))
        if case .failure(let error) = AppDataValidator.validateAndParse(compactJSON) {
            XCTFail("AppData validation failed: \(error)")
        }
    }

    func testCoachAdjustmentProfileClampingAndPlateRounding() {
        var profile = CoachAdjustmentProfile.baseline

        // Rest clamping: max +90 delta, resolved 30...240, cardio 0 preserved
        for _ in 0..<5 {
            profile = profile.applying(.increaseRest)
        }
        XCTAssertEqual(profile.restDeltaSec, 90)
        XCTAssertEqual(profile.adjustedRestSec(baseRestSec: 180, kind: .strength), 240)
        XCTAssertEqual(profile.adjustedRestSec(baseRestSec: 0, kind: .cardio), 0)

        var shortRestProfile = CoachAdjustmentProfile.baseline
        for _ in 0..<6 {
            shortRestProfile = shortRestProfile.applying(.shortenRest)
        }
        XCTAssertEqual(shortRestProfile.restDeltaSec, -60)
        XCTAssertEqual(shortRestProfile.adjustedRestSec(baseRestSec: 60, kind: .strength), 30)

        // Weight clamping: 0.80...1.20 and practical plate rounding (2.5 kg >= 40, 1.25 kg < 40)
        let lighter = CoachAdjustmentProfile.baseline.applying(.reduceWeight)
        XCTAssertEqual(lighter.weightScale, 0.95, accuracy: 0.001)
        XCTAssertEqual(lighter.adjustedWeightKg(baseWeightKg: 100, kind: .strength), 95.0, accuracy: 0.001)
        XCTAssertEqual(lighter.adjustedWeightKg(baseWeightKg: 60, kind: .strength), 57.5, accuracy: 0.001)
        XCTAssertEqual(lighter.adjustedWeightKg(baseWeightKg: 20, kind: .strength), 18.75, accuracy: 0.001)
        XCTAssertEqual(lighter.adjustedWeightKg(baseWeightKg: 100, kind: .strength, setType: .warmup), 100.0, accuracy: 0.001)
        XCTAssertEqual(lighter.adjustedWeightKg(baseWeightKg: 0, kind: .strength), 0.0, accuracy: 0.001)
        XCTAssertEqual(lighter.adjustedWeightKg(baseWeightKg: 20, kind: .reps), 20.0, accuracy: 0.001)

        let heavier = CoachAdjustmentProfile.baseline.applying(.increaseWeight)
        XCTAssertEqual(heavier.adjustedWeightKg(baseWeightKg: 100, kind: .strength), 105.0, accuracy: 0.001)
        XCTAssertEqual(heavier.adjustedWeightKg(baseWeightKg: 20, kind: .strength), 21.25, accuracy: 0.001)

        var maxLight = CoachAdjustmentProfile.baseline
        for _ in 0..<8 {
            maxLight = maxLight.applying(.reduceWeight)
        }
        XCTAssertEqual(maxLight.weightScale, 0.80, accuracy: 0.001)

        // Reps clamping: min 1, warm-up and cardio untouched
        var lowReps = CoachAdjustmentProfile.baseline
        for _ in 0..<5 {
            lowReps = lowReps.applying(.reduceReps)
        }
        XCTAssertEqual(lowReps.repDelta, -4)
        XCTAssertEqual(lowReps.adjustedReps(baseReps: 3, kind: .strength), 1)
        XCTAssertEqual(lowReps.adjustedReps(baseReps: 8, kind: .strength), 4)
        XCTAssertEqual(lowReps.adjustedReps(baseReps: 8, kind: .strength, setType: .warmup), 8)
        XCTAssertEqual(lowReps.adjustedReps(baseReps: 1, kind: .cardio), 1)

        // Sets clamping: 1...6, +1 main lift only (unless recovering from negative setDelta)
        let plusMain = CoachAdjustmentProfile.baseline.applying(.increaseSets)
        XCTAssertEqual(plusMain.adjustedSetCount(baseSets: 3, kind: .strength, isMainLift: true), 4)
        XCTAssertEqual(plusMain.adjustedSetCount(baseSets: 3, kind: .strength, isMainLift: false), 3)
        XCTAssertEqual(plusMain.adjustedSetCount(baseSets: 6, kind: .strength, isMainLift: true), 6)
        XCTAssertEqual(plusMain.adjustedSetCount(baseSets: 1, kind: .cardio, isMainLift: true), 1)

        var minusSets = CoachAdjustmentProfile.baseline
        for _ in 0..<5 {
            minusSets = minusSets.applying(.reduceSets)
        }
        XCTAssertEqual(minusSets.setDelta, -2)
        XCTAssertEqual(minusSets.adjustedSetCount(baseSets: 2, kind: .strength, isMainLift: true), 1)
        XCTAssertEqual(minusSets.adjustedSetCount(baseSets: 3, kind: .strength, isMainLift: false), 1)
    }

    @MainActor
    func testIdempotentSameSessionCheckInSwitchingAndCrossSessionStacking() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = LocalPersistence(baseDirectory: tempDir)
        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        let program = try XCTUnwrap(ProgramCatalog.program(id: "program-ul-hypertrophy-4d"))
        let day1 = try XCTUnwrap(program.days.first)
        store.pinActiveProgram(program)

        // First choice for wk_100: +30s rest
        store.recordCoachCheckIn(
            sessionId: "wk_100",
            programId: program.id,
            programDayId: day1.id,
            feedback: .hard,
            action: .increaseRest
        )
        XCTAssertEqual(store.resolvedCoachAdjustment(programId: program.id)?.restDeltaSec, 30)

        // Switch choice for SAME session wk_100 to -5% weight -> must NOT keep +30s rest
        store.recordCoachCheckIn(
            sessionId: "wk_100",
            programId: program.id,
            programDayId: day1.id,
            feedback: .hard,
            action: .reduceWeight
        )
        let afterSwitch = try XCTUnwrap(store.resolvedCoachAdjustment(programId: program.id))
        XCTAssertEqual(afterSwitch.restDeltaSec, 0)
        XCTAssertEqual(afterSwitch.weightScale, 0.95, accuracy: 0.001)

        // Second session wk_101 stacks cleanly
        store.recordCoachCheckIn(
            sessionId: "wk_101",
            programId: program.id,
            programDayId: day1.id,
            feedback: .veryHard,
            action: .reduceWeight
        )
        let afterSecond = try XCTUnwrap(store.resolvedCoachAdjustment(programId: program.id))
        XCTAssertEqual(afterSecond.weightScale, 0.90, accuracy: 0.001)

        // Reset clears adjustments
        store.resetCoachAdjustments(forProgramId: program.id)
        XCTAssertNil(store.resolvedCoachAdjustment(programId: program.id))
        XCTAssertNil(persistence.loadProgramCoachState().resolvedProfile(programId: program.id))
    }

    @MainActor
    func testStartRoutineAndBuildPreFilledSetsApplyCoachAdjustments() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = LocalPersistence(baseDirectory: tempDir)
        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        let program = try XCTUnwrap(ProgramCatalog.program(id: "program-ul-hypertrophy-4d"))
        let day1 = try XCTUnwrap(program.days.first)
        store.pinActiveProgram(program)

        // Save prior history for first exercise with a warmup + 2 working sets
        let priorWorkout = WorkoutSession(
            id: "wk_prev",
            title: "Upper A",
            date: "2026-12-01",
            startedAt: "2026-12-01T10:00:00.000Z",
            durationSec: 3000,
            exercises: [
                WorkoutExerciseLog(
                    id: "ex_prev_1",
                    exerciseId: day1.prescriptions[0].exerciseId,
                    sets: [
                        WorkoutSet(id: "s0", weightKg: 40, reps: 10, setType: .warmup, completed: true),
                        WorkoutSet(id: "s1", weightKg: 100, reps: 8, setType: .normal, completed: true),
                        WorkoutSet(id: "s2", weightKg: 100, reps: 8, setType: .normal, completed: true),
                    ]
                )
            ]
        )
        store.saveWorkout(priorWorkout)

        // Stack adjustments: +30s rest, -5% weight, +1 main lift set
        store.recordCoachCheckIn(
            sessionId: "wk_c1",
            programId: program.id,
            programDayId: day1.id,
            feedback: .hard,
            action: .increaseRest
        )
        store.recordCoachCheckIn(
            sessionId: "wk_c2",
            programId: program.id,
            programDayId: day1.id,
            feedback: .hard,
            action: .reduceWeight
        )
        store.recordCoachCheckIn(
            sessionId: "wk_c3",
            programId: program.id,
            programDayId: day1.id,
            feedback: .easy,
            action: .increaseSets
        )

        store.startProgramDay(day1, program: program)
        let draft = try XCTUnwrap(store.activeDraft)

        // Main lift #1 (index 0): base 3 sets + 1 main lift set = 4, rest clamped 180+30 = 210
        let first = draft.exercises[0]
        XCTAssertEqual(first.restSec, 210)
        XCTAssertEqual(first.sets.count, 4)
        // Warmup untouched, working sets reduced 100 -> 95
        XCTAssertEqual(first.sets[0].setType, .warmup)
        XCTAssertEqual(first.sets[0].weightKg, 40, accuracy: 0.001)
        XCTAssertEqual(first.sets[1].weightKg, 95, accuracy: 0.001)

        // Accessory #4 (index 3, non-main-lift): base 3 sets stays 3, rest 90+30 = 120, default 20kg -> 18.75kg
        let accessory = draft.exercises[3]
        XCTAssertEqual(accessory.restSec, 120)
        XCTAssertEqual(accessory.sets.count, 3)
        XCTAssertEqual(accessory.sets[0].weightKg, 18.75, accuracy: 0.001)
    }

    @MainActor
    func testFinishActiveWorkoutCapturesCompletedWorkoutContext() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = LocalPersistence(baseDirectory: tempDir)
        let store = DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        let program = try XCTUnwrap(ProgramCatalog.program(id: "program-ul-hypertrophy-4d"))
        let day1 = try XCTUnwrap(program.days.first)
        store.pinActiveProgram(program)
        store.startProgramDay(day1, program: program)
        store.updateActiveDraft { d in
            d.exercises[0].sets[0].completed = true
        }

        XCTAssertTrue(store.finishActiveWorkout())
        let session = try XCTUnwrap(store.completedCelebrationSession)
        let context = try XCTUnwrap(store.completedCelebrationContext)
        XCTAssertEqual(context.sessionId, session.id)
        XCTAssertEqual(context.programId, program.id)
        XCTAssertEqual(context.programDayId, day1.id)
        XCTAssertEqual(store.activeProgramState?.completedDayIDs, [day1.id])
    }

    func testCoachLocalizationCompletenessENAndVI() {
        let en = Locale(identifier: "en")
        let vi = Locale(identifier: "vi")

        for effort in WorkoutEffortFeedback.allCases {
            XCTAssertFalse(effort.localizedTitle(locale: en).isEmpty)
            XCTAssertNotEqual(
                effort.localizedTitle(locale: vi),
                effort.localizedTitle(locale: en),
                "Missing VI title for \(effort.rawValue)"
            )
            XCTAssertNotEqual(
                effort.trainerPrompt(locale: vi),
                effort.trainerPrompt(locale: en),
                "Missing VI prompt for \(effort.rawValue)"
            )
        }

        for action in CoachAdjustmentAction.allCases {
            XCTAssertNotEqual(
                action.localizedTitle(locale: vi),
                action.localizedTitle(locale: en),
                "Missing VI title for \(action.rawValue)"
            )
            if let enBadge = action.localizedBadge(locale: en),
               let viBadge = action.localizedBadge(locale: vi) {
                XCTAssertNotEqual(viBadge, enBadge, "Missing VI badge for \(action.rawValue)")
            }
        }

        let uiKeys = [
            "Start Today's Workout",
            "View Plan",
            "Coach tuned",
            "Reset",
            "Trainer Check-In",
            "How did today's workout feel?",
            "Saved to your Coach log",
            "Got it — keeping your current plan as-is.",
            "Feedback saved to your Coach log.",
        ]
        for key in uiKeys {
            XCTAssertNotEqual(
                L10n.string(key, locale: vi),
                L10n.string(key, locale: en),
                "Missing VI translation for \(key)"
            )
        }
    }
}
