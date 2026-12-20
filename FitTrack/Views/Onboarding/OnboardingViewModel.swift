import Foundation
import Observation

// MARK: - Onboarding Presentation Enums & Value Types

public enum OnboardingStep: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case welcome = 0
    case gender = 1
    case goalAndFocus = 2
    case trainingProfile = 3
    case injuries = 4
    case biometrics = 5
    case buildingPlan = 6
    case planReveal = 7

    public var id: Int { rawValue }

    public var surveyStepIndex: Int? {
        switch self {
        case .gender: return 1
        case .goalAndFocus: return 2
        case .trainingProfile: return 3
        case .injuries: return 4
        case .biometrics: return 5
        case .welcome, .buildingPlan, .planReveal: return nil
        }
    }

    public var progressFraction: Double? {
        guard let idx = surveyStepIndex else { return nil }
        return Double(idx) / 5.0
    }
}

public enum OnboardingUnitSystem: String, CaseIterable, Identifiable, Hashable, Sendable {
    case metric
    case imperial

    public var id: String { rawValue }

    public var unitPreferences: UnitPreferences {
        switch self {
        case .metric:
            return UnitPreferences(weight: .kg, distance: .km, length: .cm)
        case .imperial:
            return UnitPreferences(weight: .lbs, distance: .miles, length: .in)
        }
    }

    public static func from(_ prefs: UnitPreferences) -> OnboardingUnitSystem {
        prefs.weight == .lbs ? .imperial : .metric
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .metric: return L10n.string("Metric (kg · cm)", locale: locale)
        case .imperial: return L10n.string("Imperial (lbs · ft)", locale: locale)
        }
    }
}

public enum OnboardingExperienceTier: String, CaseIterable, Identifiable, Hashable, Sendable {
    case beginner
    case intermediate
    case experienced

    public var id: String { rawValue }

    public var programLevel: ProgramLevel {
        switch self {
        case .beginner: return .beginner
        case .intermediate, .experienced: return .intermediate
        }
    }

    public var iconName: String {
        switch self {
        case .beginner: return "leaf.fill"
        case .intermediate: return "flame.fill"
        case .experienced: return "trophy.fill"
        }
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .beginner: return L10n.string("Beginner", locale: locale)
        case .intermediate: return L10n.string("Intermediate", locale: locale)
        case .experienced: return L10n.string("Experienced", locale: locale)
        }
    }

    public func localizedSubtitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .beginner:
            return L10n.string("New to lifting or returning after 6+ months", locale: locale)
        case .intermediate:
            return L10n.string("Training consistently for 6–24 months", locale: locale)
        case .experienced:
            return L10n.string("2+ years lifting, ready for higher volume", locale: locale)
        }
    }
}

public enum OnboardingScheduleOption: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case threeDays = 3
    case fourDays = 4
    case fivePlusDays = 6

    public var id: Int { rawValue }
    public var daysPerWeek: Int { rawValue }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .threeDays: return L10n.string("3 days", locale: locale)
        case .fourDays: return L10n.string("4 days", locale: locale)
        case .fivePlusDays: return L10n.string("5+ days", locale: locale)
        }
    }
}

