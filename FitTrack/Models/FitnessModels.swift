import Foundation
import os

// MARK: - Muscle Groups (21 Anatomical + Cardio)

public enum MuscleGroup: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case chest = "Chest"
    case frontDelts = "Front delts"
    case middleDelts = "Middle delts"
    case rearDelts = "Rear delts"
    case biceps = "Biceps"
    case triceps = "Triceps"
    case forearms = "Forearms"
    case lats = "Lats"
    case upperBack = "Upper back"
    case lowerBack = "Lower back"
    case neck = "Neck"
    case abs = "Abs"
    case glutes = "Glutes"
    case hamstrings = "Hamstrings"
    case quadriceps = "Quadriceps"
    case abductors = "Abductors"
    case adductors = "Adductors"
    case calves = "Calves"
    case olympic = "Olympic"
    case fullBody = "Full-body"
    case other = "Other"
    case cardio = "Cardio"

    public var id: String { rawValue }

    public func localizedName(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(rawValue, locale: locale)
    }

    public var localizedName: String {
        localizedName(locale: AppLocalization.currentLocale)
    }

    /// The 21 anatomical / non-cardio muscle groups used in custom exercise creation.
    public static let anatomicalGroups: [MuscleGroup] = [
        .chest, .frontDelts, .middleDelts, .rearDelts,
        .biceps, .triceps, .forearms,
        .lats, .upperBack, .lowerBack, .neck, .abs,
        .glutes, .hamstrings, .quadriceps, .abductors, .adductors, .calves,
        .olympic, .fullBody, .other,
    ]

    /// All 22 groups including Cardio for exercise picker filters.
    public static let allFilterGroups: [MuscleGroup] = anatomicalGroups + [.cardio]

    public static func migrated(from raw: String) -> MuscleGroup {
        switch raw {
        case "Back": return .lats
        case "Legs": return .quadriceps
        case "Shoulders": return .middleDelts
        case "Arms": return .biceps
        case "Core": return .abs
        default:
            return MuscleGroup(rawValue: raw) ?? .other
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MuscleGroup.migrated(from: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

// MARK: - Exercise Kind & Set Type

public enum ExerciseKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case strength
    case cardio
    case reps

    public var id: String { rawValue }

    public func localizedName(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(rawValue, locale: locale)
    }

    public var localizedName: String {
        localizedName(locale: AppLocalization.currentLocale)
    }

    public var displayTitle: String {
        switch self {
        case .strength: return L10n.string("Weight & Reps")
        case .reps: return L10n.string("Reps Only (Calisthenics)")
        case .cardio: return L10n.string("Distance & Time")
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ExerciseKind(rawValue: raw) ?? .strength
    }
}

public enum SetType: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case normal
    case warmup
    case failure
    case drop
    case superset

    /// Options shown in the set-type dropdown menu during logging.
    /// `.superset` stays in the enum for backward compatibility with synced/legacy logs.
    public static let selectableCases: [SetType] = [.normal, .warmup, .failure, .drop]

    public var id: String { rawValue }

    public func localizedName(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(rawValue, locale: locale)
    }

    public var localizedName: String {
        localizedName(locale: AppLocalization.currentLocale)
    }

    public var badgeText: String? {
        switch self {
        case .normal: return nil
        case .warmup: return "W"
        case .failure: return "F"
        case .drop: return "D"
        case .superset: return "S"
        }
    }

    public var displayName: String {
        switch self {
        case .normal: return L10n.string("Normal")
        case .warmup: return L10n.string("Warm-up")
        case .failure: return L10n.string("Failure")
        case .drop: return L10n.string("Drop Set")
        case .superset: return L10n.string("Superset")
        }
    }

    public var subtitle: String {
        switch self {
        case .normal: return L10n.string("Standard working set")
        case .warmup: return L10n.string("Light prep set before working sets")
        case .failure: return L10n.string("Trained to complete muscular failure")
        case .drop: return L10n.string("Continue previous set immediately at lighter weight")
        case .superset: return L10n.string("Paired back-to-back with another exercise")
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SetType(rawValue: raw) ?? .normal
    }
}

// MARK: - Core Domain Models (100% JSON Compatible with fitness.ts)

public enum ExerciseRole: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case standard
    case warmup
    case stretch

    public var id: String { rawValue }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .standard: return L10n.string("Standard", locale: locale)
        case .warmup: return L10n.string("Warm-Up", locale: locale)
        case .stretch: return L10n.string("Stretching", locale: locale)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ExerciseRole(rawValue: raw) ?? .standard
    }
}

public struct ExerciseDefinition: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var muscleGroup: MuscleGroup
    public var secondaryMuscles: [MuscleGroup]?
    public var equipment: String
    public var kind: ExerciseKind
    public var isCustom: Bool?
    public var isUnilateral: Bool?
    public var youtubeUrl: String?
    public var instructions: [String]?
    public var role: ExerciseRole?
    public var stressTags: [BiomechanicalStress]?

    public init(
        id: String,
        name: String,
        muscleGroup: MuscleGroup,
        secondaryMuscles: [MuscleGroup]? = nil,
        equipment: String,
        kind: ExerciseKind,
        isCustom: Bool? = nil,
        isUnilateral: Bool? = nil,
        youtubeUrl: String? = nil,
        instructions: [String]? = nil,
        role: ExerciseRole? = nil,
        stressTags: [BiomechanicalStress]? = nil
    ) {
        self.id = id
        self.name = name
        self.muscleGroup = muscleGroup
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.kind = kind
        self.isCustom = isCustom
        self.isUnilateral = isUnilateral
        self.youtubeUrl = youtubeUrl
        self.instructions = instructions
        self.role = role
        self.stressTags = stressTags
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case muscleGroup
        case secondaryMuscles
        case equipment
        case kind
        case isCustom
        case isUnilateral
        case youtubeUrl
        case instructions
        case role
        case stressTags
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.muscleGroup = try container.decode(MuscleGroup.self, forKey: .muscleGroup)
        self.secondaryMuscles = try container.decodeIfPresent([MuscleGroup].self, forKey: .secondaryMuscles)
        self.equipment = try container.decode(String.self, forKey: .equipment)
        self.kind = try container.decode(ExerciseKind.self, forKey: .kind)
        self.isCustom = try container.decodeIfPresent(Bool.self, forKey: .isCustom)
        self.isUnilateral = try container.decodeIfPresent(Bool.self, forKey: .isUnilateral)
        self.youtubeUrl = try container.decodeIfPresent(String.self, forKey: .youtubeUrl)
        self.instructions = try container.decodeIfPresent([String].self, forKey: .instructions)
        self.role = try container.decodeIfPresent(ExerciseRole.self, forKey: .role)
        if container.contains(.stressTags), !(try container.decodeNil(forKey: .stressTags)) {
            let rawTags = (try? container.decode([String].self, forKey: .stressTags)) ?? []
            let valid = Set(rawTags.compactMap { BiomechanicalStress(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines)) })
            self.stressTags = BiomechanicalStress.allCases.filter { valid.contains($0) }
        } else {
            self.stressTags = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(muscleGroup, forKey: .muscleGroup)
        try container.encodeIfPresent(secondaryMuscles, forKey: .secondaryMuscles)
        try container.encode(equipment, forKey: .equipment)
        try container.encode(kind, forKey: .kind)
        try container.encodeIfPresent(isCustom, forKey: .isCustom)
        try container.encodeIfPresent(isUnilateral, forKey: .isUnilateral)
        try container.encodeIfPresent(youtubeUrl, forKey: .youtubeUrl)
        try container.encodeIfPresent(instructions, forKey: .instructions)
        try container.encodeIfPresent(role, forKey: .role)
        try container.encodeIfPresent(stressTags, forKey: .stressTags)
    }

    public var resolvedRole: ExerciseRole { role ?? .standard }

    public var isMobilityOrWarmup: Bool { resolvedRole != .standard }
}

