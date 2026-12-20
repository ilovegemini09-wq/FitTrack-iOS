import Foundation

public enum RecommendationReason: Identifiable, Equatable, Hashable, Sendable {
    case equipmentMatch(TrainingEnvironment)
    case goalMatch(ProgramGoal)
    case scheduleMatch(daysPerWeek: Int)
    case sessionLengthMatch(minutes: Int)
    case levelMatch(ProgramLevel)
    case focusMuscleMatch
    case injuryAdapted(areas: [InjuryArea], count: Int)

    public var id: String {
        switch self {
        case .equipmentMatch(let env):
            return "equipment-\(env.rawValue)"
        case .goalMatch(let goal):
            return "goal-\(goal.rawValue)"
        case .scheduleMatch(let days):
            return "schedule-\(days)"
        case .sessionLengthMatch(let minutes):
            return "duration-\(minutes)"
        case .levelMatch(let level):
            return "level-\(level.rawValue)"
        case .focusMuscleMatch:
            return "focus-muscles"
        case .injuryAdapted(let areas, _):
            return "injury-\(areas.map(\.rawValue).joined(separator: "-"))"
        }
    }

    public func localizedText(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .equipmentMatch(let env):
            return L10n.format("Matches your %@ setup", locale: locale, env.localizedTitle(locale: locale))
        case .goalMatch(let goal):
            return L10n.format("Built for %@", locale: locale, goal.localizedTitle(locale: locale))
        case .scheduleMatch(let days):
            return L10n.format("Fits your %lld days/week schedule", locale: locale, days)
        case .sessionLengthMatch(let minutes):
            return L10n.format("Fits your ~%lld min session length", locale: locale, minutes)
        case .levelMatch(let level):
            return L10n.format("Well-suited for %@ lifters", locale: locale, level.localizedTitle(locale: locale))
        case .focusMuscleMatch:
            return L10n.string("Targets your selected focus muscles", locale: locale)
        case .injuryAdapted(let areas, _):
            let names = areas.map { $0.localizedShortName(locale: locale) }.joined(separator: " & ")
            return L10n.format("Adapted for %@ safety", locale: locale, names)
        }
    }
}

public struct ProgramScoreBreakdown: Equatable, Hashable, Sendable {
    public let program: WorkoutProgram
    public let totalScore: Int
    public let equipmentScore: Int
    public let goalScore: Int
    public let levelScore: Int
    public let scheduleScore: Int
    public let durationScore: Int
    public let focusScore: Int
    public let tieBreakerScore: Int
    public let isEquipmentCompatible: Bool
    public let reasons: [RecommendationReason]

    public init(
        program: WorkoutProgram,
        totalScore: Int,
        equipmentScore: Int,
        goalScore: Int,
        levelScore: Int,
        scheduleScore: Int,
        durationScore: Int,
        focusScore: Int,
        tieBreakerScore: Int,
        isEquipmentCompatible: Bool,
        reasons: [RecommendationReason]
    ) {
        self.program = program
        self.totalScore = totalScore
        self.equipmentScore = equipmentScore
        self.goalScore = goalScore
        self.levelScore = levelScore
        self.scheduleScore = scheduleScore
        self.durationScore = durationScore
        self.focusScore = focusScore
        self.tieBreakerScore = tieBreakerScore
        self.isEquipmentCompatible = isEquipmentCompatible
        self.reasons = reasons
    }
}

public struct RecommendationResult: Equatable, Sendable {
    public let topProgram: WorkoutProgram
    public let alternatePrograms: [WorkoutProgram]
    public let rankedBreakdown: [ProgramScoreBreakdown]
    public let estimatedBMR: Double
    public let estimatedTDEE: Double
    public let recommendedWeeklyWorkouts: Int
    public let matchReasons: [RecommendationReason]
    public let adaptation: AdaptedProgramResult
    public let projection: PlanProjection

    public init(
        topProgram: WorkoutProgram,
        alternatePrograms: [WorkoutProgram],
        rankedBreakdown: [ProgramScoreBreakdown],
        estimatedBMR: Double,
        estimatedTDEE: Double,
        recommendedWeeklyWorkouts: Int,
        matchReasons: [RecommendationReason],
        adaptation: AdaptedProgramResult? = nil,
        projection: PlanProjection? = nil
    ) {
        self.topProgram = topProgram
        self.alternatePrograms = alternatePrograms
        self.rankedBreakdown = rankedBreakdown
        self.estimatedBMR = estimatedBMR
        self.estimatedTDEE = estimatedTDEE
        self.recommendedWeeklyWorkouts = recommendedWeeklyWorkouts
        self.matchReasons = matchReasons
        self.adaptation = adaptation ?? AdaptedProgramResult(program: topProgram)
        self.projection = projection ?? ProgramPersonalizer.buildEightWeekProjection(for: .default, adaptedProgram: topProgram)
    }

