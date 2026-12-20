import XCTest
@testable import FitTrack

final class PlanPersonalizationAndInjuryTests: XCTestCase {
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack_personalizer_\(UUID().uuidString)", isDirectory: true)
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

    func testFourDaysAndSixtyMinutesAlwaysRespectedEvenForBeginners() {
        let input = OnboardingSurveyInput(
            primaryGoal: .muscleBuilding,
            focusAreas: [.fullBody],
            experienceLevel: .beginner,
            daysPerWeek: 4,
            minutesPerSession: 60,
            equipment: .fullGym
        )

        let result = ProgramRecommender.recommend(for: input)
        XCTAssertEqual(result.topProgram.daysPerWeek, 4)
        XCTAssertEqual(result.topProgram.days.count, 4)
        XCTAssertEqual(result.recommendedWeeklyWorkouts, 4)
        XCTAssertEqual(result.topProgram.minutesPerSession, 60)
        for day in result.topProgram.days {
            XCTAssertEqual(day.mainPrescriptions.count, 5, "60-min day should have 5 main lifts")
            XCTAssertFalse(day.warmupPrescriptions.isEmpty, "Personalized day should include warm-up drills")
            XCTAssertFalse(day.cooldownPrescriptions.isEmpty, "Personalized day should include cool-down stretches")
            XCTAssertGreaterThanOrEqual(day.estimatedMinutes, 45)
            XCTAssertLessThanOrEqual(day.estimatedMinutes, 70)
        }
        XCTAssertEqual(result.topProgram.scheduleBadgeKey, "4 days/wk")
    }