public enum CardioGait: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case walking
    case running

    public var id: String { rawValue }

    public func localizedName(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .walking: return L10n.string("Walk", locale: locale)
        case .running: return L10n.string("Run", locale: locale)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CardioGait(rawValue: raw) ?? .walking
    }
}

public struct WorkoutSet: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var weightKg: Double
    public var reps: Int
    public var distanceKm: Double?
    public var durationSec: Int?
    public var rpe: Double?
    public var setType: SetType?
    public var completed: Bool
    public var inclinePercent: Double?
    public var caloriesKcal: Double?
    public var estimatedSteps: Int?

    public init(
        id: String,
        weightKg: Double,
        reps: Int,
        distanceKm: Double? = nil,
        durationSec: Int? = nil,
        rpe: Double? = nil,
        setType: SetType? = nil,
        completed: Bool,
        inclinePercent: Double? = nil,
        caloriesKcal: Double? = nil,
        estimatedSteps: Int? = nil
    ) {
        self.id = id
        self.weightKg = weightKg
        self.reps = reps
        self.distanceKm = distanceKm
        self.durationSec = durationSec
        self.rpe = rpe
        self.setType = setType
        self.completed = completed
        self.inclinePercent = inclinePercent
        self.caloriesKcal = caloriesKcal
        self.estimatedSteps = estimatedSteps
    }
}