    public func localizedMatchReasons(locale: Locale = AppLocalization.currentLocale) -> [String] {
        matchReasons.map { $0.localizedText(locale: locale) }
    }
}

public enum ProgramRecommender: Sendable {
    public static func recommend(
        for input: OnboardingSurveyInput,
        catalog: [WorkoutProgram] = ProgramCatalog.allPrograms,
        asOf referenceDate: Date = Date()
    ) -> RecommendationResult {
        let sourceCatalog = catalog.isEmpty ? ProgramCatalog.allPrograms : catalog
        let userMuscles = input.effectiveFocusMuscles
        let userAreas = Set(input.focusAreas)

        let indexedBreakdowns: [(index: Int, breakdown: ProgramScoreBreakdown)] = sourceCatalog.enumerated().map { idx, program in
            let breakdown = scoreProgram(
                program,
                input: input,
                userMuscles: userMuscles,
                userAreas: userAreas
            )
            return (idx, breakdown)
        }

        let sorted = indexedBreakdowns.sorted { lhs, rhs in
            if lhs.breakdown.totalScore != rhs.breakdown.totalScore {
                return lhs.breakdown.totalScore > rhs.breakdown.totalScore
            }
            if lhs.breakdown.isEquipmentCompatible != rhs.breakdown.isEquipmentCompatible {
                return lhs.breakdown.isEquipmentCompatible && !rhs.breakdown.isEquipmentCompatible
            }
            if lhs.breakdown.goalScore != rhs.breakdown.goalScore {
                return lhs.breakdown.goalScore > rhs.breakdown.goalScore
            }
            return lhs.index < rhs.index
        }

        let ranked = sorted.map(\.breakdown)
        let topBreakdown = ranked[0]
        let adaptedTop = ProgramPersonalizer.adapt(
            topBreakdown.program,
            for: input,
            injuryProfile: input.injuryProfile
        )
        let topProgram = adaptedTop.program
        let alternates = Array(ranked.dropFirst().prefix(2).map { breakdown in
            ProgramPersonalizer.adapt(
                breakdown.program,
                for: input,
                injuryProfile: input.injuryProfile
            ).program
        })

        let biometrics = input.toBiometricProfileInput(asOf: referenceDate)
        let bmr = CalorieEngine.computeBMR(biometrics: biometrics)
        let tdee = CalorieEngine.computeTDEE(biometrics: biometrics)

        let weeklyWorkouts = max(2, min(6, topProgram.daysPerWeek))

        var reasons = topBreakdown.reasons.filter { reason in
            if case .scheduleMatch = reason { return false }
            if case .sessionLengthMatch = reason { return false }
            return true
        }
        reasons.append(.scheduleMatch(daysPerWeek: weeklyWorkouts))
        reasons.append(.sessionLengthMatch(minutes: topProgram.minutesPerSession))
        if adaptedTop.hasInjuryAdaptations {
            reasons.append(.injuryAdapted(areas: adaptedTop.activeInjuryAreas, count: adaptedTop.totalInjuryModifications))
        }
        if reasons.isEmpty {
            reasons = [RecommendationReason.goalMatch(topProgram.goal)]
        }

        let projection = ProgramPersonalizer.buildEightWeekProjection(
            for: input,
            adaptedProgram: topProgram,
            referenceDate: referenceDate
        )

        return RecommendationResult(
            topProgram: topProgram,
            alternatePrograms: alternates,
            rankedBreakdown: ranked,
            estimatedBMR: bmr,
            estimatedTDEE: tdee,
            recommendedWeeklyWorkouts: weeklyWorkouts,
            matchReasons: reasons,
            adaptation: adaptedTop,
            projection: projection
        )
    }

    public static func recommendedWeeklyVolumeKg(
        for input: OnboardingSurveyInput,
        weeklyWorkouts: Int
    ) -> Double {
        let basePerSession: Double = switch input.experienceLevel {
        case .beginner: 3500
        case .allLevels: 4500
        case .intermediate: 5500
        }
        let equipmentScale: Double = switch input.equipment {
        case .fullGym: 1.0
        case .homeDumbbells: 0.75
        case .bodyweightOnly: 0.5
        }
        let raw = basePerSession * equipmentScale * Double(max(1, weeklyWorkouts))
        let roundedTo500 = (raw / 500.0).rounded() * 500.0
        return max(4000, roundedTo500)
    }

