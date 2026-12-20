import Foundation

// MARK: - Muscle-Matched, Equipment-Aware & Injury-Safe Mobility Builder

public enum DayMobilityProfile: String, CaseIterable, Codable, Sendable {
    case upperPush
    case upperPull
    case upperMixed
    case lowerQuadGlute
    case lowerPosterior
    case fullBody
    case conditioning
}

public enum MobilityPrescriptionBuilder: Sendable {
    public struct MobilitySpec: Codable, Equatable, Sendable {
        public let exerciseId: String
        public let repRange: String
        public let targetHoldSec: Int?
        public let defaultSets: Int

        public init(exerciseId: String, repRange: String, targetHoldSec: Int? = nil, defaultSets: Int = 2) {
            self.exerciseId = exerciseId
            self.repRange = repRange
            self.targetHoldSec = targetHoldSec
            self.defaultSets = defaultSets
        }
    }

    // MARK: - Curated Warm-Up Pools by Day Profile

    private static let warmupPools: [DayMobilityProfile: [MobilitySpec]] = [
        .upperPush: [
            MobilitySpec(exerciseId: "arm-circles", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "band-pull-apart", repRange: "12–15", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "scapular-push-up", repRange: "10–12", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "thoracic-open-book", repRange: "8/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "wall-slides", repRange: "10–12", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "cat-cow", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
        ],
        .upperPull: [
            MobilitySpec(exerciseId: "cat-cow", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "wall-slides", repRange: "10–12", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "band-shoulder-dislocates", repRange: "10–12", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "thoracic-open-book", repRange: "8/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "band-pull-apart", repRange: "12–15", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "arm-circles", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
        ],
        .upperMixed: [
            MobilitySpec(exerciseId: "arm-circles", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "wall-slides", repRange: "10–12", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "band-pull-apart", repRange: "12–15", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "thoracic-open-book", repRange: "8/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "cat-cow", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "scapular-push-up", repRange: "10–12", targetHoldSec: nil, defaultSets: 2),
        ],
        .lowerQuadGlute: [
            MobilitySpec(exerciseId: "ninety-ninety-hip-switches", repRange: "10/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "bodyweight-squat-to-stand", repRange: "8–10", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "glute-bridge-activation", repRange: "12–15", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "leg-swings", repRange: "10/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "worlds-greatest-stretch", repRange: "6/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "cat-cow", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
        ],
        .lowerPosterior: [
            MobilitySpec(exerciseId: "leg-swings", repRange: "10/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "glute-bridge-activation", repRange: "12–15", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "worlds-greatest-stretch", repRange: "6/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "cat-cow", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "ninety-ninety-hip-switches", repRange: "10/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "inchworm-walkout", repRange: "6–8", targetHoldSec: nil, defaultSets: 2),
        ],
        .fullBody: [
            MobilitySpec(exerciseId: "worlds-greatest-stretch", repRange: "6/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "arm-circles", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "inchworm-walkout", repRange: "6–8", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "glute-bridge-activation", repRange: "12–15", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "cat-cow", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "wall-slides", repRange: "10–12", targetHoldSec: nil, defaultSets: 2),
        ],
        .conditioning: [
            MobilitySpec(exerciseId: "worlds-greatest-stretch", repRange: "6/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "leg-swings", repRange: "10/side", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "arm-circles", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "inchworm-walkout", repRange: "6–8", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "glute-bridge-activation", repRange: "12–15", targetHoldSec: nil, defaultSets: 2),
            MobilitySpec(exerciseId: "cat-cow", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
        ],
    ]

    // MARK: - Curated Cool-Down Stretch Pools by Day Profile

    private static let cooldownPools: [DayMobilityProfile: [MobilitySpec]] = [
        .upperPush: [
            MobilitySpec(exerciseId: "doorway-chest-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "overhead-tricep-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "cross-body-shoulder-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "childs-pose-lat-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "thread-the-needle", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
        ],
        .upperPull: [
            MobilitySpec(exerciseId: "childs-pose-lat-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "thread-the-needle", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "bicep-wall-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "cross-body-shoulder-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "doorway-chest-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
        ],
        .upperMixed: [
            MobilitySpec(exerciseId: "doorway-chest-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "childs-pose-lat-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "cross-body-shoulder-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "overhead-tricep-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "thread-the-needle", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
        ],
        .lowerQuadGlute: [
            MobilitySpec(exerciseId: "kneeling-hip-flexor-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "supine-figure-four-stretch", repRange: "45s/side", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "standing-quad-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "seated-hamstring-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "standing-calf-wall-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
        ],
        .lowerPosterior: [
            MobilitySpec(exerciseId: "supine-figure-four-stretch", repRange: "45s/side", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "seated-hamstring-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "kneeling-hip-flexor-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "childs-pose-lat-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "standing-calf-wall-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
        ],
        .fullBody: [
            MobilitySpec(exerciseId: "childs-pose-lat-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "supine-figure-four-stretch", repRange: "45s/side", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "seated-hamstring-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "doorway-chest-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "cobra-abs-stretch", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
        ],
        .conditioning: [
            MobilitySpec(exerciseId: "standing-calf-wall-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "seated-hamstring-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "supine-figure-four-stretch", repRange: "45s/side", targetHoldSec: 45, defaultSets: 2),
            MobilitySpec(exerciseId: "cobra-abs-stretch", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
            MobilitySpec(exerciseId: "childs-pose-lat-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
        ],
    ]

    private static let universalSafeWarmupFallbacks: [MobilitySpec] = [
        MobilitySpec(exerciseId: "arm-circles", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
        MobilitySpec(exerciseId: "cat-cow", repRange: "30s", targetHoldSec: 30, defaultSets: 2),
        MobilitySpec(exerciseId: "wall-slides", repRange: "10–12", targetHoldSec: nil, defaultSets: 2),
        MobilitySpec(exerciseId: "thoracic-open-book", repRange: "8/side", targetHoldSec: nil, defaultSets: 2),
        MobilitySpec(exerciseId: "glute-bridge-activation", repRange: "12–15", targetHoldSec: nil, defaultSets: 2),
        MobilitySpec(exerciseId: "leg-swings", repRange: "10/side", targetHoldSec: nil, defaultSets: 2),
    ]

    private static let universalSafeCooldownFallbacks: [MobilitySpec] = [
        MobilitySpec(exerciseId: "childs-pose-lat-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
        MobilitySpec(exerciseId: "supine-figure-four-stretch", repRange: "45s/side", targetHoldSec: 45, defaultSets: 2),
        MobilitySpec(exerciseId: "seated-hamstring-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
        MobilitySpec(exerciseId: "thread-the-needle", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
        MobilitySpec(exerciseId: "cross-body-shoulder-stretch", repRange: "30s/side", targetHoldSec: 30, defaultSets: 2),
        MobilitySpec(exerciseId: "doorway-chest-stretch", repRange: "45s", targetHoldSec: 45, defaultSets: 2),
    ]

    // MARK: - Day Classification

    public static func classifyDay(
        _ mainPrescriptions: [ProgramExercisePrescription],
        exerciseByID: [String: ExerciseDefinition]
    ) -> DayMobilityProfile {
        var pushCount = 0
        var pullCount = 0
        var quadGluteCount = 0
        var posteriorCount = 0
        var cardioCount = 0

        for rx in mainPrescriptions {
            guard let def = exerciseByID[rx.exerciseId] else { continue }
            switch def.muscleGroup {
            case .chest, .frontDelts, .middleDelts, .triceps:
                pushCount += 1
            case .lats, .upperBack, .rearDelts, .biceps, .forearms, .neck:
                pullCount += 1
            case .quadriceps, .glutes, .abductors, .adductors:
                quadGluteCount += 1
            case .hamstrings, .lowerBack, .calves:
                posteriorCount += 1
            case .cardio:
                cardioCount += 1
            case .abs, .olympic, .fullBody, .other:
                break
            }
        }

        let upperTotal = pushCount + pullCount
        let lowerTotal = quadGluteCount + posteriorCount

        if cardioCount >= 2 && cardioCount >= max(upperTotal, lowerTotal) {
            return .conditioning
        }
        if upperTotal > 0 && lowerTotal > 0 && abs(upperTotal - lowerTotal) <= 1 {
            return .fullBody
        }
        if upperTotal >= lowerTotal && upperTotal > 0 {
            if pushCount >= max(2, pullCount + 2) {
                return .upperPush
            }
            if pullCount >= max(2, pushCount + 2) {
                return .upperPull
            }
            return .upperMixed
        }
        if lowerTotal > 0 {
            if posteriorCount > quadGluteCount {
                return .lowerPosterior
            }
            return .lowerQuadGlute
        }
        return .fullBody
    }

    // MARK: - Mobility Phase Builder

    public static func buildMobilityPhases(
        for mainPrescriptions: [ProgramExercisePrescription],
        dayId: String,
        targetMinutes: Int,
        equipment: TrainingEnvironment,
        injuryProfile: InjuryProfile?,
        exerciseByID: [String: ExerciseDefinition]
    ) -> (warmup: [ProgramExercisePrescription], cooldown: [ProgramExercisePrescription]) {
        let profile = classifyDay(mainPrescriptions, exerciseByID: exerciseByID)
        let contraindicatedIDs: Set<String> = {
            guard let injury = injuryProfile, injury.isActive else { return [] }
            return injury.activeAreas.reduce(into: Set<String>()) { acc, area in
                acc.formUnion(area.contraindicatedExerciseIDs)
            }
        }()

        let warmupCount: Int
        let cooldownCount: Int
        let setsPerDrill: Int

        switch targetMinutes {
        case ...35:
            warmupCount = 2
            cooldownCount = 2
            setsPerDrill = 1
        case 36...52:
            warmupCount = 2
            cooldownCount = 2
            setsPerDrill = 1
        case 53...74:
            warmupCount = 2
            cooldownCount = 2
            setsPerDrill = 2
        case 75...104:
            warmupCount = 3
            cooldownCount = 3
            setsPerDrill = 2
        default:
            warmupCount = 4
            cooldownCount = 4
            setsPerDrill = 2
        }

        let activeWarmupPools = ContentBundleStore.shared.mobilityPools?.resolvedWarmupPools()
        let activeCooldownPools = ContentBundleStore.shared.mobilityPools?.resolvedCooldownPools()
        let warmupCandidates = (activeWarmupPools?[profile] ?? warmupPools[profile] ?? []) + universalSafeWarmupFallbacks
        let cooldownCandidates = (activeCooldownPools?[profile] ?? cooldownPools[profile] ?? []) + universalSafeCooldownFallbacks

        var usedIDs = Set(mainPrescriptions.map(\.exerciseId))

        let warmup = selectSpecs(
            from: warmupCandidates,
            count: warmupCount,
            equipment: equipment,
            contraindicatedIDs: contraindicatedIDs,
            usedIDs: &usedIDs,
            exerciseByID: exerciseByID
        ).enumerated().map { idx, spec in
            ProgramExercisePrescription(
                id: "\(dayId)-wu-\(spec.exerciseId)-\(idx)",
                exerciseId: spec.exerciseId,
                sets: setsPerDrill,
                repRange: spec.repRange,
                restSec: 0,
                targetRPE: nil,
                targetDurationMin: nil,
                noteKey: "Quick dynamic warm-up before working sets",
                phase: .warmup,
                targetHoldSec: spec.targetHoldSec
            )
        }

        let cooldown = selectSpecs(
            from: cooldownCandidates,
            count: cooldownCount,
            equipment: equipment,
            contraindicatedIDs: contraindicatedIDs,
            usedIDs: &usedIDs,
            exerciseByID: exerciseByID
        ).enumerated().map { idx, spec in
            ProgramExercisePrescription(
                id: "\(dayId)-cd-\(spec.exerciseId)-\(idx)",
                exerciseId: spec.exerciseId,
                sets: setsPerDrill,
                repRange: spec.repRange,
                restSec: 0,
                targetRPE: nil,
                targetDurationMin: nil,
                noteKey: "Slow static stretch to aid recovery",
                phase: .cooldown,
                targetHoldSec: spec.targetHoldSec
            )
        }

        return (warmup, cooldown)
    }

    private static func selectSpecs(
        from candidates: [MobilitySpec],
        count: Int,
        equipment: TrainingEnvironment,
        contraindicatedIDs: Set<String>,
        usedIDs: inout Set<String>,
        exerciseByID: [String: ExerciseDefinition]
    ) -> [MobilitySpec] {
        var result: [MobilitySpec] = []
        for spec in candidates where result.count < count {
            guard !usedIDs.contains(spec.exerciseId),
                  !contraindicatedIDs.contains(spec.exerciseId),
                  let def = exerciseByID[spec.exerciseId],
                  isMobilityEquipmentAllowed(def, env: equipment) else {
                continue
            }
            usedIDs.insert(spec.exerciseId)
            result.append(spec)
        }
        return result
    }

    private static func isMobilityEquipmentAllowed(_ def: ExerciseDefinition, env: TrainingEnvironment) -> Bool {
        switch env {
        case .fullGym:
            return def.equipment == "Bodyweight" || def.equipment == "Resistance Band"
        case .homeDumbbells, .bodyweightOnly:
            return def.equipment == "Bodyweight"
        }
    }

    // MARK: - Realistic Gym Time Estimator

    public static func estimatePhaseMinutes(
        prescriptions: [ProgramExercisePrescription],
        exerciseByID: [String: ExerciseDefinition]
    ) -> Int {
        guard !prescriptions.isEmpty else { return 0 }
        let seconds = estimateSeconds(prescriptions: prescriptions, exerciseByID: exerciseByID)
        return max(1, Int((Double(seconds) / 60.0).rounded()))
    }

    public static func estimateDayMinutes(
        prescriptions: [ProgramExercisePrescription],
        exerciseByID: [String: ExerciseDefinition]
    ) -> Int {
        guard !prescriptions.isEmpty else { return 0 }
        let seconds = estimateSeconds(prescriptions: prescriptions, exerciseByID: exerciseByID)
        return max(10, Int((Double(seconds) / 60.0).rounded()))
    }

    private static func estimateSeconds(
        prescriptions: [ProgramExercisePrescription],
        exerciseByID: [String: ExerciseDefinition]
    ) -> Int {
        var totalSec = 0
        for rx in prescriptions {
            let def = exerciseByID[rx.exerciseId]
            switch rx.resolvedPhase {
            case .warmup:
                let hold = max(40, rx.targetHoldSec ?? 45)
                totalSec += max(1, rx.sets) * hold + 45
            case .cooldown:
                let hold = max(45, rx.targetHoldSec ?? 45)
                totalSec += max(1, rx.sets) * hold + 40
            case .main:
                if def?.kind == .cardio {
                    totalSec += max(5, rx.targetDurationMin ?? 15) * 60 + 90
                } else {
                    let sets = max(1, rx.sets)
                    let workPerSet = 50
                    let restBetweenSets = max(0, sets - 1) * rx.restSec
                    let transitionSec = 150
                    totalSec += sets * workPerSet + restBetweenSets + transitionSec
                }
            }
        }
        return totalSec
    }
}