public struct WorkoutExerciseLog: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var exerciseId: String
    public var note: String?
    public var restSec: Int?
    public var sets: [WorkoutSet]
    public var cardioGait: CardioGait?
    public var countTowardDailySteps: Bool?

    public init(
        id: String,
        exerciseId: String,
        note: String? = nil,
        restSec: Int? = nil,
        sets: [WorkoutSet],
        cardioGait: CardioGait? = nil,
        countTowardDailySteps: Bool? = nil
    ) {
        self.id = id
        self.exerciseId = exerciseId
        self.note = note
        self.restSec = restSec
        self.sets = sets
        self.cardioGait = cardioGait
        self.countTowardDailySteps = countTowardDailySteps
    }
}

public struct WorkoutSession: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var date: String // YYYY-MM-DD
    public var startedAt: String // ISO timestamp
    public var durationSec: Int
    public var exercises: [WorkoutExerciseLog]
    public var note: String?

    public init(
        id: String,
        title: String,
        date: String,
        startedAt: String,
        durationSec: Int,
        exercises: [WorkoutExerciseLog],
        note: String? = nil
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.startedAt = startedAt
        self.durationSec = durationSec
        self.exercises = exercises
        self.note = note
    }
}

public struct BodyweightEntry: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var date: String // YYYY-MM-DD
    public var weightKg: Double
    public var note: String?

    public init(id: String, date: String, weightKg: Double, note: String? = nil) {
        self.id = id
        self.date = date
        self.weightKg = weightKg
        self.note = note
    }
}

public struct MeasurementEntry: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var date: String // YYYY-MM-DD
    public var chestCm: Double?
    public var waistCm: Double?
    public var hipsCm: Double?
    public var armCm: Double?
    public var thighCm: Double?
    public var neckCm: Double?

    public init(
        id: String,
        date: String,
        chestCm: Double? = nil,
        waistCm: Double? = nil,
        hipsCm: Double? = nil,
        armCm: Double? = nil,
        thighCm: Double? = nil,
        neckCm: Double? = nil
    ) {
        self.id = id
        self.date = date
        self.chestCm = chestCm
        self.waistCm = waistCm
        self.hipsCm = hipsCm
        self.armCm = armCm
        self.thighCm = thighCm
        self.neckCm = neckCm
    }
}

public struct UserGoals: Codable, Equatable, Hashable, Sendable {
    public var weeklyWorkouts: Int
    public var weeklyVolumeKg: Double
    public var targetBodyweightKg: Double
    public var startBodyweightKg: Double

    public init(
        weeklyWorkouts: Int = 4,
        weeklyVolumeKg: Double = 24000,
        targetBodyweightKg: Double = 73.5,
        startBodyweightKg: Double = 76.8
    ) {
        self.weeklyWorkouts = weeklyWorkouts
        self.weeklyVolumeKg = weeklyVolumeKg
        self.targetBodyweightKg = targetBodyweightKg
        self.startBodyweightKg = startBodyweightKg
    }
}

public struct AppData: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var exportedAt: String?
    public var exercises: [ExerciseDefinition]
    public var workouts: [WorkoutSession]
    public var bodyweight: [BodyweightEntry]
    public var measurements: [MeasurementEntry]
    public var goals: UserGoals

    public init(
        schemaVersion: Int = 1,
        exportedAt: String? = nil,
        exercises: [ExerciseDefinition],
        workouts: [WorkoutSession],
        bodyweight: [BodyweightEntry],
        measurements: [MeasurementEntry],
        goals: UserGoals
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.exercises = exercises
        self.workouts = workouts
        self.bodyweight = bodyweight
        self.measurements = measurements
        self.goals = goals
    }
}

// MARK: - JSON Validation, Migration & Backup Serialization

public enum AppDataValidator {
    public enum ValidationError: LocalizedError, Equatable {
        case emptyInput
        case invalidJSON
        case rootMustBeObject
        case missingWorkouts
        case missingBodyweight
        case missingMeasurements
        case invalidWorkoutRecord

        public var errorDescription: String? {
            switch self {
            case .emptyInput:
                return L10n.string("Backup JSON is empty.")
            case .invalidJSON:
                return L10n.string("Invalid JSON syntax. Please check the file contents.")
            case .rootMustBeObject:
                return L10n.string("Backup root must be a JSON object.")
            case .missingWorkouts:
                return L10n.string("Missing required \"workouts\" array in backup.")
            case .missingBodyweight:
                return L10n.string("Missing required \"bodyweight\" array in backup.")
            case .missingMeasurements:
                return L10n.string("Missing required \"measurements\" array in backup.")
            case .invalidWorkoutRecord:
                return L10n.string("One or more workout records are missing required fields (id, date, exercises).")
            }
        }
    }

