import Foundation

// MARK: - Biomechanical Injury Safety Engine

public enum BiomechanicalStress: String, CaseIterable, Hashable, Codable, Sendable {
    case lumbarAxialCompression
    case lumbarShearHinge
    case lumbarFlexionRotation
    case lumbarHyperextension
    case deepKneeFlexion
    case patellarShear
    case highImpactLower
    case overheadShoulderLoad
    case anteriorShoulderStress
    case shoulderExternalRotationBar
    case wristExtensionLoad
    case elbowFlexionShear
    case deepHipFlexionAdduction
    case hipFlexorLoad
    case ankleDorsiflexionAchilles
    case cervicalTrapCompression

    public func localizedLabel(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .lumbarAxialCompression: return L10n.string("Spine Compression", locale: locale)
        case .lumbarShearHinge: return L10n.string("Lower Back Shear", locale: locale)
        case .lumbarFlexionRotation: return L10n.string("Spine Flexion / Twist", locale: locale)
        case .lumbarHyperextension: return L10n.string("Lower Back Extension", locale: locale)
        case .deepKneeFlexion: return L10n.string("Deep Knee Bend", locale: locale)
        case .patellarShear: return L10n.string("Patellar Tendon Load", locale: locale)
        case .highImpactLower: return L10n.string("High Impact", locale: locale)
        case .overheadShoulderLoad: return L10n.string("Overhead Shoulder", locale: locale)
        case .anteriorShoulderStress: return L10n.string("Front Shoulder Stretch", locale: locale)
        case .shoulderExternalRotationBar: return L10n.string("Bar Behind Shoulder", locale: locale)
        case .wristExtensionLoad: return L10n.string("Wrist Extension", locale: locale)
        case .elbowFlexionShear: return L10n.string("Elbow Tendon Load", locale: locale)
        case .deepHipFlexionAdduction: return L10n.string("Deep Hip / Groin", locale: locale)
        case .hipFlexorLoad: return L10n.string("Hip Flexor Load", locale: locale)
        case .ankleDorsiflexionAchilles: return L10n.string("Ankle / Achilles", locale: locale)
        case .cervicalTrapCompression: return L10n.string("Neck / Upper Trap", locale: locale)
        }
    }
}

public enum InjuryRiskLevel: Int, Comparable, Codable, Hashable, Sendable {
    case safe = 0
    case caution = 1
    case avoid = 2