public enum OnboardingDurationOption: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case quick = 30
    case focused = 45
    case oneHour = 60
    case fullVolume = 90
    case extended = 120

    public var id: Int { rawValue }
    public var minutesPerSession: Int { rawValue }

    public static func from(minutes: Int) -> OnboardingDurationOption {
        switch minutes {
        case ...35: return .quick
        case 36...52: return .focused
        case 53...74: return .oneHour
        case 75...104: return .fullVolume
        default: return .extended
        }
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .quick: return L10n.string("30 min", locale: locale)
        case .focused: return L10n.string("45 min", locale: locale)
        case .oneHour: return L10n.string("60 min", locale: locale)
        case .fullVolume: return L10n.string("90 min", locale: locale)
        case .extended: return L10n.string("120 min", locale: locale)
        }
    }

    public func shortPillLabel(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .quick: return L10n.string("30m", locale: locale)
        case .focused: return L10n.string("45m", locale: locale)
        case .oneHour: return L10n.string("60m", locale: locale)
        case .fullVolume: return L10n.string("90m", locale: locale)
        case .extended: return L10n.string("120m", locale: locale)
        }
    }

    public func localizedSummary(includeMobility: Bool, locale: Locale = AppLocalization.currentLocale) -> String {
        switch (self, includeMobility) {
        case (.quick, true): return L10n.string("3–4 lifts + quick mobility", locale: locale)
        case (.focused, true): return L10n.string("4 lifts + warm-up & stretch", locale: locale)
        case (.oneHour, true): return L10n.string("5 lifts + warm-up & stretch", locale: locale)
        case (.fullVolume, true): return L10n.string("7–8 lifts + full mobility", locale: locale)
        case (.extended, true): return L10n.string("8–10 lifts + extended mobility", locale: locale)
        case (.quick, false): return L10n.string("3–4 main lifts only", locale: locale)
        case (.focused, false): return L10n.string("4 main lifts only", locale: locale)
        case (.oneHour, false): return L10n.string("5 main lifts only", locale: locale)
        case (.fullVolume, false): return L10n.string("7–8 main lifts only", locale: locale)
        case (.extended, false): return L10n.string("8–10 main lifts only", locale: locale)
        }
    }
}

public struct OnboardingBiometricDefaults: Equatable, Sendable {
    public let ageYears: Int
    public let heightCm: Double
    public let currentWeightKg: Double
    public let targetWeightKg: Double

    public init(ageYears: Int, heightCm: Double, currentWeightKg: Double, targetWeightKg: Double) {
        self.ageYears = ageYears
        self.heightCm = heightCm
        self.currentWeightKg = currentWeightKg
        self.targetWeightKg = targetWeightKg
    }
}

public enum OnboardingHealthSyncState: Equatable, Sendable {
    case idle
    case syncing
    case synced
    case needsPermission
    case missingEntitlement
    case unavailable
    case failed(String)
}

// MARK: - Pure Adaptive Presentation Helpers

public enum OnboardingPresentationHelper: Sendable {
    public static func orderedGoals(for gender: BiologicalSexOption) -> [ProgramGoal] {
        switch gender {
        case .female:
            return [.glutesAndToning, .fatLossRecomp, .muscleBuilding]
        case .male, .other, .notSpecified:
            return [.muscleBuilding, .fatLossRecomp, .glutesAndToning]
        }
    }

    public static func goalSubtitle(
        for goal: ProgramGoal,
        gender: BiologicalSexOption,
        locale: Locale = AppLocalization.currentLocale
    ) -> String {
        switch (goal, gender) {
        case (.glutesAndToning, .female):
            return L10n.string("Shape glutes, legs, and sculpted upper-body posture", locale: locale)
        case (.glutesAndToning, _):
            return L10n.string("Higher glute & lower-body volume with balanced upper work", locale: locale)
        case (.muscleBuilding, .male):
            return L10n.string("Maximize lean mass and progressive compound strength", locale: locale)
        case (.muscleBuilding, _):
            return L10n.string("Build full-body muscle and progressive strength", locale: locale)
        case (.fatLossRecomp, _):
            return L10n.string("Burn fat and preserve lean muscle with smart conditioning", locale: locale)
        }
    }

    public static func orderedFocusMuscles(for gender: BiologicalSexOption) -> [MuscleGroup] {
        switch gender {
        case .female:
            return [.glutes, .hamstrings, .quadriceps, .abs, .upperBack, .middleDelts, .chest, .lats, .biceps, .triceps]
        case .male, .other, .notSpecified:
            return [.chest, .lats, .middleDelts, .biceps, .triceps, .quadriceps, .hamstrings, .glutes, .upperBack, .abs]
        }
    }