    public static func validateAndParse(_ rawText: String) -> Result<AppData, ValidationError> {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else {
            return .failure(.emptyInput)
        }

        let rawObject: Any
        do {
            rawObject = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            return .failure(.invalidJSON)
        }

        guard var root = rawObject as? [String: Any] else {
            return .failure(.rootMustBeObject)
        }

        guard let rawWorkouts = root["workouts"] as? [[String: Any]] else {
            return .failure(.missingWorkouts)
        }
        guard root["bodyweight"] is [[String: Any]] else {
            return .failure(.missingBodyweight)
        }
        guard root["measurements"] is [[String: Any]] else {
            return .failure(.missingMeasurements)
        }

        for w in rawWorkouts {
            guard w["id"] is String, w["date"] is String, w["exercises"] is [[String: Any]] else {
                return .failure(.invalidWorkoutRecord)
            }
        }

        if root["schemaVersion"] == nil {
            root["schemaVersion"] = 1
        }
        if (root["exercises"] as? [[String: Any]])?.isEmpty ?? true {
            root["exercises"] = (try? JSONSerialization.jsonObject(
                with: JSONEncoder().encode(SeedData.defaultExercises)
            )) ?? []
        }
        if root["goals"] == nil {
            root["goals"] = [
                "weeklyWorkouts": 4,
                "weeklyVolumeKg": 24000,
                "targetBodyweightKg": 73.5,
                "startBodyweightKg": 76.8,
            ]
        }

        let normalizedJSONData: Data
        let decoded: AppData
        do {
            normalizedJSONData = try JSONSerialization.data(withJSONObject: root, options: [])
            decoded = try JSONDecoder().decode(AppData.self, from: normalizedJSONData)
        } catch {
            Logger(subsystem: "com.minh.fittrack.native", category: "AppDataValidator")
                .error("AppData validation decode failed: \(String(describing: error), privacy: .public)")
            return .failure(.invalidJSON)
        }

        return .success(migrate(decoded))
    }

    public static func migrate(_ appData: AppData) -> AppData {
        var result = appData
        result.schemaVersion = 1
        result.exercises = (appData.exercises.isEmpty ? SeedData.defaultExercises : appData.exercises)
            .map { ex in
                var updated = ex
                if let sec = ex.secondaryMuscles {
                    var seen = Set<MuscleGroup>()
                    let filtered = sec.filter { m in
                        m != ex.muscleGroup && seen.insert(m).inserted
                    }
                    updated.secondaryMuscles = filtered.isEmpty ? nil : filtered
                }
                if ex.id == "hanging-leg-raise" && ex.kind == .strength {
                    updated.kind = .reps
                }
                return updated
            }

        result.workouts = result.workouts.map { session in
            var s = session
            s.durationSec = min(86_400 * 7, max(0, s.durationSec))
            s.exercises = s.exercises.map { log in
                var l = log
                l.sets = l.sets.map { ws in
                    var w = ws
                    w.weightKg = w.weightKg.clamped(to: 0...DomainBounds.maxWeightKg)
                    w.reps = min(DomainBounds.maxReps, max(0, w.reps))
                    if let d = w.distanceKm { w.distanceKm = d.clamped(to: 0...DomainBounds.maxDistanceKm) }
                    if let dur = w.durationSec { w.durationSec = min(DomainBounds.maxDurationSec, max(0, dur)) }
                    if let inc = w.inclinePercent { w.inclinePercent = inc.clamped(to: 0...DomainBounds.maxInclinePercent) }
                    if let cal = w.caloriesKcal { w.caloriesKcal = cal.clamped(to: 0...DomainBounds.maxManualCaloriesKcal) }
                    if let steps = w.estimatedSteps { w.estimatedSteps = min(DomainBounds.maxSteps, max(0, steps)) }
                    return w
                }
                return l
            }
            return s
        }

        result.bodyweight = result.bodyweight.map { entry in
            var e = entry
            e.weightKg = e.weightKg.clamped(to: DomainBounds.minBodyweightKg...DomainBounds.maxBodyweightKg, fallback: 70)
            return e
        }

        if result.goals.weeklyWorkouts <= 0 { result.goals.weeklyWorkouts = 4 }
        if result.goals.weeklyVolumeKg <= 0 { result.goals.weeklyVolumeKg = 24000 }
        if result.goals.targetBodyweightKg <= 0 { result.goals.targetBodyweightKg = 73.5 }
        if result.goals.startBodyweightKg <= 0 { result.goals.startBodyweightKg = 76.8 }

        return result
    }

    public static func serializeBackupJSON(_ data: AppData) throws -> String {
        var payload = data
        payload.schemaVersion = 1
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        payload.exportedAt = iso.string(from: Date())

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let encoded = try encoder.encode(payload)
        return String(decoding: encoded, as: UTF8.self)
    }

    public static func serializeCompactJSON(_ data: AppData) throws -> String {
        let encoder = JSONEncoder()
        let encoded = try encoder.encode(data)
        return String(decoding: encoded, as: UTF8.self)
    }
}
