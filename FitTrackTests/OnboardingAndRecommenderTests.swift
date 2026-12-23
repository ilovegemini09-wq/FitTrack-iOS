import XCTest
@testable import FitTrack

private actor OnboardingMockHealthKitClient: HealthKitClientProtocol {
    var available: Bool
    var status: HealthKitAuthRequestStatus
    var payload: HealthKitSyncPayload

    init(
        available: Bool = true,
        status: HealthKitAuthRequestStatus = .shouldRequest,
        payload: HealthKitSyncPayload = HealthKitSyncPayload()
    ) {
        self.available = available
        self.status = status
        self.payload = payload
    }

    func isHealthDataAvailable() async -> Bool { available }
    func authorizationRequestStatus() async -> HealthKitAuthRequestStatus { status }
    func requestReadAuthorization() async throws {}
    func fetchSyncPayload(workouts: [WorkoutSession], now: Date) async -> HealthKitSyncPayload { payload }
    func fetchWorkoutMetrics(for session: WorkoutSession) async -> WorkoutHealthMetrics? { nil }
    func fetchDailyHistory(daysBack: Int, now: Date) async -> [HealthKitDailySnapshot] { [] }
}

final class OnboardingAndRecommenderTests: XCTestCase {
    private func makeIsolatedEnv() throws -> (persistence: LocalPersistence, dir: URL, suiteName: String) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack_onboarding_tests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suiteName = "fittrack.tests.\(UUID().uuidString)"
        let persistence = LocalPersistence(baseDirectory: dir, userDefaultsSuiteName: suiteName)
        return (persistence, dir, suiteName)
    }

    private func cleanupIsolatedEnv(dir: URL, suiteName: String) {
        try? FileManager.default.removeItem(at: dir)
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }

    func testOnboardingModelsCodableRoundTripAndResilientDecoding() throws {
        let dob = Calendar(identifier: .gregorian).date(from: DateComponents(year: 1998, month: 4, day: 20))
        let input = OnboardingSurveyInput(
            language: .vietnamese,
            units: UnitPreferences(weight: .lbs, distance: .miles, length: .in),
            gender: .female,
            primaryGoal: .glutesAndToning,
            focusAreas: [.lowerAndGlutes, .coreAndConditioning],
            focusMuscles: [.glutes, .hamstrings],
            experienceLevel: .intermediate,
            daysPerWeek: 4,
            minutesPerSession: 50,
            equipment: .homeDumbbells,
            ageYears: 28,
            dateOfBirth: dob,
            heightCm: 164.0,
            currentWeightKg: 56.5,
            targetWeightKg: 54.0,
            activityLevel: .moderatelyActive
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(input)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(OnboardingSurveyInput.self, from: data)
        XCTAssertEqual(decoded, input)

        // Resilient decoding of unknown enum raw values
        let unknownEnvData = Data("\"alien_gym\"".utf8)
        XCTAssertEqual(try JSONDecoder().decode(TrainingEnvironment.self, from: unknownEnvData), .fullGym)

        let unknownFocusData = Data("\"neck_only\"".utf8)
        XCTAssertEqual(try JSONDecoder().decode(OnboardingFocusArea.self, from: unknownFocusData), .fullBody)

        // Day and duration clamping
        let clamped = OnboardingSurveyInput(daysPerWeek: 12, minutesPerSession: 5)
        XCTAssertEqual(clamped.daysPerWeek, 7)
        XCTAssertEqual(clamped.minutesPerSession, 15)
    }

    func testProgramRecommenderAcrossGoalsLevelsSchedulesAndEquipment() {
        // 1. Full gym + muscle + beginner + 3d -> Full Body Foundations
        let beginnerFullGym = ProgramRecommender.recommend(
            for: OnboardingSurveyInput(
                primaryGoal: .muscleBuilding,
                focusAreas: [.fullBody],
                experienceLevel: .beginner,
                daysPerWeek: 3,
                minutesPerSession: 50,
                equipment: .fullGym
            )
        )
        XCTAssertEqual(beginnerFullGym.topProgram.id, "program-full-body-foundations-3d")
        XCTAssertEqual(beginnerFullGym.rankedBreakdown.count, 8)
        XCTAssertEqual(beginnerFullGym.alternatePrograms.count, 2)
        XCTAssertEqual(Set([beginnerFullGym.topProgram.id] + beginnerFullGym.alternatePrograms.map(\.id)).count, 3)

        // 2. Full gym + muscle + intermediate + 4d -> Upper / Lower Hypertrophy
        let intermediate4d = ProgramRecommender.recommend(
            for: OnboardingSurveyInput(
                primaryGoal: .muscleBuilding,
                focusAreas: [.upperBody, .lowerAndGlutes],
                experienceLevel: .intermediate,
                daysPerWeek: 4,
                minutesPerSession: 55,
                equipment: .fullGym
            )
        )
        XCTAssertEqual(intermediate4d.topProgram.id, "program-ul-hypertrophy-4d")

        // 3. Full gym + muscle + intermediate + 6d -> Push / Pull / Legs
        let intermediate6d = ProgramRecommender.recommend(
            for: OnboardingSurveyInput(
                primaryGoal: .muscleBuilding,
                focusAreas: [.upperBody, .armsAndShoulders],
                experienceLevel: .intermediate,
                daysPerWeek: 6,
                minutesPerSession: 60,
                equipment: .fullGym
            )
        )
        XCTAssertEqual(intermediate6d.topProgram.id, "program-ppl-3d6d")
        XCTAssertEqual(intermediate6d.recommendedWeeklyWorkouts, 6)

        // 4. Full gym + glutes & toning + 4d -> Glute & Lower Focus
        let gluteFocus = ProgramRecommender.recommend(
            for: OnboardingSurveyInput(
                gender: .female,
                primaryGoal: .glutesAndToning,
                focusAreas: [.lowerAndGlutes],
                experienceLevel: .allLevels,
                daysPerWeek: 4,
                minutesPerSession: 50,
                equipment: .fullGym
            )
        )
        XCTAssertEqual(gluteFocus.topProgram.id, "program-glute-lower-toning-4d")

        // 5. Full gym + fat loss + 4d 50m -> Strength + Zone 2 Conditioning
        let zone2FatLoss = ProgramRecommender.recommend(
            for: OnboardingSurveyInput(
                primaryGoal: .fatLossRecomp,
                focusAreas: [.coreAndConditioning],
                experienceLevel: .allLevels,
                daysPerWeek: 4,
                minutesPerSession: 50,
                equipment: .fullGym
            )
        )
        XCTAssertEqual(zone2FatLoss.topProgram.id, "program-strength-zone2-4d")

        // 6. Full gym + fat loss + 3d 40m -> Metabolic Full Body
        let metabolic3d = ProgramRecommender.recommend(
            for: OnboardingSurveyInput(
                primaryGoal: .fatLossRecomp,
                focusAreas: [.coreAndConditioning],
                experienceLevel: .allLevels,
                daysPerWeek: 3,
                minutesPerSession: 40,
                equipment: .fullGym
            )
        )
        XCTAssertEqual(metabolic3d.topProgram.id, "program-metabolic-fullbody-3d")

        // 7. Home dumbbells + muscle + 4d -> Home Dumbbell Upper / Lower
        let homeDumbbells = ProgramRecommender.recommend(
            for: OnboardingSurveyInput(
                primaryGoal: .muscleBuilding,
                focusAreas: [.fullBody, .armsAndShoulders],
                experienceLevel: .intermediate,
                daysPerWeek: 4,
                minutesPerSession: 45,
                equipment: .homeDumbbells
            )
        )
        XCTAssertEqual(homeDumbbells.topProgram.id, "program-home-dumbbell-ul-4d")
        XCTAssertTrue(homeDumbbells.rankedBreakdown[0].isEquipmentCompatible)

        // 8. Bodyweight only -> Bodyweight Calisthenics & Core across goals
        for goal in ProgramGoal.allCases {
            let bwResult = ProgramRecommender.recommend(
                for: OnboardingSurveyInput(
                    gender: .female,
                    primaryGoal: goal,
                    focusAreas: [.lowerAndGlutes, .coreAndConditioning],
                    experienceLevel: .beginner,
                    daysPerWeek: 4,
                    minutesPerSession: 40,
                    equipment: .bodyweightOnly
                )
            )
            XCTAssertEqual(bwResult.topProgram.id, "program-bodyweight-calisthenics-3d")
            XCTAssertEqual(bwResult.rankedBreakdown.count, 8, "Recommender must never hide catalog options")
        }
    }

    func testGenderTieBreakerNeverOverridesGoalOrHidesPrograms() {
        let maleGluteGoal = ProgramRecommender.recommend(
            for: OnboardingSurveyInput(
                gender: .male,
                primaryGoal: .glutesAndToning,
                focusAreas: [.lowerAndGlutes],
                experienceLevel: .allLevels,
                daysPerWeek: 4,
                minutesPerSession: 50,
                equipment: .fullGym
            )
        )
        XCTAssertEqual(maleGluteGoal.topProgram.id, "program-glute-lower-toning-4d")
        XCTAssertEqual(maleGluteGoal.rankedBreakdown.count, 8)
    }

    func testProgramRecommenderCalorieEngineIntegration() {
        let referenceDate = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 12))!
        let dob = Calendar(identifier: .gregorian).date(from: DateComponents(year: 1996, month: 12, day: 12))!

        let maleInput = OnboardingSurveyInput(
            gender: .male,
            ageYears: nil,
            dateOfBirth: dob,
            heightCm: 180,
            currentWeightKg: 80,
            activityLevel: .moderatelyActive
        )
        let maleResult = ProgramRecommender.recommend(for: maleInput, asOf: referenceDate)
        let expectedMaleBiometrics = BiometricProfileInput(
            gender: .male,
            ageYears: 30,
            heightCm: 180,
            weightKg: 80,
            activityLevel: .moderatelyActive
        )
        XCTAssertEqual(maleResult.estimatedBMR, CalorieEngine.computeBMR(biometrics: expectedMaleBiometrics))
        XCTAssertEqual(maleResult.estimatedTDEE, CalorieEngine.computeTDEE(biometrics: expectedMaleBiometrics))
        XCTAssertEqual(maleResult.estimatedBMR, 1780)

        // Omitted optional biometrics still yield safe defaults
        let sparseResult = ProgramRecommender.recommend(for: OnboardingSurveyInput(), asOf: referenceDate)
        XCTAssertGreaterThanOrEqual(sparseResult.estimatedBMR, 800)
        XCTAssertGreaterThanOrEqual(sparseResult.estimatedTDEE, sparseResult.estimatedBMR)
    }

    @MainActor
    func testUpgradeMigrationPreservesExistingUsersAndDetectsFreshInstalls() throws {
        // Case A: Existing user with saved AppData on disk -> automatically marked onboardingCompleted = true
        let existingEnv = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: existingEnv.dir, suiteName: existingEnv.suiteName) }

        var existingData = SeedData.createEmptyAppData()
        existingData.workouts = [
            WorkoutSession(
                id: "wk_legacy_1",
                title: "Legacy Bench Day",
                date: "2026-12-01",
                startedAt: "2026-12-01T10:00:00Z",
                durationSec: 2400,
                exercises: []
            )
        ]
        existingEnv.persistence.saveAppData(existingData)
        XCTAssertFalse(existingEnv.persistence.loadOnboardingCompleted())

        let upgradedStore = DataStore(
            persistence: existingEnv.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        XCTAssertTrue(upgradedStore.onboardingCompleted)
        XCTAssertFalse(upgradedStore.needsOnboarding)
        XCTAssertTrue(existingEnv.persistence.loadOnboardingCompleted())
        XCTAssertEqual(upgradedStore.appData.workouts.count, 1)

        // Case B: Brand-new install -> onboardingCompleted stays false across relaunches until completed
        let freshEnv = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: freshEnv.dir, suiteName: freshEnv.suiteName) }

        let freshStore = DataStore(
            persistence: freshEnv.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        XCTAssertFalse(freshStore.onboardingCompleted)
        XCTAssertTrue(freshStore.needsOnboarding)
        XCTAssertTrue(freshStore.appData.workouts.isEmpty)
        XCTAssertNil(freshEnv.persistence.loadAppData(), "Fresh install should not persist empty AppData before onboarding completes")

        // Relaunch before completing onboarding still requires onboarding
        let relaunchedStore = DataStore(
            persistence: freshEnv.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        XCTAssertFalse(relaunchedStore.onboardingCompleted)
        XCTAssertTrue(relaunchedStore.needsOnboarding)
    }

    @MainActor
    func testApplyOnboardingSurveyFreshStartAndDemoMode() throws {
        let env = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: env.dir, suiteName: env.suiteName) }

        let store = DataStore(
            persistence: env.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        XCTAssertTrue(store.needsOnboarding)

        let survey = OnboardingSurveyInput(
            language: .vietnamese,
            units: UnitPreferences(weight: .lbs, distance: .miles, length: .in),
            gender: .female,
            primaryGoal: .glutesAndToning,
            focusAreas: [.lowerAndGlutes],
            focusMuscles: [.glutes],
            experienceLevel: .allLevels,
            daysPerWeek: 4,
            minutesPerSession: 50,
            equipment: .fullGym,
            ageYears: 27,
            heightCm: 163,
            currentWeightKg: 55.0,
            targetWeightKg: 53.0,
            activityLevel: .moderatelyActive
        )

        let referenceDate = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 12))!
        let result = store.applyOnboardingSurvey(
            survey,
            mode: .freshStart,
            importProgramRoutines: true,
            referenceDate: referenceDate
        )

        XCTAssertEqual(result.topProgram.id, "program-glute-lower-toning-4d")
        XCTAssertTrue(store.onboardingCompleted)
        XCTAssertFalse(store.needsOnboarding)
        XCTAssertEqual(store.lastOnboardingSurvey, survey)
        XCTAssertEqual(env.persistence.loadOnboardingSurvey(), survey)
        XCTAssertEqual(store.appLanguage, .vietnamese)
        XCTAssertEqual(store.unitPreferences.weight, .lbs)
        XCTAssertEqual(store.userProfile.gender, .female)
        XCTAssertEqual(store.userProfile.manualAgeYears, 27)
        XCTAssertEqual(store.userProfile.heightCm, 163)
        XCTAssertEqual(store.userProfile.currentWeightKg, 55.0)
        XCTAssertTrue(store.userProfile.overrides.genderOverridden)
        XCTAssertTrue(store.userProfile.overrides.heightOverridden)
        XCTAssertTrue(store.userProfile.overrides.weightOverridden)
        XCTAssertEqual(store.appData.goals.weeklyWorkouts, 4)
        XCTAssertEqual(store.appData.goals.startBodyweightKg, 55.0)
        XCTAssertEqual(store.appData.goals.targetBodyweightKg, 53.0)
        XCTAssertEqual(store.appData.bodyweight.count, 1)
        XCTAssertEqual(store.appData.bodyweight.first?.weightKg, 55.0)
        XCTAssertTrue(store.appData.workouts.isEmpty)
        XCTAssertEqual(store.activeProgramState?.programId, "program-glute-lower-toning-4d")
        XCTAssertTrue(store.isProgramImported(result.topProgram))

        // Demo mode populates sample history and marks onboarding completed
        let demoEnv = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: demoEnv.dir, suiteName: demoEnv.suiteName) }
        let demoStore = DataStore(
            persistence: demoEnv.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        demoStore.loadDemoModeForOnboarding(language: .english, referenceDate: referenceDate)
        XCTAssertTrue(demoStore.onboardingCompleted)
        XCTAssertFalse(demoStore.appData.workouts.isEmpty)
    }

    @MainActor
    func testRemoteSyncMarksReturningCloudUsersOnboarded() throws {
        let env = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: env.dir, suiteName: env.suiteName) }

        let store = DataStore(
            persistence: env.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        XCTAssertFalse(store.onboardingCompleted)

        let remoteSample = SeedData.generateSampleData()
        let json = try AppDataValidator.serializeCompactJSON(remoteSample)
        store.applyRemoteAppData(json)

        XCTAssertTrue(store.onboardingCompleted)
        XCTAssertTrue(env.persistence.loadOnboardingCompleted())
    }

    func testOnboardingAndRecommenderENAndVILocalizations() {
        let en = Locale(identifier: "en")
        let vi = Locale(identifier: "vi")

        let intentionalVIENLoanwords: Set<TrainingEnvironment> = [.fullGym]
        for env in TrainingEnvironment.allCases {
            if !intentionalVIENLoanwords.contains(env) {
                XCTAssertNotEqual(env.localizedTitle(locale: en), env.localizedTitle(locale: vi), "Missing VI title for \(env.rawValue)")
            } else {
                XCTAssertFalse(env.localizedTitle(locale: vi).isEmpty, "Empty VI title for \(env.rawValue)")
            }
            XCTAssertNotEqual(env.localizedSubtitle(locale: en), env.localizedSubtitle(locale: vi), "Missing VI subtitle for \(env.rawValue)")
        }

        for area in OnboardingFocusArea.allCases {
            XCTAssertNotEqual(area.localizedTitle(locale: en), area.localizedTitle(locale: vi), "Missing VI title for \(area.rawValue)")
            XCTAssertNotEqual(area.localizedSubtitle(locale: en), area.localizedSubtitle(locale: vi), "Missing VI subtitle for \(area.rawValue)")
        }

        let reasons: [RecommendationReason] = [
            .equipmentMatch(.homeDumbbells),
            .goalMatch(.muscleBuilding),
            .scheduleMatch(daysPerWeek: 4),
            .sessionLengthMatch(minutes: 45),
            .levelMatch(.intermediate),
            .focusMuscleMatch,
        ]
        for reason in reasons {
            let enText = reason.localizedText(locale: en)
            let viText = reason.localizedText(locale: vi)
            XCTAssertFalse(enText.isEmpty)
            XCTAssertFalse(viText.isEmpty)
            XCTAssertNotEqual(enText, viText, "Missing VI translation for reason \(reason.id)")
            XCTAssertFalse(viText.contains("%@"), "Unexpanded format specifier in \(viText)")
            XCTAssertFalse(viText.contains("%lld"), "Unexpanded format specifier in \(viText)")
        }
    }

    func testOnboardingPresentationHelperAdaptiveOrderingAndDefaults() {
        let femaleGoals = OnboardingPresentationHelper.orderedGoals(for: .female)
        XCTAssertEqual(femaleGoals.first, .glutesAndToning)
        XCTAssertEqual(Set(femaleGoals), Set(ProgramGoal.allCases))

        let maleGoals = OnboardingPresentationHelper.orderedGoals(for: .male)
        XCTAssertEqual(maleGoals.first, .muscleBuilding)
        XCTAssertEqual(Set(maleGoals), Set(ProgramGoal.allCases))

        XCTAssertEqual(Set(OnboardingPresentationHelper.orderedGoals(for: .other)), Set(ProgramGoal.allCases))
        XCTAssertEqual(Set(OnboardingPresentationHelper.orderedGoals(for: .notSpecified)), Set(ProgramGoal.allCases))

        XCTAssertEqual(OnboardingPresentationHelper.orderedFocusMuscles(for: .female).first, .glutes)
        XCTAssertEqual(OnboardingPresentationHelper.orderedFocusMuscles(for: .male).first, .chest)

        let bulkDefaults = OnboardingPresentationHelper.defaultBiometrics(for: .male, goal: .muscleBuilding)
        XCTAssertGreaterThan(bulkDefaults.targetWeightKg, bulkDefaults.currentWeightKg)

        let cutDefaults = OnboardingPresentationHelper.defaultBiometrics(for: .female, goal: .fatLossRecomp)
        XCTAssertLessThan(cutDefaults.targetWeightKg, cutDefaults.currentWeightKg)
    }

    @MainActor
    func testOnboardingViewModelEndToEndAndWidgetSnapshot() throws {
        let env = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: env.dir, suiteName: env.suiteName) }

        let store = DataStore(
            persistence: env.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        XCTAssertTrue(store.needsOnboarding)

        let vm = OnboardingViewModel(initialLanguage: .english, initialUnits: .default)
        XCTAssertEqual(vm.step, .welcome)
        vm.language = .vietnamese
        vm.unitSystem = .imperial

        vm.goNext()
        XCTAssertEqual(vm.step, .gender)
        vm.selectGender(.female)
        XCTAssertEqual(vm.primaryGoal, .glutesAndToning)

        vm.goNext()
        XCTAssertEqual(vm.step, .goalAndFocus)
        vm.toggleFocusMuscle(.glutes)
        vm.toggleFocusMuscle(.hamstrings)

        vm.goNext()
        XCTAssertEqual(vm.step, .trainingProfile)
        vm.selectExperienceTier(.experienced)
        vm.scheduleOption = .fourDays
        vm.durationOption = .oneHour
        vm.equipment = .fullGym

        vm.goNext()
        XCTAssertEqual(vm.step, .injuries)

        vm.goNext()
        XCTAssertEqual(vm.step, .biometrics)
        vm.ageYears = 26
        vm.heightCm = 165
        vm.currentWeightKg = 57.0
        vm.targetWeightKg = 55.0
        vm.didEditBiometrics = true

        vm.goNext()
        XCTAssertEqual(vm.step, .buildingPlan)

        let rec = vm.prepareRecommendation()
        XCTAssertEqual(rec.topProgram.id, "program-glute-lower-toning-4d")
        XCTAssertFalse(rec.alternatePrograms.isEmpty)

        vm.goNext()
        XCTAssertEqual(vm.step, .planReveal)

        // Switch to an alternate program on Step 7 and commit
        let alternate = try XCTUnwrap(rec.alternatePrograms.first)
        vm.selectProgram(alternate)
        XCTAssertEqual(vm.selectedProgram?.id, alternate.id)

        vm.commitSelectedPlan(to: store)

        XCTAssertTrue(store.onboardingCompleted)
        XCTAssertFalse(store.needsOnboarding)
        XCTAssertEqual(store.appLanguage, .vietnamese)
        XCTAssertEqual(store.unitPreferences.weight, .lbs)
        XCTAssertEqual(store.userProfile.gender, .female)
        XCTAssertEqual(store.userProfile.manualAgeYears, 26)
        XCTAssertEqual(store.userProfile.heightCm, 165)
        XCTAssertEqual(store.userProfile.currentWeightKg, 57.0)
        XCTAssertEqual(store.appData.bodyweight.count, 1)
        XCTAssertEqual(store.activeProgramState?.programId, alternate.id)
        XCTAssertTrue(store.isProgramImported(alternate))

        let snapshot = store.makeWidgetSnapshot()
        XCTAssertEqual(snapshot.upNextProgramId, alternate.id)
        XCTAssertEqual(snapshot.languageCode, "vi")

        // Verify skip biometrics path clears optional biometric measurements cleanly
        let skippedVM = OnboardingViewModel()
        skippedVM.selectGender(.male)
        skippedVM.step = .biometrics
        skippedVM.skipBiometricsAndBuildPlan()
        XCTAssertEqual(skippedVM.step, .buildingPlan)
        let skippedInput = skippedVM.buildSurveyInput()
        XCTAssertNil(skippedInput.ageYears)
        XCTAssertNil(skippedInput.heightCm)
        XCTAssertNil(skippedInput.currentWeightKg)
    }

    @MainActor
    func testAppleHealthOnboardingSyncPreservesExplicitStep2Gender() async throws {
        let env = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: env.dir, suiteName: env.suiteName) }

        let dob = Calendar(identifier: .gregorian).date(from: DateComponents(year: 1995, month: 6, day: 15))!
        let mockHK = OnboardingMockHealthKitClient(
            available: true,
            status: .shouldRequest,
            payload: HealthKitSyncPayload(
                todaySnapshot: HealthKitDailySnapshot(steps: 4500),
                bodyMeasurements: HealthKitBodyMeasurements(
                    weightKg: 74.2,
                    heightCm: 178.0,
                    dateOfBirth: dob,
                    gender: .male
                ),
                hasReadableData: true
            )
        )
        let store = DataStore(
            persistence: env.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog(),
            healthKit: HealthKitManager(client: mockHK)
        )

        // Explicit Step 2 choice (.female) must NOT be overwritten by HealthKit (.male)
        let vm = OnboardingViewModel()
        vm.selectGender(.female)
        await vm.syncAppleHealth(using: store)

        XCTAssertEqual(vm.healthSyncState, .synced)
        XCTAssertEqual(vm.gender, .female)
        XCTAssertEqual(store.userProfile.gender, .female)
        XCTAssertTrue(store.userProfile.overrides.genderOverridden)
        XCTAssertTrue(vm.useDateOfBirth)
        XCTAssertEqual(vm.dateOfBirth, dob)
        XCTAssertEqual(vm.heightCm, 178.0)
        XCTAssertEqual(vm.currentWeightKg, 74.2)

        // When Step 2 choice is .notSpecified ("Prefer not to say"), HealthKit may fill biological sex
        let env2 = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: env2.dir, suiteName: env2.suiteName) }
        let store2 = DataStore(
            persistence: env2.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog(),
            healthKit: HealthKitManager(client: mockHK)
        )
        let vm2 = OnboardingViewModel()
        vm2.selectGender(.notSpecified)
        await vm2.syncAppleHealth(using: store2)
        XCTAssertEqual(vm2.gender, .male)
    }

    @MainActor
    func testReturningUserJSONRestoreCompletesOnboarding() throws {
        let env = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: env.dir, suiteName: env.suiteName) }

        let store = DataStore(
            persistence: env.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        XCTAssertTrue(store.needsOnboarding)

        let backupJSON = try AppDataValidator.serializeBackupJSON(SeedData.generateSampleData())
        let parsed: AppData
        switch AppDataValidator.validateAndParse(backupJSON) {
        case .success(let appData):
            parsed = appData
        case .failure(let error):
            XCTFail("Expected valid backup JSON, got error: \(error)")
            return
        }

        store.importAppData(parsed)
        store.markOnboardingCompleted()

        XCTAssertTrue(store.onboardingCompleted)
        XCTAssertFalse(store.needsOnboarding)
        XCTAssertFalse(store.appData.workouts.isEmpty)
        XCTAssertTrue(env.persistence.loadOnboardingCompleted())
    }

    func testOnboardingPhase2ENAndVILocalizations() {
        let en = Locale(identifier: "en")
        let vi = Locale(identifier: "vi")

        for sys in OnboardingUnitSystem.allCases {
            XCTAssertNotEqual(sys.localizedTitle(locale: en), sys.localizedTitle(locale: vi))
        }
        for tier in OnboardingExperienceTier.allCases {
            XCTAssertNotEqual(tier.localizedTitle(locale: en), tier.localizedTitle(locale: vi))
            XCTAssertNotEqual(tier.localizedSubtitle(locale: en), tier.localizedSubtitle(locale: vi))
        }
        for sched in OnboardingScheduleOption.allCases {
            XCTAssertNotEqual(sched.localizedTitle(locale: en), sched.localizedTitle(locale: vi))
        }
        for dur in OnboardingDurationOption.allCases {
            XCTAssertNotEqual(dur.localizedTitle(locale: en), dur.localizedTitle(locale: vi))
            XCTAssertNotEqual(dur.shortPillLabel(locale: en), dur.shortPillLabel(locale: vi))
            XCTAssertNotEqual(dur.localizedSummary(includeMobility: true, locale: en), dur.localizedSummary(includeMobility: true, locale: vi))
            XCTAssertNotEqual(dur.localizedSummary(includeMobility: false, locale: en), dur.localizedSummary(includeMobility: false, locale: vi))
        }
        XCTAssertEqual(OnboardingDurationOption.from(minutes: 30), .quick)
        XCTAssertEqual(OnboardingDurationOption.from(minutes: 40), .focused)
        XCTAssertEqual(OnboardingDurationOption.from(minutes: 50), .focused)
        XCTAssertEqual(OnboardingDurationOption.from(minutes: 60), .oneHour)
        XCTAssertEqual(OnboardingDurationOption.from(minutes: 90), .fullVolume)
        XCTAssertEqual(OnboardingDurationOption.from(minutes: 120), .extended)
        for gender in BiologicalSexOption.allCases {
            XCTAssertNotEqual(
                OnboardingPresentationHelper.genderOptionTitle(for: gender, locale: en),
                OnboardingPresentationHelper.genderOptionTitle(for: gender, locale: vi)
            )
            XCTAssertNotEqual(
                OnboardingPresentationHelper.genderOptionSubtitle(for: gender, locale: en),
                OnboardingPresentationHelper.genderOptionSubtitle(for: gender, locale: vi)
            )
            for goal in ProgramGoal.allCases {
                XCTAssertNotEqual(
                    OnboardingPresentationHelper.goalSubtitle(for: goal, gender: gender, locale: en),
                    OnboardingPresentationHelper.goalSubtitle(for: goal, gender: gender, locale: vi)
                )
            }
        }
    }

    @MainActor
    func testRetakeSurveyPreservesWorkoutsCustomExercisesMeasurementsAndHistory() throws {
        let env = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: env.dir, suiteName: env.suiteName) }

        var existingData = SeedData.createEmptyAppData()
        existingData.workouts = [
            WorkoutSession(
                id: "wk_hist_1",
                title: "Heavy Bench",
                date: "2026-12-01",
                startedAt: "2026-12-01T17:00:00Z",
                durationSec: 3200,
                exercises: [
                    WorkoutExerciseLog(
                        id: "we_1",
                        exerciseId: "bench-press-barbell",
                        sets: [WorkoutSet(id: "s1", weightKg: 90, reps: 5, completed: true)]
                    )
                ]
            )
        ]
        existingData.measurements = [
            MeasurementEntry(id: "meas_1", date: "2026-12-01", chestCm: 102, waistCm: 80)
        ]
        existingData.exercises.append(
            ExerciseDefinition(
                id: "custom-belt-squat",
                name: "Belt Squat",
                muscleGroup: .quadriceps,
                equipment: "Machine",
                kind: .strength,
                isCustom: true
            )
        )
        existingData.bodyweight = [
            BodyweightEntry(id: "bw_2", date: "2026-12-10", weightKg: 75.5),
            BodyweightEntry(id: "bw_1", date: "2026-12-01", weightKg: 78.0),
        ]
        existingData.goals = UserGoals(
            weeklyWorkouts: 3,
            weeklyVolumeKg: 15000,
            targetBodyweightKg: 74.0,
            startBodyweightKg: 78.0
        )
        env.persistence.saveAppData(existingData)

        let store = DataStore(
            persistence: env.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        XCTAssertTrue(store.onboardingCompleted)

        let customRoutine = RoutineTemplate(
            id: "routine-my-custom",
            title: "My Custom Split",
            subtitle: "Belt Squat, Bench",
            ids: ["custom-belt-squat", "bench-press-barbell"]
        )
        store.saveRoutine(customRoutine)

        // Retake #1 with unchanged currentWeightKg (75.5) -> no duplicate/new bodyweight entry
        let retakeInputUnchanged = OnboardingSurveyInput(
            language: .english,
            units: .default,
            gender: .male,
            primaryGoal: .muscleBuilding,
            focusAreas: [.upperBody],
            focusMuscles: [.chest, .lats],
            experienceLevel: .intermediate,
            daysPerWeek: 4,
            minutesPerSession: 45,
            equipment: .homeDumbbells,
            ageYears: 29,
            heightCm: 178,
            currentWeightKg: 75.5,
            targetWeightKg: 79.0,
            activityLevel: .veryActive
        )
        let refDate = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 13))!
        let rec1 = store.applyOnboardingSurvey(
            retakeInputUnchanged,
            mode: .retake,
            importProgramRoutines: true,
            referenceDate: refDate
        )

        XCTAssertEqual(rec1.topProgram.id, "program-home-dumbbell-ul-4d")
        XCTAssertEqual(store.appData.workouts.count, 1)
        XCTAssertEqual(store.appData.workouts.first?.id, "wk_hist_1")
        XCTAssertEqual(store.appData.measurements.count, 1)
        XCTAssertEqual(store.appData.measurements.first?.id, "meas_1")
        XCTAssertTrue(store.appData.exercises.contains(where: { $0.id == "custom-belt-squat" }))
        XCTAssertTrue(store.routines.contains(where: { $0.id == "routine-my-custom" }))
        XCTAssertTrue(store.isProgramImported(rec1.topProgram))
        XCTAssertEqual(store.activeProgramState?.programId, rec1.topProgram.id)
        XCTAssertEqual(store.appData.goals.startBodyweightKg, 78.0)
        XCTAssertEqual(store.appData.goals.targetBodyweightKg, 79.0)
        XCTAssertEqual(store.appData.goals.weeklyWorkouts, 4)
        XCTAssertEqual(store.appData.bodyweight.count, 2)
        XCTAssertEqual(store.makeWidgetSnapshot(now: refDate).upNextProgramId, rec1.topProgram.id)

        // Retake #2 with a changed weight (74.8 kg) -> appends entry for 2026-12-13 without erasing prior entries
        var retakeInputChanged = retakeInputUnchanged
        retakeInputChanged.currentWeightKg = 74.8
        store.applyOnboardingSurvey(
            retakeInputChanged,
            mode: .retake,
            importProgramRoutines: true,
            referenceDate: refDate
        )
        XCTAssertEqual(store.appData.bodyweight.count, 3)
        XCTAssertEqual(store.appData.bodyweight.first?.date, "2026-12-13")
        XCTAssertEqual(store.appData.bodyweight.first?.weightKg, 74.8)
        XCTAssertEqual(store.appData.workouts.count, 1)
    }

    @MainActor
    func testRetakeViewModelPrefillsFromExistingStoreAndProtectsBiometrics() throws {
        let env = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: env.dir, suiteName: env.suiteName) }

        var existingData = SeedData.createEmptyAppData()
        existingData.goals = UserGoals(
            weeklyWorkouts: 4,
            weeklyVolumeKg: 20000,
            targetBodyweightKg: 62.0,
            startBodyweightKg: 65.0
        )
        existingData.bodyweight = [
            BodyweightEntry(id: "bw_1", date: "2026-12-12", weightKg: 64.0)
        ]
        env.persistence.saveAppData(existingData)

        let store = DataStore(
            persistence: env.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        store.appLanguage = .vietnamese
        store.updateUnitPreferences(UnitPreferences(weight: .lbs, distance: .miles, length: .in))
        store.updateUserProfile(
            UserProfile(
                gender: .female,
                manualAgeYears: 31,
                heightCm: 166.0,
                currentWeightKg: 64.0,
                activityLevel: .lightlyActive
            )
        )

        let vm = OnboardingViewModel(mode: .retake)
        XCTAssertEqual(vm.step, .gender)
        vm.goBack()
        XCTAssertEqual(vm.step, .gender, "Retake mode must not navigate back to .welcome")

        vm.prefill(from: store)
        XCTAssertEqual(vm.language, .vietnamese)
        XCTAssertEqual(vm.unitSystem, .imperial)
        XCTAssertEqual(vm.gender, .female)
        XCTAssertEqual(vm.ageYears, 31)
        XCTAssertEqual(vm.heightCm, 166.0)
        XCTAssertEqual(vm.currentWeightKg, 64.0)
        XCTAssertEqual(vm.targetWeightKg, 62.0)
        XCTAssertEqual(vm.activityLevel, .lightlyActive)
        XCTAssertTrue(vm.didEditBiometrics)

        // Switching gender/goal during retake must NOT clobber real prefilled biometrics
        vm.selectGender(.male)
        vm.selectGoal(.muscleBuilding)
        XCTAssertEqual(vm.ageYears, 31)
        XCTAssertEqual(vm.heightCm, 166.0)
        XCTAssertEqual(vm.currentWeightKg, 64.0)
        XCTAssertEqual(vm.targetWeightKg, 62.0)
    }

    @MainActor
    func testAlternateProgramSelectionAlignsWeeklyWorkoutsGoal() throws {
        let env = try makeIsolatedEnv()
        defer { cleanupIsolatedEnv(dir: env.dir, suiteName: env.suiteName) }

        let store = DataStore(
            persistence: env.persistence,
            syncService: FirebaseSyncService(),
            diagnostics: DiagnosticsLog()
        )
        let input = OnboardingSurveyInput(
            primaryGoal: .muscleBuilding,
            experienceLevel: .intermediate,
            daysPerWeek: 4,
            minutesPerSession: 55,
            equipment: .fullGym
        )
        let rec = ProgramRecommender.recommend(for: input)
        XCTAssertEqual(rec.topProgram.id, "program-ul-hypertrophy-4d")

        let alt3d = try XCTUnwrap(ProgramCatalog.program(id: "program-full-body-foundations-3d"))
        store.applyOnboardingSurvey(
            input,
            recommendation: rec,
            selectedProgram: alt3d,
            mode: .freshStart
        )

        XCTAssertEqual(store.activeProgramState?.programId, alt3d.id)
        XCTAssertEqual(store.appData.goals.weeklyWorkouts, 4)
        XCTAssertEqual(store.resolvedProgram(id: alt3d.id)?.days.count, 4)
    }

    func testPhase3RetakeENAndVILocalizations() {
        let en = Locale(identifier: "en")
        let vi = Locale(identifier: "vi")
        let keys = [
            "Retake Fitness Survey",
            "Find a fresh recommended plan without losing your history",
            "Find My Recommended Plan",
            "Take a quick survey to match your ideal split",
            "Update My Plan",
            "Your workout history, weigh-ins, and custom exercises stay untouched.",
            "Updated your recommended plan and goals.",
        ]
        for key in keys {
            let enVal = L10n.string(key, locale: en)
            let viVal = L10n.string(key, locale: vi)
            XCTAssertFalse(viVal.isEmpty, "Empty VI translation for \(key)")
            XCTAssertNotEqual(enVal, viVal, "Missing VI translation for \(key)")
        }
    }
}
