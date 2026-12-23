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

    func testInjurySafetyEngineCoversAllBuiltInsCustomAndConditions() {
        let lowerBack = InjuryProfile.make(areas: [.lowerBack], mode: .avoidAggravating)
        let discSciatica = InjuryProfile.make(areas: [.lowerBack], conditions: ["Disc / sciatica"], mode: .avoidAggravating)
        let elbow = InjuryProfile.make(areas: [.wristsElbows], conditions: ["Tennis / golfer's elbow"], mode: .avoidAggravating)
        let plantar = InjuryProfile.make(areas: [.anklesFeet], conditions: ["Plantar fasciitis"], mode: .avoidAggravating)

        // Every exercise in SeedData.defaultExercises (built-in or OTA) must have explicit stress tags
        XCTAssertFalse(SeedData.defaultExercises.isEmpty)
        for ex in SeedData.defaultExercises {
            let hasExplicitTags = InjurySafetyEngine.builtInStressTags[ex.id] != nil || ex.stressTags != nil
            XCTAssertTrue(hasExplicitTags, "Missing explicit stress tags for \(ex.id)")
        }

        // Verify stressTags(for:) precedence: explicit exercise.stressTags -> builtInStressTags -> inferred
        let overriddenSafeTBar = ExerciseDefinition(
            id: "t-bar-row",
            name: "T-Bar Row",
            muscleGroup: .upperBack,
            equipment: "Machine",
            kind: .strength,
            stressTags: []
        )
        XCTAssertTrue(InjurySafetyEngine.stressTags(for: overriddenSafeTBar).isEmpty)
        XCTAssertEqual(InjurySafetyEngine.assess(overriddenSafeTBar, against: lowerBack).riskLevel, .safe)

        let customWithExplicitTag = ExerciseDefinition(
            id: "custom-chest-safe-name",
            name: "Gentle Cable Pull",
            muscleGroup: .upperBack,
            equipment: "Cable",
            kind: .strength,
            isCustom: true,
            stressTags: [.lumbarShearHinge]
        )
        XCTAssertEqual(InjurySafetyEngine.stressTags(for: customWithExplicitTag), [.lumbarShearHinge])
        XCTAssertEqual(InjurySafetyEngine.assess(customWithExplicitTag, against: lowerBack).riskLevel, .avoid)

        let customWithoutExplicitTags = ExerciseDefinition(
            id: "custom-inferred-only",
            name: "Barbell Good Morning",
            muscleGroup: .hamstrings,
            equipment: "Barbell",
            kind: .strength,
            isCustom: true
        )
        XCTAssertTrue(InjurySafetyEngine.stressTags(for: customWithoutExplicitTags).contains(.lumbarShearHinge))

        // T-Bar Row is avoided for lower back; Chest-Supported Row & Single Arm Iso Row are safe
        let tBar = SeedData.defaultExercises.first { $0.id == "t-bar-row" }!
        let chestRow = SeedData.defaultExercises.first { $0.id == "chest-supported-row" }!
        let isoRow = SeedData.defaultExercises.first { $0.id == "single-arm-iso-row" }!
        XCTAssertEqual(InjurySafetyEngine.assess(tBar, against: lowerBack).riskLevel, .avoid)
        XCTAssertEqual(InjurySafetyEngine.assess(chestRow, against: lowerBack).riskLevel, .safe)
        XCTAssertEqual(InjurySafetyEngine.assess(isoRow, against: lowerBack).riskLevel, .safe)

        // Condition escalations
        let legPress = SeedData.defaultExercises.first { $0.id == "leg-press" }!
        let seatedRow = SeedData.defaultExercises.first { $0.id == "seated-row-cable" }!
        XCTAssertEqual(InjurySafetyEngine.assess(legPress, against: lowerBack).riskLevel, .caution)
        XCTAssertEqual(InjurySafetyEngine.assess(legPress, against: discSciatica).riskLevel, .avoid)
        XCTAssertEqual(InjurySafetyEngine.assess(seatedRow, against: discSciatica).riskLevel, .avoid)

        let hammerCurl = SeedData.defaultExercises.first { $0.id == "hammer-curl-dumbbell" }!
        XCTAssertEqual(InjurySafetyEngine.assess(hammerCurl, against: elbow).riskLevel, .avoid)

        let deadlift = SeedData.defaultExercises.first { $0.id == "deadlift-barbell" }!
        XCTAssertEqual(InjurySafetyEngine.assess(deadlift, against: plantar).riskLevel, .avoid)

        // Custom exercise inference
        let customTBar = ExerciseDefinition(id: "custom-tbar", name: "Landmine T-Bar Row", muscleGroup: .upperBack, equipment: "Barbell", kind: .strength, isCustom: true)
        let customGoodMorning = ExerciseDefinition(id: "custom-gm", name: "Barbell Good Morning", muscleGroup: .hamstrings, equipment: "Barbell", kind: .strength, isCustom: true)
        let customFrontSquat = ExerciseDefinition(id: "custom-fs", name: "Front Squat", muscleGroup: .quadriceps, equipment: "Barbell", kind: .strength, isCustom: true)
        let customBoxJump = ExerciseDefinition(id: "custom-bj", name: "Box Jump", muscleGroup: .fullBody, equipment: "Bodyweight", kind: .reps, isCustom: true)
        let customBTN = ExerciseDefinition(id: "custom-btn", name: "Behind-the-Neck Press", muscleGroup: .frontDelts, equipment: "Barbell", kind: .strength, isCustom: true)
        XCTAssertEqual(InjurySafetyEngine.assess(customTBar, against: lowerBack).riskLevel, .avoid)
        XCTAssertEqual(InjurySafetyEngine.assess(customGoodMorning, against: lowerBack).riskLevel, .avoid)
        XCTAssertEqual(InjurySafetyEngine.assess(customFrontSquat, against: InjuryProfile.make(areas: [.knees])).riskLevel, .avoid)
        XCTAssertEqual(InjurySafetyEngine.assess(customBoxJump, against: InjuryProfile.make(areas: [.knees])).riskLevel, .avoid)
        XCTAssertEqual(InjurySafetyEngine.assess(customBTN, against: InjuryProfile.make(areas: [.shoulders])).riskLevel, .avoid)
    }

    func testSafeReplacementsPreserveMuscleGroupCoherence() throws {
        let lowerBack = InjuryProfile.make(areas: [.lowerBack], mode: .avoidAggravating)
        let catalog = SeedData.defaultExercises
        let tBar = try XCTUnwrap(catalog.first { $0.id == "t-bar-row" })
        let backSquat = try XCTUnwrap(catalog.first { $0.id == "back-squat-barbell" })
        let rdl = try XCTUnwrap(catalog.first { $0.id == "romanian-deadlift" })

        let tBarSwap = try XCTUnwrap(
            InjurySafetyEngine.findSafeReplacement(
                for: tBar,
                profile: lowerBack,
                equipment: .fullGym,
                usedIDs: ["t-bar-row", "chest-supported-row", "lat-pulldown"],
                catalog: catalog
            )
        )
        XCTAssertTrue([.upperBack, .lats, .rearDelts].contains(tBarSwap.muscleGroup), "Expected back/pull swap for T-Bar Row, got \(tBarSwap.id)")
        XCTAssertNotEqual(tBarSwap.id, "leg-press")

        let squatSwap = try XCTUnwrap(
            InjurySafetyEngine.findSafeReplacement(
                for: backSquat,
                profile: lowerBack,
                equipment: .fullGym,
                usedIDs: ["back-squat-barbell"],
                catalog: catalog
            )
        )
        XCTAssertTrue([.quadriceps, .glutes, .hamstrings].contains(squatSwap.muscleGroup), "Expected lower-body swap for Back Squat, got \(squatSwap.id)")

        let rdlSwap = try XCTUnwrap(
            InjurySafetyEngine.findSafeReplacement(
                for: rdl,
                profile: lowerBack,
                equipment: .fullGym,
                usedIDs: ["romanian-deadlift"],
                catalog: catalog
            )
        )
        XCTAssertTrue([.hamstrings, .glutes, .calves].contains(rdlSwap.muscleGroup), "Expected posterior lower swap for RDL, got \(rdlSwap.id)")
    }

    @MainActor
    func testActiveWorkoutAutoSwapsUnstartedAndRestoresOnHealAndPreservesStartedSets() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = makeStore(tempDir: tempDir)

        // Start a routine containing T-Bar Row + Lat Pulldown
        let routine = RoutineTemplate(
            id: "custom-pull",
            title: "Pull Test",
            subtitle: "T-Bar & Lat Pulldown",
            ids: ["t-bar-row", "lat-pulldown"]
        )
        store.startRoutine(routine)
        XCTAssertEqual(store.activeDraft?.exercises.map(\.exerciseId), ["t-bar-row", "lat-pulldown"])

        // Adding Lower Back injury immediately swaps unstarted T-Bar Row to a spine-safe back alternative
        let lowerBack = InjuryProfile.make(areas: [.lowerBack], mode: .avoidAggravating)
        store.updateInjuryProfile(lowerBack)

        let afterSwapIDs = try XCTUnwrap(store.activeDraft?.exercises.map(\.exerciseId))
        XCTAssertFalse(afterSwapIDs.contains("t-bar-row"), "T-Bar Row must be swapped immediately")
        XCTAssertTrue(afterSwapIDs.contains("lat-pulldown"))
        let swappedLog = try XCTUnwrap(store.activeDraft?.exercises.first)
        XCTAssertEqual(store.activeDraft?.injurySwapOriginByLogID[swappedLog.id], "t-bar-row")
        XCTAssertEqual(store.lastInjuryAdaptationNotice?.swappedPairs.first?.fromExerciseId, "t-bar-row")

        // Marking healed before starting restores T-Bar Row cleanly
        store.markInjuryHealed()
        XCTAssertEqual(store.activeDraft?.exercises.first?.exerciseId, "t-bar-row")
        XCTAssertTrue(store.activeDraft?.injurySwapOriginByLogID.isEmpty == true)

        // Started exercise preserves completed sets and is flagged instead of wiped
        store.updateActiveDraft { d in
            d.exercises[0].sets[0].completed = true
        }
        store.updateInjuryProfile(lowerBack)
        XCTAssertEqual(store.activeDraft?.exercises.first?.exerciseId, "t-bar-row")
        XCTAssertEqual(store.activeDraft?.exercises.first?.sets.first?.completed, true)
        XCTAssertFalse(store.lastInjuryAdaptationNotice?.flaggedStartedNames.isEmpty ?? true)

        // Starting a custom routine while injury is active adapts at start without mutating saved routine
        store.startRoutine(routine)
        XCTAssertFalse(store.activeDraft?.exercises.map(\.exerciseId).contains("t-bar-row") ?? true)
        XCTAssertEqual(routine.ids, ["t-bar-row", "lat-pulldown"])
    }
}