    public static func defaultBiometrics(
        for gender: BiologicalSexOption,
        goal: ProgramGoal
    ) -> OnboardingBiometricDefaults {
        let baseAge: Int
        let baseHeight: Double
        let baseWeight: Double

        switch gender {
        case .male:
            baseAge = 28
            baseHeight = 176.0
            baseWeight = 75.0
        case .female:
            baseAge = 27
            baseHeight = 163.0
            baseWeight = 58.0
        case .other, .notSpecified:
            baseAge = 28
            baseHeight = 170.0
            baseWeight = 68.0
        }

        let targetDelta: Double = switch goal {
        case .muscleBuilding: 3.0
        case .fatLossRecomp: -4.0
        case .glutesAndToning: -1.5
        }

        let targetWeight = UnitConverter.round1(max(35.0, baseWeight + targetDelta))
        return OnboardingBiometricDefaults(
            ageYears: baseAge,
            heightCm: baseHeight,
            currentWeightKg: baseWeight,
            targetWeightKg: targetWeight
        )
    }

    public static func genderOptionTitle(
        for gender: BiologicalSexOption,
        locale: Locale = AppLocalization.currentLocale
    ) -> String {
        switch gender {
        case .male: return L10n.string("Male", locale: locale)
        case .female: return L10n.string("Female", locale: locale)
        case .other: return L10n.string("Other", locale: locale)
        case .notSpecified: return L10n.string("Prefer not to say", locale: locale)
        }
    }

    public static func genderOptionSubtitle(
        for gender: BiologicalSexOption,
        locale: Locale = AppLocalization.currentLocale
    ) -> String {
        switch gender {
        case .male:
            return L10n.string("Tailors starting calorie targets and muscle focus suggestions", locale: locale)
        case .female:
            return L10n.string("Tailors starting calorie targets and glute/toning suggestions", locale: locale)
        case .other:
            return L10n.string("Uses balanced metabolic estimates and keeps all plans open", locale: locale)
        case .notSpecified:
            return L10n.string("Uses neutral defaults; you can update anytime in Profile", locale: locale)
        }
    }

    public static func genderIconName(for gender: BiologicalSexOption) -> String {
        switch gender {
        case .male: return "figure.strengthtraining.traditional"
        case .female: return "figure.pilates"
        case .other: return "figure.mixed.cardio"
        case .notSpecified: return "person.crop.circle"
        }
    }
}

// MARK: - Observable Onboarding ViewModel

public enum OnboardingFlowMode: String, Equatable, Hashable, Sendable {
    case firstLaunch
    case retake
}

@MainActor
@Observable
public final class OnboardingViewModel {
    public let flowMode: OnboardingFlowMode
    public var step: OnboardingStep = .welcome
    public var isMovingForward: Bool = true

    public var language: AppLanguage
    public var unitSystem: OnboardingUnitSystem

    public var gender: BiologicalSexOption = .notSpecified
    public var didExplicitlyPickGender: Bool = false

    public var primaryGoal: ProgramGoal = .muscleBuilding
    public var didExplicitlyPickGoal: Bool = false
    public var selectedFocusMuscles: Set<MuscleGroup> = []

    public var experienceTier: OnboardingExperienceTier = .beginner
    public var scheduleOption: OnboardingScheduleOption = .fourDays
    public var durationOption: OnboardingDurationOption = .oneHour
    public var includeWarmupAndCooldown: Bool = true
    public var equipment: TrainingEnvironment = .fullGym

    public var selectedInjuryAreas: Set<InjuryArea> = []
    public var selectedInjuryConditions: Set<String> = []
    public var injurySensitivityMode: InjurySensitivityMode = .avoidAggravating
    public var injuryRecoveryTimeline: InjuryRecoveryTimeline = .threeToFourWeeks

    public var useDateOfBirth: Bool = false
    public var ageYears: Int = 28
    public var dateOfBirth: Date
    public var heightCm: Double = 170.0
    public var currentWeightKg: Double = 68.0
    public var targetWeightKg: Double = 68.0
    public var activityLevel: ActivityLevel = .moderatelyActive

    public var didEditBiometrics: Bool = false
    public var skippedBiometrics: Bool = false
    public var healthSyncState: OnboardingHealthSyncState = .idle

    public var recommendation: RecommendationResult?
    public var selectedProgramID: String?

