import XCTest
@testable import FitTrack

final class LiveWorkoutCoachTests: XCTestCase {
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack_live_coach_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @MainActor
    private func makeStore(tempDir: URL) -> DataStore {
        let persistence = LocalPersistence(baseDirectory: tempDir)
        return DataStore(
            persistence: persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
    }

    func testActiveWorkoutDraftBackwardCompatibleDecodingWithoutTelemetry() throws {
        let legacyJSON = """
        {
          "title": "Legacy Push Day",
          "startedAt": 755000000,
          "exercises": [
            {
              "id": "we_1",
              "exerciseId": "bench-press-barbell",
              "restSec": 120,
              "sets": [
                { "id": "s_1", "weightKg": 80, "reps": 8, "completed": true }
              ]
            }
          ]
        }
        """
        let data = try XCTUnwrap(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(ActiveWorkoutDraft.self, from: data)
        XCTAssertEqual(decoded.title, "Legacy Push Day")
        XCTAssertEqual(decoded.exercises.count, 1)
        XCTAssertNil(decoded.lastSetCompletedAt)
        XCTAssertNil(decoded.lastRestExpiredAt)
        XCTAssertEqual(decoded.restOverrunCount, 0)
        XCTAssertEqual(decoded.highEffortEarlyCount, 0)
        XCTAssertEqual(decoded.easyPaceCount, 0)
        XCTAssertTrue(decoded.dismissedCoachPromptIDs.isEmpty)
        XCTAssertNil(decoded.midWorkoutAdjustmentKind)
        XCTAssertTrue(decoded.countedHighEffortSetIDs.isEmpty)
    }

    @MainActor
    func testRestOverrunTrackingAndBackgroundRestExpiryGuardrails() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = makeStore(tempDir: tempDir)
        let now = Date(timeIntervalSince1970: 1_765_000_000)

        let draft = ActiveWorkoutDraft(
            title: "Upper A",
            startedAt: now.addingTimeInterval(-900),
            exercises: [
                WorkoutExerciseLog(
                    id: "ex_bench",
                    exerciseId: "bench-press-barbell",
                    restSec: 90,
                    sets: [
                        WorkoutSet(id: "w1", weightKg: 40, reps: 10, setType: .warmup, completed: false),
                        WorkoutSet(id: "s1", weightKg: 100, reps: 8, setType: .normal, completed: false),
                        WorkoutSet(id: "s2", weightKg: 100, reps: 8, setType: .normal, completed: false),
                        WorkoutSet(id: "s3", weightKg: 100, reps: 8, setType: .normal, completed: false),
                    ]
                ),
                WorkoutExerciseLog(
                    id: "ex_run",
                    exerciseId: "outdoor-running",
                    restSec: 0,
                    sets: [
                        WorkoutSet(id: "c1", weightKg: 0, reps: 1, distanceKm: 3, durationSec: 900, completed: false)
                    ]
                ),
            ],
            lastRestExpiredAt: now.addingTimeInterval(-240)
        )
        store.activeDraft = draft

        // Warmup set must NOT increment restOverrunCount
        store.setWorkoutSetCompleted(exerciseLogId: "ex_bench", setId: "w1", completed: true, now: now)
        XCTAssertEqual(store.activeDraft?.restOverrunCount, 0)

        // Cardio set must NOT increment restOverrunCount
        store.setWorkoutSetCompleted(exerciseLogId: "ex_run", setId: "c1", completed: true, now: now)
        XCTAssertEqual(store.activeDraft?.restOverrunCount, 0)

        // Stop any warmup-triggered rest timer so we can test working-set rest overrun deterministically
        store.restTimer.clear()
        store.updateActiveDraft { d in
            d.lastRestExpiredAt = now.addingTimeInterval(-240)
        }

        // Working set #1 checked off 240s after rest expired -> overrun #1
        store.setWorkoutSetCompleted(exerciseLogId: "ex_bench", setId: "s1", completed: true, now: now)
        XCTAssertEqual(store.activeDraft?.restOverrunCount, 1)

        // Simulate app relaunch with an expired restEndDate saved on disk -> DataStore.init preserves lastRestExpiredAt
        store.restTimer.clear()
        var relaunchDraft = try XCTUnwrap(store.activeDraft)
        let expiredEnd = Date().addingTimeInterval(-240)
        relaunchDraft.restEndDate = expiredEnd
        relaunchDraft.lastRestExpiredAt = nil
        store.persistence.saveActiveDraft(relaunchDraft)

        let reloadedStore = makeStore(tempDir: tempDir)
        XCTAssertNil(reloadedStore.activeDraft?.restEndDate)
        XCTAssertNotNil(reloadedStore.activeDraft?.lastRestExpiredAt)

        // Working set #2 checked off 240s after expired restEndDate -> overrun #2 -> prompt fires
        reloadedStore.setWorkoutSetCompleted(
            exerciseLogId: "ex_bench",
            setId: "s2",
            completed: true,
            now: Date()
        )
        XCTAssertEqual(reloadedStore.activeDraft?.restOverrunCount, 2)

        let prompt = LiveWorkoutCoachEngine.evaluate(
            draft: try XCTUnwrap(reloadedStore.activeDraft),
            exercises: reloadedStore.appData.exercises,
            now: Date()
        )
        XCTAssertEqual(prompt?.id, .restOverrun)
    }

    func testHighEffortEarlyLongSessionAndEasyPaceTriggersWithPriorityAndDismissal() {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        let exercises = SeedData.defaultExercises

        let baseDraft = ActiveWorkoutDraft(
            title: "Session",
            startedAt: now.addingTimeInterval(-95 * 60),
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    restSec: 120,
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 100, reps: 8, rpe: 10, completed: true),
                        WorkoutSet(id: "s2", weightKg: 100, reps: 8, completed: false),
                    ]
                ),
                WorkoutExerciseLog(
                    id: "e2",
                    exerciseId: "barbell-row",
                    restSec: 90,
                    sets: [WorkoutSet(id: "s3", weightKg: 80, reps: 10, completed: false)]
                ),
                WorkoutExerciseLog(
                    id: "e3",
                    exerciseId: "lateral-raise",
                    restSec: 60,
                    sets: [WorkoutSet(id: "s4", weightKg: 10, reps: 15, completed: false)]
                ),
                WorkoutExerciseLog(
                    id: "e4",
                    exerciseId: "tricep-pushdown",
                    restSec: 60,
                    sets: [WorkoutSet(id: "s5", weightKg: 25, reps: 12, completed: false)]
                ),
            ],
            restOverrunCount: 2,
            highEffortEarlyCount: 2,
            easyPaceCount: 3
        )

        // Priority 1: restOverrun wins when all 4 qualify
        XCTAssertEqual(LiveWorkoutCoachEngine.evaluate(draft: baseDraft, exercises: exercises, now: now)?.id, .restOverrun)

        // Dismiss restOverrun -> Priority 2: highEffortEarly
        var d2 = baseDraft
        d2.dismissedCoachPromptIDs.append(LiveCoachPromptID.restOverrun.rawValue)
        XCTAssertEqual(LiveWorkoutCoachEngine.evaluate(draft: d2, exercises: exercises, now: now)?.id, .highEffortEarly)

        // Dismiss highEffortEarly -> Priority 3: longSession (95m > 35+20m)
        var d3 = d2
        d3.dismissedCoachPromptIDs.append(LiveCoachPromptID.highEffortEarly.rawValue)
        XCTAssertEqual(LiveWorkoutCoachEngine.evaluate(draft: d3, exercises: exercises, now: now)?.id, .longSession)

        // Dismiss longSession -> Priority 4: easyPace
        var d4 = d3
        d4.dismissedCoachPromptIDs.append(LiveCoachPromptID.longSession.rawValue)
        XCTAssertEqual(LiveWorkoutCoachEngine.evaluate(draft: d4, exercises: exercises, now: now)?.id, .easyPace)

        // Dismiss easyPace -> nil
        var d5 = d4
        d5.dismissedCoachPromptIDs.append(LiveCoachPromptID.easyPace.rawValue)
        XCTAssertNil(LiveWorkoutCoachEngine.evaluate(draft: d5, exercises: exercises, now: now))
    }

    @MainActor
    func testLiveCoachDraftMutationsNeverTouchCompletedSetsAndSupportUndo() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = makeStore(tempDir: tempDir)
        let now = Date(timeIntervalSince1970: 1_765_000_000)

        let draft = ActiveWorkoutDraft(
            title: "Upper Strength",
            startedAt: now.addingTimeInterval(-600),
            exercises: [
                WorkoutExerciseLog(
                    id: "ex1",
                    exerciseId: "bench-press-barbell",
                    restSec: 210,
                    sets: [
                        WorkoutSet(id: "w1", weightKg: 40, reps: 10, setType: .warmup, completed: false),
                        WorkoutSet(id: "s1", weightKg: 100, reps: 8, setType: .normal, completed: true),
                        WorkoutSet(id: "s2", weightKg: 100, reps: 8, setType: .normal, completed: false),
                    ]
                ),
                WorkoutExerciseLog(
                    id: "ex2",
                    exerciseId: "barbell-row",
                    restSec: 90,
                    sets: [
                        WorkoutSet(id: "r1", weightKg: 60, reps: 10, setType: .normal, completed: false),
                        WorkoutSet(id: "r2", weightKg: 60, reps: 10, setType: .normal, completed: false),
                    ]
                ),
                WorkoutExerciseLog(
                    id: "ex3",
                    exerciseId: "lateral-raise",
                    restSec: 60,
                    sets: [
                        WorkoutSet(id: "l1", weightKg: 20, reps: 12, setType: .normal, completed: false),
                    ]
                ),
                WorkoutExerciseLog(
                    id: "ex4",
                    exerciseId: "tricep-pushdown",
                    restSec: 60,
                    sets: [
                        WorkoutSet(id: "t1", weightKg: 25, reps: 12, setType: .normal, completed: false),
                    ]
                ),
            ]
        )
        store.activeDraft = draft

        // 1. Lighten remaining (-10%) -> skips warmup & completed, plate-rounds 100->90, 60->55, 20->17.5
        let lightenOutcome = try XCTUnwrap(store.applyLiveCoachAction(.lightenRemaining, for: .restOverrun))
        let lightDraft = try XCTUnwrap(store.activeDraft)
        XCTAssertEqual(lightDraft.exercises[0].sets[0].weightKg, 40, accuracy: 0.001)
        XCTAssertEqual(lightDraft.exercises[0].sets[1].weightKg, 100, accuracy: 0.001)
        XCTAssertEqual(lightDraft.exercises[0].sets[2].weightKg, 90, accuracy: 0.001)
        XCTAssertEqual(lightDraft.exercises[1].sets[0].weightKg, 55, accuracy: 0.001)
        XCTAssertEqual(lightDraft.exercises[2].sets[0].weightKg, 17.5, accuracy: 0.001)
        XCTAssertEqual(lightDraft.midWorkoutAdjustmentKind, .easedOff)

        // Undo restores weights & adjustment kind
        store.undoLiveCoachAction(lightenOutcome)
        XCTAssertEqual(try XCTUnwrap(store.activeDraft).exercises[0].sets[2].weightKg, 100, accuracy: 0.001)
        XCTAssertNil(store.activeDraft?.midWorkoutAdjustmentKind)

        // 2. Trim remaining sets (-1 set) -> keeps >= 1 working set per exercise
        let trimSetsOutcome = try XCTUnwrap(store.applyLiveCoachAction(.trimRemainingSets, for: .restOverrun))
        XCTAssertEqual(store.activeDraft?.exercises[0].sets.filter { $0.setType != .warmup }.count, 1)
        XCTAssertEqual(store.activeDraft?.exercises[0].sets.first(where: { $0.id == "s1" })?.completed, true)
        XCTAssertEqual(store.activeDraft?.exercises[2].sets.count, 1)
        store.undoLiveCoachAction(trimSetsOutcome)

        // 3. Drop last accessory
        let dropOutcome = try XCTUnwrap(store.applyLiveCoachAction(.dropLastAccessory, for: .restOverrun))
        XCTAssertEqual(store.activeDraft?.exercises.count, 3)
        XCTAssertEqual(store.activeDraft?.exercises.last?.id, "ex3")
        store.undoLiveCoachAction(dropOutcome)
        XCTAssertEqual(store.activeDraft?.exercises.count, 4)

        // 4. Add +30s rest clamped to 240s
        let restOutcome = try XCTUnwrap(store.applyLiveCoachAction(.addRestToday, for: .highEffortEarly))
        XCTAssertEqual(store.activeDraft?.exercises[0].restSec, 240)
        XCTAssertEqual(store.activeDraft?.exercises[1].restSec, 120)
        XCTAssertFalse(restOutcome.adjustedLiveRestTimer)
        store.undoLiveCoachAction(restOutcome)
        XCTAssertEqual(store.activeDraft?.exercises[0].restSec, 210)

        // 4b. When rest timer wasn't running at action time, Undo must NOT touch a newly started rest timer
        store.restTimer.start(seconds: 120)
        let restOutcome2 = try XCTUnwrap(store.applyLiveCoachAction(.addRestToday, for: .highEffortEarly))
        XCTAssertTrue(restOutcome2.adjustedLiveRestTimer)
        store.undoLiveCoachAction(restOutcome2)
        store.restTimer.clear()

        // 4c. addRestToday prompt must NOT fire when all incomplete exercises have rest OFF or already maxed at 240s
        let maxedDraft = ActiveWorkoutDraft(
            title: "Maxed Rest",
            exercises: [
                WorkoutExerciseLog(id: "m1", exerciseId: "bench-press-barbell", restSec: 240, sets: [
                    WorkoutSet(id: "ms1", weightKg: 100, reps: 5, rpe: 10, completed: true),
                    WorkoutSet(id: "ms2", weightKg: 100, reps: 5, completed: false),
                ]),
                WorkoutExerciseLog(id: "m2", exerciseId: "barbell-row", restSec: 0, sets: [
                    WorkoutSet(id: "ms3", weightKg: 80, reps: 8, completed: false),
                ]),
            ],
            highEffortEarlyCount: 2
        )
        XCTAssertNil(LiveWorkoutCoachEngine.evaluate(draft: maxedDraft, exercises: SeedData.defaultExercises))

        // 5. Trim to current + 1 exercise (ex1 is partially completed -> keep ex1 + ex2 only)
        let trimExOutcome = try XCTUnwrap(store.applyLiveCoachAction(.trimToCurrentPlusOne, for: .longSession))
        XCTAssertEqual(store.activeDraft?.exercises.map(\.id), ["ex1", "ex2"])
        store.undoLiveCoachAction(trimExOutcome)
        XCTAssertEqual(store.activeDraft?.exercises.count, 4)

        // 6. Bump remaining weights (+5%)
        _ = try XCTUnwrap(store.applyLiveCoachAction(.bumpRemainingWeights, for: .easyPace))
        let bumpedDraft = try XCTUnwrap(store.activeDraft)
        XCTAssertEqual(bumpedDraft.exercises[0].sets[1].weightKg, 100, accuracy: 0.001)
        XCTAssertEqual(bumpedDraft.exercises[0].sets[2].weightKg, 105, accuracy: 0.001)
        XCTAssertEqual(bumpedDraft.midWorkoutAdjustmentKind, .pushedHarder)
    }

    @MainActor
    func testEndToEndMidWorkoutContextAndConsecutiveHardSessionDetection() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = makeStore(tempDir: tempDir)
        let program = try XCTUnwrap(ProgramCatalog.program(id: "program-ul-hypertrophy-4d"))
        let day1 = try XCTUnwrap(program.days.first)
        store.pinActiveProgram(program)
        store.startProgramDay(day1, program: program)

        store.updateActiveDraft { d in
            d.exercises[0].sets[0].completed = true
            d.midWorkoutAdjustmentKind = .easedOff
        }
        XCTAssertTrue(store.finishActiveWorkout())
        let ctx = try XCTUnwrap(store.completedCelebrationContext)
        XCTAssertEqual(ctx.midWorkoutAdjustmentKind, .easedOff)

        // Consecutive hard session streak detection
        store.recordCoachCheckIn(
            sessionId: "s_1",
            programId: program.id,
            programDayId: day1.id,
            feedback: .hard,
            action: .increaseRest
        )
        XCTAssertEqual(store.programCoachState.consecutiveHardSessionCount(forProgramId: program.id), 1)
        XCTAssertEqual(
            store.programCoachState.consecutiveHardSessionCount(
                forProgramId: program.id,
                currentFeedback: .veryHard
            ),
            2
        )
        XCTAssertEqual(
            store.programCoachState.consecutiveHardSessionCount(
                forProgramId: program.id,
                currentFeedback: .normal
            ),
            0
        )
    }

    func testLiveCoachLocalizationCompletenessENAndVI() {
        let en = Locale(identifier: "en")
        let vi = Locale(identifier: "vi")

        for action in LiveCoachAction.allCases {
            XCTAssertNotEqual(
                action.localizedTitle(locale: vi),
                action.localizedTitle(locale: en),
                "Missing VI title for LiveCoachAction.\(action.rawValue)"
            )
        }

        let uiKeys = [
            "Taking longer breaks?",
            "Looks like you're taking longer breaks today — feeling a bit off?",
            "Pushing hard early",
            "You're pushing really hard early — want a bit more recovery?",
            "Long session so far",
            "We've been at it for a while — want to wrap up light?",
            "Feeling strong today",
            "You're flying through these sets — feeling strong today?",
            "Undo",
            "You eased up mid-workout — smart listening to your body. Want to carry that into next session too?",
            "You bumped weights mid-workout — great momentum! Want to lock that in for next time?",
            "That's 2+ tough sessions in a row — consider lighter weights or an extra rest day to bounce back stronger.",
        ]
        for key in uiKeys {
            XCTAssertNotEqual(
                L10n.string(key, locale: vi),
                L10n.string(key, locale: en),
                "Missing VI translation for \(key)"
            )
        }
    }

    @MainActor
    func testPostCompletionLowRPEIncrementsEasyPaceAndUncheckRollsBackHighEffort() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = makeStore(tempDir: tempDir)

        store.activeDraft = ActiveWorkoutDraft(
            title: "Upper",
            exercises: [
                WorkoutExerciseLog(
                    id: "ex1",
                    exerciseId: "bench-press-barbell",
                    restSec: 90,
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 80, reps: 8, setType: .normal, completed: false),
                        WorkoutSet(id: "s2", weightKg: 80, reps: 8, setType: .normal, completed: false),
                        WorkoutSet(id: "s3", weightKg: 80, reps: 8, setType: .normal, completed: false),
                    ]
                )
            ],
            estimatedMinutes: 45
        )
        XCTAssertEqual(LiveWorkoutCoachEngine.estimatedSessionMinutes(for: store.activeDraft!), 45)

        // Complete s1 first, then set RPE 6 -> should increment easyPaceCount
        store.setWorkoutSetCompleted(exerciseLogId: "ex1", setId: "s1", completed: true)
        var s1 = store.activeDraft!.exercises[0].sets[0]
        s1.rpe = 6.0
        store.updateWorkoutSet(exerciseLogId: "ex1", setId: "s1", updatedSet: s1)
        XCTAssertEqual(store.activeDraft?.easyPaceCount, 1)

        // Mark s2 as failure and complete -> increments highEffortEarlyCount; unchecking rolls it back
        var s2 = store.activeDraft!.exercises[0].sets[1]
        s2.setType = .failure
        store.updateWorkoutSet(exerciseLogId: "ex1", setId: "s2", updatedSet: s2)
        store.setWorkoutSetCompleted(exerciseLogId: "ex1", setId: "s2", completed: true)
        XCTAssertEqual(store.activeDraft?.highEffortEarlyCount, 1)

        store.setWorkoutSetCompleted(exerciseLogId: "ex1", setId: "s2", completed: false)
        XCTAssertEqual(store.activeDraft?.highEffortEarlyCount, 0)
    }
}