    func testThreeDayBodyweightExpandsToFourDaysAndRespectsEquipment() {
        let input = OnboardingSurveyInput(
            primaryGoal: .fatLossRecomp,
            experienceLevel: .beginner,
            daysPerWeek: 4,
            minutesPerSession: 60,
            equipment: .bodyweightOnly
        )

        let result = ProgramRecommender.recommend(for: input)
        XCTAssertEqual(result.topProgram.daysPerWeek, 4)
        XCTAssertEqual(result.topProgram.days.count, 4)
        XCTAssertEqual(result.topProgram.minutesPerSession, 60)

        let exerciseByID = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })
        for day in result.topProgram.days {
            XCTAssertFalse(day.prescriptions.isEmpty)
            for rx in day.prescriptions {
                let def = exerciseByID[rx.exerciseId]
                XCTAssertNotNil(def, "Unknown exercise \(rx.exerciseId)")
                if let def {
                    XCTAssertTrue(
                        ["Bodyweight", "Outdoor / Treadmill"].contains(def.equipment),
                        "Bodyweight plan used incompatible equipment \(def.equipment) for \(def.id)"
                    )
                }
            }
        }
    }

    func testAllSevenInjuryAreasSwapToValidSafeEquipmentCompatibleExercises() {
        let exerciseByID = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })

        for area in InjuryArea.allCases {
            for env in TrainingEnvironment.allCases {
                let injury = InjuryProfile.make(areas: [area], mode: .avoidAggravating, timeline: .threeToFourWeeks)
                let survey = OnboardingSurveyInput(
                    primaryGoal: .muscleBuilding,
                    experienceLevel: .intermediate,
                    daysPerWeek: 4,
                    minutesPerSession: 50,
                    equipment: env,
                    injuryProfile: injury
                )

                for baseProgram in ProgramCatalog.programs(for: env) {
                    let adapted = ProgramPersonalizer.adapt(baseProgram, for: survey, injuryProfile: injury)
                    for day in adapted.program.days {
                        for rx in day.prescriptions {
                            XCTAssertFalse(
                                area.contraindicatedExerciseIDs.contains(rx.exerciseId),
                                "Contraindicated exercise \(rx.exerciseId) remained for \(area.rawValue) in \(baseProgram.id)"
                            )
                            let def = exerciseByID[rx.exerciseId]
                            XCTAssertNotNil(def, "Unknown replacement \(rx.exerciseId)")
                            if let def {
                                switch env {
                                case .fullGym:
                                    break
                                case .homeDumbbells:
                                    XCTAssertTrue(["Dumbbell", "Bodyweight", "Outdoor / Treadmill"].contains(def.equipment))
                                case .bodyweightOnly:
                                    XCTAssertTrue(["Bodyweight", "Outdoor / Treadmill"].contains(def.equipment))
                                }
                            }
                        }
                    }
                }
            }
        }

        // Combined Knees + Lower Back injury must not swap into either area's contraindicated moves
        let combined = InjuryProfile.make(areas: [.knees, .lowerBack], mode: .avoidAggravating)
        let combinedExcluded = InjuryArea.knees.contraindicatedExerciseIDs.union(InjuryArea.lowerBack.contraindicatedExerciseIDs)
        let ulProgram = ProgramCatalog.program(id: "program-ul-hypertrophy-4d")!
        let adaptedCombined = ProgramPersonalizer.adapt(ulProgram, for: nil, injuryProfile: combined)
        XCTAssertGreaterThan(adaptedCombined.swappedExercisesCount, 0)
        for day in adaptedCombined.program.days {
            for rx in day.prescriptions {
                XCTAssertFalse(combinedExcluded.contains(rx.exerciseId))
            }
        }
    }

    func testGentleLoadSensitivityModeAdjustsVolumeRPEAndNote() throws {
        let injury = InjuryProfile.make(areas: [.knees], mode: .gentleLoad, timeline: .oneToTwoWeeks)
        let ulProgram = try XCTUnwrap(ProgramCatalog.program(id: "program-ul-hypertrophy-4d"))
        let adapted = ProgramPersonalizer.adapt(ulProgram, for: nil, injuryProfile: injury)

        XCTAssertEqual(adapted.swappedExercisesCount, 0)
        XCTAssertGreaterThan(adapted.gentleLoadAdjustedCount, 0)
        let squatRx = try XCTUnwrap(adapted.program.days[1].prescriptions.first(where: { $0.exerciseId == "back-squat-barbell" }))
        XCTAssertEqual(squatRx.sets, 2)
        XCTAssertLessThanOrEqual(squatRx.targetRPE ?? 10, 7.5)
        XCTAssertEqual(squatRx.noteKey, "Gentle load: control tempo & stay pain-free")
    }

    @MainActor
    func testInjuryProfilePersistenceRecoveryExpiryAndBackwardCompatibleDecoding() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let now = Date(timeIntervalSince1970: 1_765_000_000)
        let store = makeStore(tempDir: tempDir)
        XCTAssertFalse(store.injuryProfile.isActive)

        // Expired injury profile triggers recovery check-in
        let expired = InjuryProfile(
            activeAreas: [.knees],
            selectedConditions: ["Runner's knee"],
            sensitivityMode: .avoidAggravating,
            timeline: .oneToTwoWeeks,
            startedAt: now.addingTimeInterval(-15 * 86400),
            estimatedEndDate: now.addingTimeInterval(-3600)
        )
        store.updateInjuryProfile(expired)
        XCTAssertTrue(store.injuryProfile.isRecoveryCheckInDue(now: now))

        // Extend by 2 weeks clears due check-in
        store.extendInjuryRecovery(byWeeks: 2, now: now)
        XCTAssertFalse(store.injuryProfile.isRecoveryCheckInDue(now: now))

        // Reload from disk preserves profile
        let reloaded = makeStore(tempDir: tempDir)
        XCTAssertEqual(reloaded.injuryProfile.activeAreas, [.knees])
        XCTAssertEqual(reloaded.injuryProfile.selectedConditions, ["Runner's knee"])

        // Mark ongoing clears end date
        reloaded.markInjuryOngoing()
        XCTAssertNil(reloaded.injuryProfile.estimatedEndDate)
        XCTAssertFalse(reloaded.injuryProfile.isRecoveryCheckInDue(now: now))

        // Mark healed clears injury profile
        reloaded.markInjuryHealed()
        XCTAssertFalse(reloaded.injuryProfile.isActive)

        // Legacy OnboardingSurveyInput & ActiveProgramState JSON without new fields decode cleanly
        let legacySurveyJSON = """
        {
          "language": "en",
          "units": { "weight": "kg", "distance": "km", "length": "cm" },
          "gender": "male",
          "primaryGoal": "Muscle Building",
          "focusAreas": [],
          "focusMuscles": [],
          "experienceLevel": "Beginner",
          "daysPerWeek": 4,
          "minutesPerSession": 60,
          "equipment": "full_gym",
          "activityLevel": "moderatelyActive"
        }
        """
        let decodedSurvey = try JSONDecoder().decode(OnboardingSurveyInput.self, from: Data(legacySurveyJSON.utf8))
        XCTAssertFalse(decodedSurvey.injuryProfile.isActive)
        XCTAssertEqual(decodedSurvey.daysPerWeek, 4)

        let legacyActiveJSON = """
        {
          "programId": "program-ul-hypertrophy-4d",
          "completedDayIDs": ["ul-day-1"],
          "completedCycles": 1,
          "startedAt": "2026-12-01T10:00:00Z"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedActive = try decoder.decode(ActiveProgramState.self, from: Data(legacyActiveJSON.utf8))
        XCTAssertNil(decodedActive.appliedSurvey)
        XCTAssertEqual(decodedActive.completedCycles, 1)
    }

    func testEightWeekProjectionModesAndENVILocalizations() {
        let baseProgram = ProgramCatalog.program(id: "program-ul-hypertrophy-4d")!

        // Weight loss mode
        let lossSurvey = OnboardingSurveyInput(
            primaryGoal: .fatLossRecomp,
            daysPerWeek: 4,
            minutesPerSession: 60,
            currentWeightKg: 82,
            targetWeightKg: 75
        )
        let lossProj = ProgramPersonalizer.buildEightWeekProjection(for: lossSurvey, adaptedProgram: baseProgram)
        XCTAssertEqual(lossProj.mode, .weightLoss)
        XCTAssertEqual(lossProj.points.count, 5)
        XCTAssertLessThan(lossProj.projectedWeek8WeightKg ?? 99, 82)
        XCTAssertNotNil(lossProj.estimatedGoalDate)
        XCTAssertEqual(lossProj.totalEightWeekSessions, 32)

        // Strength mode (when biometrics omitted)
        let strengthSurvey = OnboardingSurveyInput(primaryGoal: .muscleBuilding, daysPerWeek: 4, minutesPerSession: 60)
        let strengthProj = ProgramPersonalizer.buildEightWeekProjection(for: strengthSurvey, adaptedProgram: baseProgram)
        XCTAssertEqual(strengthProj.mode, .strengthAndConsistency)
        XCTAssertGreaterThan(strengthProj.projectedStrengthGainPercent, 10)

        let en = Locale(identifier: "en")
        let vi = Locale(identifier: "vi")
        for area in InjuryArea.allCases {
            XCTAssertNotEqual(area.localizedTitle(locale: vi), area.localizedTitle(locale: en))
            XCTAssertNotEqual(area.localizedShortName(locale: vi), area.localizedShortName(locale: en))
            for cond in area.conditionKeys {
                XCTAssertNotEqual(L10n.string(cond, locale: vi), L10n.string(cond, locale: en), "Missing VI for condition \(cond)")
            }
        }
        for mode in InjurySensitivityMode.allCases {
            XCTAssertNotEqual(mode.localizedTitle(locale: vi), mode.localizedTitle(locale: en))
            XCTAssertNotEqual(mode.localizedDescription(locale: vi), mode.localizedDescription(locale: en))
        }
        for timeline in InjuryRecoveryTimeline.allCases {
            XCTAssertNotEqual(timeline.localizedTitle(locale: vi), timeline.localizedTitle(locale: en))
        }
    }

    @MainActor
    func testExplicitNoneInjuryDoesNotResurrectSurveyInjuryAndNewInjuryBlocksStaleOverrides() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = makeStore(tempDir: tempDir)

        let surveyWithKnee = OnboardingSurveyInput(
            primaryGoal: .muscleBuilding,
            daysPerWeek: 3,
            minutesPerSession: 45,
            equipment: .fullGym,
            injuryProfile: InjuryProfile.make(areas: [.knees], mode: .avoidAggravating)
        )
        let base = try XCTUnwrap(ProgramCatalog.program(id: "program-ul-hypertrophy-4d"))

        // Explicit InjuryProfile.none passed to adapt must NOT resurrect survey's knee injury
        let healedAdapt = ProgramPersonalizer.adapt(base, for: surveyWithKnee, injuryProfile: InjuryProfile.none)
        XCTAssertEqual(healedAdapt.swappedExercisesCount, 0)

        // Multi-injury bodyweight should not duplicate planks
        let multiInjury = InjuryProfile.make(areas: [.shoulders, .wristsElbows], mode: .avoidAggravating)
        let bwProgram = try XCTUnwrap(ProgramCatalog.program(id: "program-bodyweight-calisthenics-3d"))
        let bwSurvey = OnboardingSurveyInput(daysPerWeek: 3, minutesPerSession: 45, equipment: .bodyweightOnly, injuryProfile: multiInjury)
        let adaptedBW = ProgramPersonalizer.adapt(bwProgram, for: bwSurvey, injuryProfile: multiInjury)
        for day in adaptedBW.program.days {
            let ids = day.prescriptions.map(\.exerciseId)
            XCTAssertEqual(Set(ids).count, ids.count, "Duplicate exercise inserted in \(day.id)")
        }

        // Adapted 3-day import + stale override blocked by new injury
        let adapted3Day = ProgramPersonalizer.adapt(base, for: OnboardingSurveyInput(daysPerWeek: 3, minutesPerSession: 45), injuryProfile: InjuryProfile.none).program
        _ = store.importProgramToRoutines(adapted3Day)
        store.pinActiveProgram(adapted3Day)
        store.programExerciseOverrides[adapted3Day.id] = ["bench-press-barbell": "overhead-press"]

        store.updateInjuryProfile(InjuryProfile.make(areas: [.shoulders], mode: .avoidAggravating))
        let resolved = try XCTUnwrap(store.resolvedProgram(id: adapted3Day.id))
        let allResolvedIDs = resolved.days.flatMap { $0.prescriptions.map(\.exerciseId) }
        XCTAssertFalse(allResolvedIDs.contains("overhead-press"), "Stale override bypassed new shoulder injury")
    }

    func testFiveDurationTiersScaleMonotonicallyAndRespectMobilityToggle() throws {
        let base = try XCTUnwrap(ProgramCatalog.program(id: "program-ul-hypertrophy-4d"))
        var prevMainCount = 0
        var prevEstimated = 0

        for minutes in [30, 45, 60, 90, 120] {
            let survey = OnboardingSurveyInput(
                primaryGoal: .muscleBuilding,
                experienceLevel: .intermediate,
                daysPerWeek: 4,
                minutesPerSession: minutes,
                equipment: .fullGym,
                includeWarmupAndCooldown: true
            )
            let adapted = ProgramPersonalizer.adapt(base, for: survey, injuryProfile: .none).program
            let day = try XCTUnwrap(adapted.days.first)
            XCTAssertEqual(adapted.minutesPerSession, minutes)
            XCTAssertGreaterThanOrEqual(day.mainPrescriptions.count, prevMainCount, "Main lifts should not shrink at \(minutes)m")
            XCTAssertGreaterThanOrEqual(day.estimatedMinutes, prevEstimated, "Estimated time should grow with \(minutes)m tier")
            XCTAssertFalse(day.warmupPrescriptions.isEmpty)
            XCTAssertFalse(day.cooldownPrescriptions.isEmpty)
            if minutes == 60 {
                XCTAssertEqual(day.mainPrescriptions.count, 5)
            }
            if minutes == 90 {
                XCTAssertGreaterThanOrEqual(day.mainPrescriptions.count, 7)
            }
            if minutes == 120 {
                XCTAssertGreaterThanOrEqual(day.mainPrescriptions.count, 9)
            }
            prevMainCount = day.mainPrescriptions.count
            prevEstimated = day.estimatedMinutes
        }

        // Toggle OFF mobility -> main prescriptions only
        let noMobilitySurvey = OnboardingSurveyInput(
            primaryGoal: .muscleBuilding,
            experienceLevel: .intermediate,
            daysPerWeek: 4,
            minutesPerSession: 60,
            equipment: .fullGym,
            includeWarmupAndCooldown: false
        )
        let adaptedNoMob = ProgramPersonalizer.adapt(base, for: noMobilitySurvey, injuryProfile: .none).program
        for day in adaptedNoMob.days {
            XCTAssertTrue(day.warmupPrescriptions.isEmpty)
            XCTAssertTrue(day.cooldownPrescriptions.isEmpty)
            XCTAssertFalse(day.hasMobilityPhases)
        }
    }

    @MainActor
    func testUpdateActiveProgramPreferencesAndMobilityWorkflow() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = makeStore(tempDir: tempDir)

        let base = try XCTUnwrap(ProgramCatalog.program(id: "program-ul-hypertrophy-4d"))
        let initialSurvey = OnboardingSurveyInput(
            primaryGoal: .muscleBuilding,
            experienceLevel: .intermediate,
            daysPerWeek: 4,
            minutesPerSession: 60,
            equipment: .fullGym,
            includeWarmupAndCooldown: true
        )
        store.pinActiveProgram(base, appliedSurvey: initialSurvey)
        let adapted60 = try XCTUnwrap(store.resolvedProgram(id: base.id))
        _ = store.importProgramToRoutines(adapted60)

        store.updateActiveProgramPreferences(
            programId: base.id,
            minutesPerSession: 90,
            includeWarmupAndCooldown: true
        )
        let adapted90 = try XCTUnwrap(store.resolvedProgram(id: base.id))
        XCTAssertEqual(adapted90.minutesPerSession, 90)
        XCTAssertGreaterThanOrEqual(adapted90.days[0].mainPrescriptions.count, 7)

        // Starting the day tags warmup/cooldown phases and supports skip/toggle
        store.startProgramDay(adapted90.days[0], program: adapted90)
        let draft = try XCTUnwrap(store.activeDraft)
        let warmupLog = try XCTUnwrap(draft.exercises.first { draft.exercisePhasesByLogID[$0.id] == .warmup })
        store.toggleMobilityExerciseCompleted(logId: warmupLog.id)
        XCTAssertTrue(try XCTUnwrap(store.activeDraft?.exercises.first(where: { $0.id == warmupLog.id })).sets.allSatisfy(\.completed))

        store.skipWorkoutPhase(.cooldown)
        let afterSkip = try XCTUnwrap(store.activeDraft)
        XCTAssertTrue(afterSkip.exercises.allSatisfy { afterSkip.exercisePhasesByLogID[$0.id] != .cooldown })
    }
}