    public init(
        mode: OnboardingFlowMode = .firstLaunch,
        initialLanguage: AppLanguage = .system,
        initialUnits: UnitPreferences = .default
    ) {
        self.flowMode = mode
        self.step = (mode == .retake) ? .gender : .welcome
        self.language = initialLanguage
        self.unitSystem = OnboardingUnitSystem.from(initialUnits)
        let defaults = OnboardingPresentationHelper.defaultBiometrics(for: .notSpecified, goal: .muscleBuilding)
        self.ageYears = defaults.ageYears
        self.dateOfBirth = Calendar(identifier: .gregorian).date(byAdding: .year, value: -defaults.ageYears, to: Date()) ?? Date()
        self.heightCm = defaults.heightCm
        self.currentWeightKg = defaults.currentWeightKg
        self.targetWeightKg = defaults.targetWeightKg
    }

    public func prefill(from store: DataStore) {
        language = store.appLanguage
        unitSystem = OnboardingUnitSystem.from(store.unitPreferences)

        if let previous = store.lastOnboardingSurvey {
            primaryGoal = previous.primaryGoal
            didExplicitlyPickGoal = true
            selectedFocusMuscles = Set(previous.focusMuscles)
            equipment = previous.equipment
            experienceTier = (previous.experienceLevel == .beginner) ? .beginner : .intermediate
            if previous.daysPerWeek <= 3 {
                scheduleOption = .threeDays
            } else if previous.daysPerWeek == 4 {
                scheduleOption = .fourDays
            } else {
                scheduleOption = .fivePlusDays
            }
            durationOption = OnboardingDurationOption.from(minutes: previous.minutesPerSession)
            includeWarmupAndCooldown = previous.includeWarmupAndCooldown
            let activeInjury = store.injuryProfile.isActive ? store.injuryProfile : previous.injuryProfile
            selectedInjuryAreas = Set(activeInjury.activeAreas)
            selectedInjuryConditions = Set(activeInjury.selectedConditions)
            injurySensitivityMode = activeInjury.sensitivityMode
            injuryRecoveryTimeline = activeInjury.timeline
        } else if store.injuryProfile.isActive {
            selectedInjuryAreas = Set(store.injuryProfile.activeAreas)
            selectedInjuryConditions = Set(store.injuryProfile.selectedConditions)
            injurySensitivityMode = store.injuryProfile.sensitivityMode
            injuryRecoveryTimeline = store.injuryProfile.timeline
        }

        let profile = store.userProfile
        gender = profile.gender
        didExplicitlyPickGender = (profile.gender != .notSpecified)
        activityLevel = profile.activityLevel

        if store.lastOnboardingSurvey == nil && profile.gender != .notSpecified {
            primaryGoal = OnboardingPresentationHelper.orderedGoals(for: profile.gender).first ?? .muscleBuilding
        }

        var hasRealBiometrics = false
        if let dob = profile.dateOfBirth {
            dateOfBirth = dob
            useDateOfBirth = true
            ageYears = profile.effectiveAge() ?? ageYears
            hasRealBiometrics = true
        } else if let manualAge = profile.manualAgeYears {
            useDateOfBirth = false
            ageYears = max(14, min(90, manualAge))
            hasRealBiometrics = true
        }

        if let h = profile.heightCm, h.isFinite, h >= 100, h <= 240 {
            heightCm = h.rounded()
            hasRealBiometrics = true
        }

        let latestKg = profile.currentWeightKg ?? store.appData.bodyweight.sorted(by: { $0.date > $1.date }).first?.weightKg
        if let w = latestKg, w.isFinite, w >= 30, w <= 250 {
            currentWeightKg = UnitConverter.round1(w)
            hasRealBiometrics = true
        }

        let savedTargetKg = store.appData.goals.targetBodyweightKg
        if savedTargetKg.isFinite, savedTargetKg >= 30, savedTargetKg <= 250 {
            targetWeightKg = UnitConverter.round1(savedTargetKg)
        }

        didEditBiometrics = hasRealBiometrics
    }