    public static func < (lhs: InjuryRiskLevel, rhs: InjuryRiskLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct InjuryExerciseAssessment: Equatable, Hashable, Sendable {
    public let riskLevel: InjuryRiskLevel
    public let affectedAreas: [InjuryArea]
    public let primaryReasonKey: String?
    public let matchedStresses: Set<BiomechanicalStress>

    public static let safe = InjuryExerciseAssessment(
        riskLevel: .safe,
        affectedAreas: [],
        primaryReasonKey: nil,
        matchedStresses: []
    )

    public init(
        riskLevel: InjuryRiskLevel,
        affectedAreas: [InjuryArea],
        primaryReasonKey: String?,
        matchedStresses: Set<BiomechanicalStress>
    ) {
        self.riskLevel = riskLevel
        self.affectedAreas = affectedAreas
        self.primaryReasonKey = primaryReasonKey
        self.matchedStresses = matchedStresses
    }

    public func localizedReason(locale: Locale = AppLocalization.currentLocale) -> String? {
        guard let primaryReasonKey else { return nil }
        return L10n.string(primaryReasonKey, locale: locale)
    }
}

public enum InjurySafetyEngine: Sendable {
    // MARK: - Complete Biomechanical Stress Catalog (All 137 Built-In Exercises)

    public static let builtInStressTags: [String: Set<BiomechanicalStress>] = [
        // CHEST (12)
        "bench-press-barbell": [.anteriorShoulderStress, .wristExtensionLoad],
        "bench-press-dumbbell": [],
        "incline-bench-press-barbell": [.anteriorShoulderStress, .wristExtensionLoad],
        "incline-db-press": [.anteriorShoulderStress],
        "chest-fly-dumbbell": [.anteriorShoulderStress],
        "chest-fly-cable": [.anteriorShoulderStress],
        "cable-crossover": [.anteriorShoulderStress],
        "chest-press-machine": [],
        "incline-chest-press-machine": [],
        "chest-fly-machine": [],
        "pec-deck": [.anteriorShoulderStress],
        "push-up": [.wristExtensionLoad],

        // BACK (16)
        "barbell-row": [.lumbarShearHinge],
        "dumbbell-row": [],
        "seated-row-cable": [],
        "single-arm-iso-row": [],
        "chest-supported-row": [],
        "t-bar-row": [.lumbarShearHinge],
        "lat-pulldown": [],
        "straight-arm-pulldown": [],
        "pull-up-bodyweight": [.overheadShoulderLoad, .elbowFlexionShear],
        "pull-up": [.overheadShoulderLoad, .elbowFlexionShear],
        "pull-up-assisted": [],
        "chin-up-bodyweight": [.overheadShoulderLoad, .elbowFlexionShear],
        "chin-up-weighted": [.overheadShoulderLoad, .elbowFlexionShear],
        "face-pull": [],
        "pullover-dumbbell": [.overheadShoulderLoad],
        "back-extension-weighted": [.lumbarShearHinge, .lumbarHyperextension],

        // SHOULDERS (11)
        "overhead-press": [.lumbarAxialCompression, .overheadShoulderLoad, .cervicalTrapCompression],
        "overhead-press-dumbbell": [.overheadShoulderLoad, .cervicalTrapCompression],
        "military-press-barbell": [.lumbarAxialCompression, .overheadShoulderLoad, .cervicalTrapCompression],
        "seated-shoulder-press-dumbbell": [.overheadShoulderLoad, .cervicalTrapCompression],
        "arnold-press": [.overheadShoulderLoad, .cervicalTrapCompression],
        "lateral-raise": [],
        "lateral-raise-cable": [],
        "lateral-raise-machine": [],
        "rear-delt-fly-dumbbell": [],
        "reverse-pec-deck": [],
        "shrugs-dumbbell": [.cervicalTrapCompression],

        // ARMS (22)
        "bicep-curl-barbell": [.elbowFlexionShear, .wristExtensionLoad],
        "bicep-curl-dumbbell": [.elbowFlexionShear],
        "bicep-curl-cable": [],
        "incline-curl-dumbbell": [.elbowFlexionShear],
        "hammer-curl-cable": [],
        "ez-bar-curl": [.elbowFlexionShear, .wristExtensionLoad],
        "bicep-curl-machine": [],
        "incline-hammer-curl-dumbbell": [],
        "preacher-curl": [.elbowFlexionShear, .wristExtensionLoad],
        "concentration-curl": [.elbowFlexionShear],
        "hammer-curl-dumbbell": [],
        "dip-bodyweight": [.anteriorShoulderStress, .wristExtensionLoad, .elbowFlexionShear],
        "dip-weighted": [.anteriorShoulderStress, .wristExtensionLoad, .elbowFlexionShear],
        "close-grip-bench-press": [.wristExtensionLoad, .elbowFlexionShear],
        "tricep-pushdown": [],
        "v-handle-tricep-pushdown-cable": [],
        "overhead-tricep-extension-cable": [.overheadShoulderLoad, .elbowFlexionShear],
        "tricep-extension-dumbbell": [.overheadShoulderLoad, .elbowFlexionShear],
        "incline-tricep-extension-dumbbell": [.overheadShoulderLoad, .elbowFlexionShear],
        "tricep-kickback-dumbbell": [],
        "skull-crusher-barbell": [.overheadShoulderLoad, .elbowFlexionShear, .wristExtensionLoad],
        "french-press": [.overheadShoulderLoad, .elbowFlexionShear, .wristExtensionLoad],

        // LEGS (24)
        "back-squat-barbell": [.lumbarAxialCompression, .deepKneeFlexion, .shoulderExternalRotationBar, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles, .cervicalTrapCompression],
        "high-bar-squat-barbell": [.lumbarAxialCompression, .deepKneeFlexion, .shoulderExternalRotationBar, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles, .cervicalTrapCompression],
        "goblet-squat": [.deepKneeFlexion, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles],
        "bulgarian-split-squat": [.deepKneeFlexion, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles],
        "leg-press": [.deepKneeFlexion, .deepHipFlexionAdduction],
        "leg-press-45-degrees": [.deepKneeFlexion, .deepHipFlexionAdduction],
        "hack-squat-machine": [.lumbarAxialCompression, .deepKneeFlexion, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles],
        "leg-extension": [.patellarShear],
        "single-leg-leg-extension": [.patellarShear],
        "walking-lunge-dumbbell": [.deepKneeFlexion, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles],
        "step-up-dumbbell": [.deepKneeFlexion, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles],
        "reverse-lunge-dumbbell": [.deepKneeFlexion, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles],
        "deadlift-barbell": [.lumbarAxialCompression, .lumbarShearHinge, .cervicalTrapCompression],
        "romanian-deadlift": [.lumbarShearHinge, .cervicalTrapCompression],
        "romanian-deadlift-dumbbell": [.lumbarShearHinge, .cervicalTrapCompression],
        "hamstring-curl": [],
        "leg-curl": [],
        "seated-leg-curl": [],
        "single-leg-lying-leg-curl": [],
        "kettlebell-swing": [.lumbarShearHinge],
        "hip-abduction-machine": [],
        "hip-adduction-machine": [.deepHipFlexionAdduction],
        "standing-calf-raise": [.lumbarAxialCompression, .ankleDorsiflexionAchilles],
        "seated-calf-raise": [.ankleDorsiflexionAchilles],

        // GLUTES (7)
        "hip-thrust-barbell": [],
        "hip-thrust-machine": [],
        "cable-glute-kickback": [],
        "glute-bridge-barbell": [],
        "glute-bridge-dumbbell": [],
        "sumo-deadlift-barbell": [.lumbarAxialCompression, .lumbarShearHinge, .deepHipFlexionAdduction, .cervicalTrapCompression],
        "cable-pull-through": [.lumbarShearHinge],

        // CORE (10)
        "plank": [],
        "hanging-leg-raise": [.lumbarFlexionRotation, .hipFlexorLoad, .overheadShoulderLoad],
        "sit-up": [.lumbarFlexionRotation, .hipFlexorLoad, .cervicalTrapCompression],
        "reverse-abs-crunch": [.lumbarFlexionRotation, .hipFlexorLoad, .cervicalTrapCompression],
        "cable-crunch": [.lumbarFlexionRotation, .cervicalTrapCompression],
        "ab-wheel-rollout": [.lumbarFlexionRotation, .overheadShoulderLoad, .wristExtensionLoad, .deepKneeFlexion],
        "pallof-press": [],
        "russian-twist": [.lumbarFlexionRotation, .hipFlexorLoad, .cervicalTrapCompression],
        "side-plank": [],
        "dead-bug": [],

        // CARDIO (10)
        "outdoor-running": [.highImpactLower],
        "zone2-cycling": [],
        "walk": [],
        "jumping-jack": [.highImpactLower, .overheadShoulderLoad, .deepHipFlexionAdduction, .cervicalTrapCompression],
        "incline-treadmill-walk": [.ankleDorsiflexionAchilles],
        "stair-climber": [.highImpactLower, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles],
        "rowing-machine": [.lumbarFlexionRotation, .deepKneeFlexion],
        "elliptical": [],
        "jump-rope": [.highImpactLower],
        "burpees": [.lumbarFlexionRotation, .highImpactLower, .wristExtensionLoad, .overheadShoulderLoad, .deepHipFlexionAdduction, .cervicalTrapCompression],

        // WARM-UP & DYNAMIC MOBILITY (13)
        "arm-circles": [],
        "band-pull-apart": [],
        "band-shoulder-dislocates": [.overheadShoulderLoad, .cervicalTrapCompression],
        "wall-slides": [],
        "scapular-push-up": [.wristExtensionLoad],
        "cat-cow": [],
        "thoracic-open-book": [],
        "worlds-greatest-stretch": [.deepKneeFlexion, .deepHipFlexionAdduction],
        "leg-swings": [.hipFlexorLoad],
        "ninety-ninety-hip-switches": [.deepHipFlexionAdduction],
        "bodyweight-squat-to-stand": [.lumbarFlexionRotation, .deepKneeFlexion, .deepHipFlexionAdduction, .ankleDorsiflexionAchilles],
        "inchworm-walkout": [.lumbarFlexionRotation, .wristExtensionLoad, .overheadShoulderLoad],
        "glute-bridge-activation": [],

        // COOL-DOWN & STATIC STRETCHING (12)
        "doorway-chest-stretch": [.anteriorShoulderStress],
        "cross-body-shoulder-stretch": [],
        "overhead-tricep-stretch": [.overheadShoulderLoad, .cervicalTrapCompression],
        "bicep-wall-stretch": [.anteriorShoulderStress, .wristExtensionLoad],
        "childs-pose-lat-stretch": [],
        "thread-the-needle": [],
        "kneeling-hip-flexor-stretch": [.deepKneeFlexion, .hipFlexorLoad],
        "standing-quad-stretch": [.deepKneeFlexion],
        "seated-hamstring-stretch": [.lumbarFlexionRotation],
        "supine-figure-four-stretch": [],
        "standing-calf-wall-stretch": [.ankleDorsiflexionAchilles],
        "cobra-abs-stretch": [.lumbarHyperextension],
    ]

    // Default caution-level IDs per injury area (escalatable via selectedConditions)
    private static let defaultCautionByArea: [InjuryArea: Set<String>] = [
        .lowerBack: [
            "seated-row-cable", "dumbbell-row",
            "leg-press", "leg-press-45-degrees",
            "hip-thrust-barbell", "glute-bridge-barbell",
        ],
        .shoulders: [
            "push-up", "lateral-raise",
        ],
        .wristsElbows: [
            "hammer-curl-dumbbell", "hammer-curl-cable",
            "bicep-curl-cable", "bicep-curl-machine",
        ],
        .anklesFeet: [
            "deadlift-barbell", "sumo-deadlift-barbell",
        ],
    ]

    // MARK: - Area -> Contraindicated Stress Mapping

    private static func avoidStresses(for area: InjuryArea) -> Set<BiomechanicalStress> {
        switch area {
        case .knees:
            return [.deepKneeFlexion, .patellarShear, .highImpactLower]
        case .lowerBack:
            return [.lumbarAxialCompression, .lumbarShearHinge, .lumbarFlexionRotation, .lumbarHyperextension]
        case .shoulders:
            return [.overheadShoulderLoad, .anteriorShoulderStress, .shoulderExternalRotationBar]
        case .wristsElbows:
            return [.wristExtensionLoad, .elbowFlexionShear]
        case .hipsGroin:
            return [.deepHipFlexionAdduction, .hipFlexorLoad]
        case .anklesFeet:
            return [.highImpactLower, .ankleDorsiflexionAchilles]
        case .neckTraps:
            return [.cervicalTrapCompression]
        }
    }

    private static func reasonKey(for stress: BiomechanicalStress) -> String {
        switch stress {
        case .lumbarAxialCompression:
            return "Heavy axial compression on the spine"
        case .lumbarShearHinge:
            return "High lumbar shear & unsupported bent-over load"
        case .lumbarFlexionRotation:
            return "Loaded spinal flexion or rotation stress"
        case .lumbarHyperextension:
            return "Places lower back into loaded extension"
        case .deepKneeFlexion:
            return "Deep loaded knee flexion stress"
        case .patellarShear:
            return "High patellar tendon shear force"
        case .highImpactLower:
            return "High-impact landing & joint shock"
        case .overheadShoulderLoad:
            return "Overhead shoulder impingement & cuff load"
        case .anteriorShoulderStress:
            return "Deep stretch / shear on anterior shoulder"
        case .shoulderExternalRotationBar:
            return "Requires forced shoulder external rotation under load"
        case .wristExtensionLoad:
            return "Heavy loaded wrist extension or straight-bar torque"
        case .elbowFlexionShear:
            return "High elbow tendon shear & extension strain"
        case .deepHipFlexionAdduction:
            return "Deep hip flexion, pinch, or adductor strain"
        case .hipFlexorLoad:
            return "Direct repetitive strain on hip flexors"
        case .ankleDorsiflexionAchilles:
            return "High ankle dorsiflexion & Achilles load"
        case .cervicalTrapCompression:
            return "Axial neck or upper trap compression"
        }
    }

    private static let stressPriority: [BiomechanicalStress] = [
        .lumbarShearHinge, .lumbarAxialCompression, .lumbarFlexionRotation, .lumbarHyperextension,
        .patellarShear, .deepKneeFlexion, .highImpactLower,
        .overheadShoulderLoad, .anteriorShoulderStress, .shoulderExternalRotationBar,
        .wristExtensionLoad, .elbowFlexionShear,
        .deepHipFlexionAdduction, .hipFlexorLoad,
        .ankleDorsiflexionAchilles, .cervicalTrapCompression,
    ]

    // MARK: - Built-In Contraindicated IDs (Single Source of Truth)

    public static func contraindicatedBuiltInExerciseIDs(for area: InjuryArea) -> Set<String> {
        let stresses = avoidStresses(for: area)
        var result = Set<String>()
        for (exerciseID, tags) in builtInStressTags {
            if !tags.isDisjoint(with: stresses) {
                result.insert(exerciseID)
            }
        }
        return result
    }

    // MARK: - Stress Tag Resolution (Explicit -> Built-In -> Dynamic Custom Inference)

    public static func stressTags(for exercise: ExerciseDefinition) -> Set<BiomechanicalStress> {
        if let explicit = exercise.stressTags {
            return Set(explicit)
        }
        if let builtIn = builtInStressTags[exercise.id] {
            return builtIn
        }
        return inferredStressTags(for: exercise)
    }

    public static func inferredStressTags(for exercise: ExerciseDefinition) -> Set<BiomechanicalStress> {
        let n = ExerciseLocalization.foldForSearch(exercise.name)
        let equip = ExerciseLocalization.foldForSearch(exercise.equipment)
        let isChestSupported = n.range(of: #"\b(chest[\s-]?supported|seal\s*row|tua\s*nguc|may\s*tua)\b"#, options: .regularExpression) != nil
        let isCoreSafe = n.range(of: #"\b(dead[\s-]?bug|pallof|plank|bo\s*chet)\b"#, options: .regularExpression) != nil
        var tags = Set<BiomechanicalStress>()

        func matches(_ pattern: String) -> Bool {
            n.range(of: pattern, options: .regularExpression) != nil
        }

        // Lumbar shear / unsupported hinge & row
        if !isChestSupported && matches(#"\b(t[\s-]?bar|barbell\s*row|pendlay|bent[\s-]?over|landmine\s*row|good\s*morning|deadlift|rdl|romanian|stiff[\s-]?leg|back\s*extension|hyperextension|kettlebell\s*swing|pull[\s-]?through|keo\s*lung\s*cui|keo\s*t[\s-]?bar)\b"#) {
            tags.insert(.lumbarShearHinge)
        }
        if matches(#"\b(back\s*extension|hyperextension|cobra)\b"#) {
            tags.insert(.lumbarHyperextension)
        }

        // Axial spinal compression
        if matches(#"\b(back\s*squat|front\s*squat|zercher|barbell\s*squat|hack\s*squat|standing\s*(calf|overhead|military)|barbell\s*overhead|military\s*press|push\s*press|deadlift|sumo\s*deadlift)\b"#) {
            tags.insert(.lumbarAxialCompression)
        }

        // Lumbar flexion / rotation
        if !isCoreSafe && matches(#"\b(sit[\s-]?up|crunch|russian\s*twist|ab\s*wheel|dragon\s*flag|hanging\s*leg|burpee|rowing\s*machine|gap\s*bung|xoay\s*eo)\b"#) {
            tags.insert(.lumbarFlexionRotation)
        }

        // Knee / patellar / hip flexion
        if matches(#"\b(squat|lunge|split\s*squat|step[\s-]?up|leg\s*press|sissy\s*squat|pistol|hack)\b"#) {
            tags.insert(.deepKneeFlexion)
            tags.insert(.deepHipFlexionAdduction)
        }
        if matches(#"\bleg\s*extension\b"#) {
            tags.insert(.patellarShear)
        }

        // High impact lower
        if matches(#"\b(run|running|sprint|jog|jump|box\s*jump|burpee|plyo|stair|chay\s*bo|nhay\s*day)\b"#) {
            tags.insert(.highImpactLower)
        }

        // Shoulder overhead & anterior
        if matches(#"\b(overhead|military|arnold|shoulder\s*press|behind[\s-]?the[\s-]?neck|upright\s*row|pull[\s-]?up|chin[\s-]?up|pullover|day\s*vai|keo\s*xa|hit\s*xa)\b"#) {
            tags.insert(.overheadShoulderLoad)
        }
        if matches(#"\b(bench\s*press|incline\s*press|incline\s*db|incline\s*dumbbell|dip|chest\s*fly|pec\s*deck|crossover|xa\s*kep|chong\s*day)\b"#) && !matches(#"\breverse\s*pec\b"#) {
            tags.insert(.anteriorShoulderStress)
        }
        if matches(#"\b(back\s*squat|behind[\s-]?the[\s-]?neck)\b"#) {
            tags.insert(.shoulderExternalRotationBar)
        }

        // Wrist & elbow
        if matches(#"\b(push[\s-]?up|dip|barbell\s*bench|incline\s*bench\s*press\s*\(barbell\)|close[\s-]?grip|ab\s*wheel|burpee|skull[\s-]?crusher|french\s*press|preacher|barbell\s*curl|ez[\s-]?bar|chong\s*day|hit\s*dat)\b"#) {
            tags.insert(.wristExtensionLoad)
        }
        if matches(#"\b(curl|dip|skull[\s-]?crusher|french\s*press|tricep\s*extension|overhead\s*tricep|pull[\s-]?up|chin[\s-]?up)\b"#) && !matches(#"\b(leg\s*curl|hamstring\s*curl|nordic\s*curl|hammer\s*curl)\b"#) {
            tags.insert(.elbowFlexionShear)
        }

        // Hip flexor & groin
        if matches(#"\b(hip\s*adduct|groin|sumo|sit[\s-]?up|leg\s*raise|russian\s*twist|khép\s*đùi|khep\s*dui)\b"#) {
            tags.insert(.deepHipFlexionAdduction)
        }
        if matches(#"\b(sit[\s-]?up|leg\s*raise|russian\s*twist|hip\s*flexor|leg\s*swing)\b"#) {
            tags.insert(.hipFlexorLoad)
        }

        // Ankle / calf
        if matches(#"\b(calf|calves|incline\s*treadmill|stair|bap\s*chan|nhon\s*chan)\b"#) || exercise.muscleGroup == .calves {
            tags.insert(.ankleDorsiflexionAchilles)
        }

        // Neck & upper traps
        if matches(#"\b(shrug|neck|cau\s*vai|behind[\s-]?the[\s-]?neck|upright\s*row|overhead|military|deadlift|back\s*squat)\b"#) {
            tags.insert(.cervicalTrapCompression)
        }

        // Muscle-group fallback when no keyword matched
        if tags.isEmpty && exercise.muscleGroup == .lowerBack && !isCoreSafe {
            tags.insert(.lumbarShearHinge)
        }
        if tags.isEmpty && equip.contains("barbell") && exercise.muscleGroup == .upperBack && !isChestSupported {
            tags.insert(.lumbarShearHinge)
        }

        return tags
    }

    // MARK: - Risk Assessment (Area + Selected Conditions)

    public static func assess(
        _ exercise: ExerciseDefinition,
        against profile: InjuryProfile
    ) -> InjuryExerciseAssessment {
        guard profile.isActive else { return .safe }

        let tags = stressTags(for: exercise)
        let conditions = Set(profile.selectedConditions)
        var maxRisk: InjuryRiskLevel = .safe
        var affectedAreas: [InjuryArea] = []
        var matchedStresses = Set<BiomechanicalStress>()
        var reasonKey: String?

        func record(area: InjuryArea, level: InjuryRiskLevel, stresses: Set<BiomechanicalStress>, customReason: String? = nil) {
            if !affectedAreas.contains(area) {
                affectedAreas.append(area)
            }
            matchedStresses.formUnion(stresses)
            if level > maxRisk {
                maxRisk = level
                if let customReason {
                    reasonKey = customReason
                } else if let top = stressPriority.first(where: { stresses.contains($0) }) {
                    reasonKey = Self.reasonKey(for: top)
                }
            } else if reasonKey == nil {
                if let customReason {
                    reasonKey = customReason
                } else if let top = stressPriority.first(where: { stresses.contains($0) }) {
                    reasonKey = Self.reasonKey(for: top)
                }
            }
        }

        for area in profile.activeAreas {
            let areaAvoid = avoidStresses(for: area)
            let directMatches = tags.intersection(areaAvoid)
            if !directMatches.isEmpty {
                record(area: area, level: .avoid, stresses: directMatches)
                continue
            }

            // Condition-specific escalations to .avoid
            if let escalated = conditionEscalation(exerciseID: exercise.id, area: area, conditions: conditions) {
                record(area: area, level: .avoid, stresses: escalated.stresses, customReason: escalated.reasonKey)
                continue
            }

            // Default .caution exercises
            if defaultCautionByArea[area]?.contains(exercise.id) == true {
                record(area: area, level: .caution, stresses: [], customReason: defaultCautionReasonKey(for: area))
            }
        }

        guard maxRisk != .safe else { return .safe }
        return InjuryExerciseAssessment(
            riskLevel: maxRisk,
            affectedAreas: affectedAreas,
            primaryReasonKey: reasonKey,
            matchedStresses: matchedStresses
        )
    }

    private static func conditionEscalation(
        exerciseID: String,
        area: InjuryArea,
        conditions: Set<String>
    ) -> (stresses: Set<BiomechanicalStress>, reasonKey: String)? {
        switch area {
        case .lowerBack:
            if conditions.contains("Disc / sciatica") {
                let discAvoid: Set<String> = [
                    "leg-press", "leg-press-45-degrees",
                    "seated-row-cable", "dumbbell-row",
                    "hip-thrust-barbell", "glute-bridge-barbell",
                ]
                if discAvoid.contains(exerciseID) {
                    return ([.lumbarAxialCompression], "Elevated disc & sciatic loading risk")
                }
            }
        case .shoulders:
            let impingementConds: Set<String> = ["Impingement", "Overhead pain", "Swimmer's shoulder"]
            if !conditions.isDisjoint(with: impingementConds) && exerciseID == "lateral-raise" {
                return ([.overheadShoulderLoad], "May aggravate shoulder impingement")
            }
        case .wristsElbows:
            if conditions.contains("Tennis / golfer's elbow") {
                let elbowAvoid: Set<String> = [
                    "hammer-curl-dumbbell", "hammer-curl-cable",
                    "bicep-curl-cable", "bicep-curl-machine",
                ]
                if elbowAvoid.contains(exerciseID) {
                    return ([.elbowFlexionShear], "Repetitive gripping & elbow tendon load")
                }
            }
        case .anklesFeet:
            if conditions.contains("Plantar fasciitis") || conditions.contains("Achilles tendonitis") {
                if exerciseID == "deadlift-barbell" || exerciseID == "sumo-deadlift-barbell" {
                    return ([.ankleDorsiflexionAchilles], "Heavy standing load through foot arch & Achilles")
                }
            }
        case .knees, .hipsGroin, .neckTraps:
            break
        }
        return nil
    }

    private static func defaultCautionReasonKey(for area: InjuryArea) -> String {
        switch area {
        case .lowerBack: return "Keep torso braced & avoid rounding your lower back"
        case .shoulders: return "Use pain-free range & avoid flaring elbows"
        case .wristsElbows: return "Use neutral grip & light controlled tempo"
        case .anklesFeet: return "Use flat stable footing & stay pain-free"
        case .knees: return "Control depth & stop if knee discomfort appears"
        case .hipsGroin: return "Narrow stance or shorten range if hips pinch"
        case .neckTraps: return "Keep neck neutral & avoid shrugging"
        }
    }

    // MARK: - Muscle-Group & Pattern Matched Safe Replacement Engine

    public static func isEquipmentAllowed(_ def: ExerciseDefinition, env: TrainingEnvironment) -> Bool {
        switch env {
        case .fullGym:
            return true
        case .homeDumbbells:
            return ["Dumbbell", "Bodyweight", "Outdoor / Treadmill"].contains(def.equipment)
        case .bodyweightOnly:
            return ["Bodyweight", "Outdoor / Treadmill"].contains(def.equipment)
        }
    }

    public static func muscleFamily(for muscle: MuscleGroup) -> Set<MuscleGroup> {
        switch muscle {
        case .upperBack, .lats, .rearDelts:
            return [.upperBack, .lats, .rearDelts]
        case .chest, .frontDelts, .middleDelts, .triceps:
            return [.chest, .frontDelts, .middleDelts, .triceps]
        case .biceps, .forearms:
            return [.biceps, .forearms]
        case .quadriceps, .glutes, .abductors, .adductors:
            return [.quadriceps, .glutes, .abductors, .adductors]
        case .hamstrings:
            return [.hamstrings, .glutes, .calves]
        case .calves:
            return [.calves, .hamstrings, .glutes]
        case .abs, .lowerBack:
            return [.abs, .glutes]
        case .cardio:
            return [.cardio]
        case .neck, .olympic, .fullBody, .other:
            return [muscle, .fullBody, .abs]
        }
    }

    public static func findSafeReplacement(
        for original: ExerciseDefinition?,
        profile: InjuryProfile,
        equipment: TrainingEnvironment,
        usedIDs: Set<String>,
        catalog: [ExerciseDefinition]
    ) -> ExerciseDefinition? {
        let lookup = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
        let affectedAreas: [InjuryArea] = {
            guard let original else { return profile.activeAreas }
            let assessment = assess(original, against: profile)
            return assessment.affectedAreas.isEmpty ? profile.activeAreas : assessment.affectedAreas
        }()

        let curatedIDs = affectedAreas.flatMap(\.safeReplacementCandidates) + profile.activeAreas.flatMap(\.safeReplacementCandidates)
        var seenCurated = Set<String>()
        let curatedDefs: [ExerciseDefinition] = curatedIDs.compactMap { id in
            guard seenCurated.insert(id).inserted else { return nil }
            return lookup[id]
        }

        func search(allowCaution: Bool) -> ExerciseDefinition? {
            let maxAllowed: InjuryRiskLevel = allowCaution ? .caution : .safe

            func isEligible(_ def: ExerciseDefinition) -> Bool {
                !def.isMobilityOrWarmup
                    && !usedIDs.contains(def.id)
                    && isEquipmentAllowed(def, env: equipment)
                    && assess(def, against: profile).riskLevel <= maxAllowed
            }

            if let orig = original {
                // Tier 1: Curated safe replacement matching exact muscleGroup & kind
                if let t1 = curatedDefs.first(where: { isEligible($0) && $0.muscleGroup == orig.muscleGroup && $0.kind == orig.kind }) {
                    return t1
                }
                // Tier 2: Any catalog exercise matching exact muscleGroup & kind (prefer Machine / Cable for joint support)
                let sameMuscleSameKind = catalog.filter { isEligible($0) && $0.muscleGroup == orig.muscleGroup && $0.kind == orig.kind }
                if let supported = sameMuscleSameKind.first(where: { $0.equipment == "Machine" || $0.equipment == "Cable" }) ?? sameMuscleSameKind.first {
                    return supported
                }
                // Tier 2b: Same exact muscleGroup across strength/reps
                if orig.kind != .cardio {
                    let sameMuscleNonCardio = catalog.filter { isEligible($0) && $0.muscleGroup == orig.muscleGroup && $0.kind != .cardio }
                    if let t2b = sameMuscleNonCardio.first(where: { $0.equipment == "Machine" || $0.equipment == "Cable" }) ?? sameMuscleNonCardio.first {
                        return t2b
                    }
                }
                // Tier 3: Same anatomical muscle family & compatible kind
                let family = muscleFamily(for: orig.muscleGroup)
                if let t3Curated = curatedDefs.first(where: {
                    isEligible($0)
                        && family.contains($0.muscleGroup)
                        && ($0.kind == orig.kind || (orig.kind != .cardio && $0.kind != .cardio))
                }) {
                    return t3Curated
                }
                let t3Catalog = catalog.filter {
                    isEligible($0)
                        && family.contains($0.muscleGroup)
                        && ($0.kind == orig.kind || (orig.kind != .cardio && $0.kind != .cardio))
                }
                if let supported = t3Catalog.first(where: { $0.equipment == "Machine" || $0.equipment == "Cable" }) ?? t3Catalog.first {
                    return supported
                }
                // Tier 4a: Curated / catalog matching kind
                if let t4Curated = curatedDefs.first(where: { isEligible($0) && $0.kind == orig.kind }) {
                    return t4Curated
                }
                if let t4SameKind = catalog.first(where: { isEligible($0) && $0.kind == orig.kind }) {
                    return t4SameKind
                }
            }

            // Tier 4b: Curated safe fallback, then safe core/abs, then any safe non-mobility exercise
            if let curatedAny = curatedDefs.first(where: { isEligible($0) }) {
                return curatedAny
            }
            if let safeCore = catalog.first(where: { isEligible($0) && $0.muscleGroup == .abs }) {
                return safeCore
            }
            return catalog.first(where: { isEligible($0) })
        }

        return search(allowCaution: false) ?? search(allowCaution: true)
    }
}