    private static func scoreProgram(
        _ program: WorkoutProgram,
        input: OnboardingSurveyInput,
        userMuscles: Set<MuscleGroup>,
        userAreas: Set<OnboardingFocusArea>
    ) -> ProgramScoreBreakdown {
        var reasons: [RecommendationReason] = []

        let isCompatible = input.equipment.supports(required: program.requiredEquipment)
        let equipmentScore: Int = {
            if input.equipment == program.requiredEquipment {
                reasons.append(.equipmentMatch(input.equipment))
                return 50
            }
            if isCompatible {
                reasons.append(.equipmentMatch(input.equipment))
                return 30
            }
            return program.requiredEquipment == .homeDumbbells ? -60 : -80
        }()

        let goalScore: Int = {
            if input.primaryGoal == program.goal {
                reasons.append(.goalMatch(program.goal))
                return 35
            }
            switch (input.primaryGoal, program.goal) {
            case (.glutesAndToning, .muscleBuilding), (.glutesAndToning, .fatLossRecomp):
                return 12
            case (.fatLossRecomp, .muscleBuilding), (.fatLossRecomp, .glutesAndToning):
                return 10
            case (.muscleBuilding, .glutesAndToning), (.muscleBuilding, .fatLossRecomp):
                return 8
            default:
                return 0
            }
        }()

        let levelScore: Int = {
            if input.experienceLevel == program.level {
                reasons.append(.levelMatch(program.level))
                return 14
            }
            if input.experienceLevel == .allLevels || program.level == .allLevels {
                reasons.append(.levelMatch(program.level))
                return 10
            }
            return 4
        }()

        let scheduleScore: Int = {
            if program.supportedDayCounts.contains(input.daysPerWeek) {
                reasons.append(.scheduleMatch(daysPerWeek: input.daysPerWeek))
                return 36
            }
            let minDelta = program.supportedDayCounts
                .map { abs($0 - input.daysPerWeek) }
                .min() ?? abs(program.daysPerWeek - input.daysPerWeek)
            if minDelta == 1 { return 10 }
            if minDelta == 2 { return 2 }
            return 0
        }()

        let durationScore: Int = {
            if input.minutesPerSession >= 75 {
                if program.minutesPerSession >= 55 {
                    reasons.append(.sessionLengthMatch(minutes: input.minutesPerSession))
                    return 18
                }
                if program.minutesPerSession >= 50 {
                    return 12
                }
                return 6
            }
            let delta = abs(program.minutesPerSession - input.minutesPerSession)
            if delta <= 5 {
                reasons.append(.sessionLengthMatch(minutes: program.minutesPerSession))
                return 18
            }
            if delta <= 10 {
                reasons.append(.sessionLengthMatch(minutes: program.minutesPerSession))
                return 10
            }
            if delta <= 15 { return 4 }
            return 0
        }()

        let focusScore: Int = {
            guard !userMuscles.isEmpty else { return 0 }
            let programMuscles = Set(program.targetMuscles)
            let overlapCount = userMuscles.intersection(programMuscles).count
            let musclePart = Int((Double(overlapCount) / Double(userMuscles.count) * 18.0).rounded())
            let areaMatch = !userAreas.isDisjoint(with: Set(program.targetFocusAreas))
            let combined = min(18, musclePart + (areaMatch ? 4 : 0))
            if overlapCount > 0 || areaMatch {
                reasons.append(.focusMuscleMatch)
            }
            return combined
        }()

        let tieBreakerScore: Int = {
            if input.gender == .female && program.recommendedGenderAffinity == .female {
                return 4
            }
            if input.gender == .male && program.goal == .muscleBuilding && program.recommendedGenderAffinity == nil {
                return 2
            }
            return 0
        }()

        let totalScore = equipmentScore + goalScore + levelScore + scheduleScore + durationScore + focusScore + tieBreakerScore

        return ProgramScoreBreakdown(
            program: program,
            totalScore: totalScore,
            equipmentScore: equipmentScore,
            goalScore: goalScore,
            levelScore: levelScore,
            scheduleScore: scheduleScore,
            durationScore: durationScore,
            focusScore: focusScore,
            tieBreakerScore: tieBreakerScore,
            isEquipmentCompatible: isCompatible,
            reasons: reasons
        )
    }
}