    public var selectedProgram: WorkoutProgram? {
        guard let recommendation else { return nil }
        if let selectedProgramID {
            if recommendation.topProgram.id == selectedProgramID {
                return recommendation.topProgram
            }
            if let alt = recommendation.alternatePrograms.first(where: { $0.id == selectedProgramID }) {
                return alt
            }
        }
        return recommendation.topProgram
    }

    public func selectGender(_ next: BiologicalSexOption) {
        gender = next
        didExplicitlyPickGender = true
        if !didExplicitlyPickGoal {
            primaryGoal = OnboardingPresentationHelper.orderedGoals(for: next).first ?? .muscleBuilding
        }
        if !didEditBiometrics {
            applySmartBiometricDefaults()
        }
    }

    public func selectGoal(_ next: ProgramGoal) {
        primaryGoal = next
        didExplicitlyPickGoal = true
        if !didEditBiometrics {
            let defaults = OnboardingPresentationHelper.defaultBiometrics(for: gender, goal: next)
            targetWeightKg = defaults.targetWeightKg
        }
    }

    public func toggleFocusMuscle(_ muscle: MuscleGroup) {
        if selectedFocusMuscles.contains(muscle) {
            selectedFocusMuscles.remove(muscle)
        } else {
            selectedFocusMuscles.insert(muscle)
        }
    }

    public func selectExperienceTier(_ tier: OnboardingExperienceTier) {
        experienceTier = tier
    }

    public func applySmartBiometricDefaults() {
        let defaults = OnboardingPresentationHelper.defaultBiometrics(for: gender, goal: primaryGoal)
        ageYears = defaults.ageYears
        dateOfBirth = Calendar(identifier: .gregorian).date(byAdding: .year, value: -defaults.ageYears, to: Date()) ?? dateOfBirth
        heightCm = defaults.heightCm
        currentWeightKg = defaults.currentWeightKg
        targetWeightKg = defaults.targetWeightKg
    }

    public func toggleInjuryArea(_ area: InjuryArea) {
        if selectedInjuryAreas.contains(area) {
            selectedInjuryAreas.remove(area)
            for cond in area.conditionKeys {
                selectedInjuryConditions.remove(cond)
            }
        } else {
            selectedInjuryAreas.insert(area)
        }
    }

    public func toggleInjuryCondition(_ condition: String) {
        if selectedInjuryConditions.contains(condition) {
            selectedInjuryConditions.remove(condition)
        } else {
            selectedInjuryConditions.insert(condition)
        }
    }

    public func clearInjuries() {
        selectedInjuryAreas.removeAll()
        selectedInjuryConditions.removeAll()
    }

    public func goNext() {
        isMovingForward = true
        switch step {
        case .welcome:
            step = .gender
        case .gender:
            step = .goalAndFocus
        case .goalAndFocus:
            step = .trainingProfile
        case .trainingProfile:
            step = .injuries
        case .injuries:
            step = .biometrics
        case .biometrics:
            skippedBiometrics = false
            step = .buildingPlan
        case .buildingPlan:
            if recommendation == nil {
                _ = prepareRecommendation()
            }
            step = .planReveal
        case .planReveal:
            break
        }
    }

    public func goBack() {
        isMovingForward = false
        switch step {
        case .welcome:
            break
        case .gender:
            if flowMode == .firstLaunch {
                step = .welcome
            }
        case .goalAndFocus:
            step = .gender
        case .trainingProfile:
            step = .goalAndFocus
        case .injuries:
            step = .trainingProfile
        case .biometrics:
            step = .injuries
        case .buildingPlan:
            step = .biometrics
        case .planReveal:
            step = .biometrics
        }
    }

    public func skipBiometricsAndBuildPlan() {
        isMovingForward = true
        skippedBiometrics = true
        step = .buildingPlan
    }

    public func syncAppleHealth(using store: DataStore) async {
        healthSyncState = .syncing
        let result = await store.syncAppleHealthForOnboarding(explicitGender: gender)
        switch result {
        case .synced:
            let hk = store.healthKit.bodyMeasurements
            // Only adopt Apple Health gender when user chose "Prefer not to say" (.notSpecified).
            if gender == .notSpecified, let hkGender = hk.gender, hkGender != .notSpecified {
                gender = hkGender
            }
            if let dob = hk.dateOfBirth {
                dateOfBirth = dob
                useDateOfBirth = true
                let years = Calendar(identifier: .gregorian).dateComponents([.year], from: dob, to: Date()).year ?? ageYears
                ageYears = max(10, min(120, years))
            }
            if let h = hk.heightCm, h.isFinite, h >= 100, h <= 240 {
                heightCm = h.rounded()
            }
            if let w = hk.weightKg, w.isFinite, w >= 30, w <= 250 {
                let roundedW = UnitConverter.round1(w)
                currentWeightKg = roundedW
                if !didEditBiometrics {
                    let delta: Double = switch primaryGoal {
                    case .muscleBuilding: 3.0
                    case .fatLossRecomp: -4.0
                    case .glutesAndToning: -1.5
                    }
                    targetWeightKg = UnitConverter.round1(max(35.0, roundedW + delta))
                }
            }
            didEditBiometrics = true
            skippedBiometrics = false
            healthSyncState = .synced
        case .needsSettingsPermission:
            healthSyncState = .needsPermission
        case .missingEntitlement:
            healthSyncState = .missingEntitlement
        case .unavailable:
            healthSyncState = .unavailable
        case .failed(let message):
            healthSyncState = .failed(message)
        }
    }

    public func buildSurveyInput() -> OnboardingSurveyInput {
        let sortedMuscles = selectedFocusMuscles.sorted { $0.rawValue < $1.rawValue }
        let orderedAreas = InjuryArea.allCases.filter { selectedInjuryAreas.contains($0) }
        let sortedConditions = selectedInjuryConditions.sorted()
        let injuryProfile = InjuryProfile.make(
            areas: orderedAreas,
            conditions: sortedConditions,
            mode: injurySensitivityMode,
            timeline: injuryRecoveryTimeline
        )
        return OnboardingSurveyInput(
            language: language,
            units: unitSystem.unitPreferences,
            gender: gender,
            primaryGoal: primaryGoal,
            focusAreas: [],
            focusMuscles: sortedMuscles,
            experienceLevel: experienceTier.programLevel,
            daysPerWeek: scheduleOption.daysPerWeek,
            minutesPerSession: durationOption.minutesPerSession,
            equipment: equipment,
            ageYears: skippedBiometrics ? nil : (useDateOfBirth ? nil : ageYears),
            dateOfBirth: skippedBiometrics ? nil : (useDateOfBirth ? dateOfBirth : nil),
            heightCm: skippedBiometrics ? nil : heightCm,
            currentWeightKg: skippedBiometrics ? nil : currentWeightKg,
            targetWeightKg: skippedBiometrics ? nil : targetWeightKg,
            activityLevel: activityLevel,
            injuryProfile: injuryProfile,
            includeWarmupAndCooldown: includeWarmupAndCooldown
        )
    }

    @discardableResult
    public func prepareRecommendation(asOf referenceDate: Date = Date()) -> RecommendationResult {
        let input = buildSurveyInput()
        let result = ProgramRecommender.recommend(for: input, asOf: referenceDate)
        recommendation = result
        if selectedProgramID == nil || (
            selectedProgramID != result.topProgram.id &&
            !result.alternatePrograms.contains(where: { $0.id == selectedProgramID })
        ) {
            selectedProgramID = result.topProgram.id
        }
        return result
    }

    public func selectProgram(_ program: WorkoutProgram) {
        selectedProgramID = program.id
    }

    @discardableResult
    public func commitSelectedPlan(
        to store: DataStore,
        referenceDate: Date = Date()
    ) -> RecommendationResult {
        let result = recommendation ?? prepareRecommendation(asOf: referenceDate)
        let chosen = selectedProgram ?? result.topProgram
        return store.applyOnboardingSurvey(
            buildSurveyInput(),
            recommendation: result,
            selectedProgram: chosen,
            mode: flowMode == .retake ? .retake : .freshStart,
            importProgramRoutines: true,
            referenceDate: referenceDate
        )
    }
}
