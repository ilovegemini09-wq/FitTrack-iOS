import Foundation

// MARK: - Treadmill & Cardio Step / Calorie Estimation Engine

public enum TreadmillEstimationMethod: String, Equatable, Sendable {
    case distanceAndTime
    case caloriesInvertedACSM
    case distanceOnly
    case caloriesOnly
    case timeOnly

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .distanceAndTime:
            return L10n.string("Distance + Time + Incline", locale: locale)
        case .caloriesInvertedACSM:
            return L10n.string("Treadmill Calories (Inverse ACSM)", locale: locale)
        case .distanceOnly:
            return L10n.string("Distance + Incline", locale: locale)
        case .caloriesOnly:
            return L10n.string("Calories + Incline", locale: locale)
        case .timeOnly:
            return L10n.string("Duration + Incline", locale: locale)
        }
    }
}

public struct TreadmillSetEstimate: Equatable, Sendable {
    public let steps: Int
    public let cadenceSpm: Int
    public let stepLengthMeters: Double
    public let derivedSpeedKmh: Double
    public let derivedDistanceKm: Double
    public let estimatedActiveKcal: Double
    public let estimatedGrossKcal: Double
    public let gait: CardioGait
    public let method: TreadmillEstimationMethod
    public let usesDefaultHeight: Bool
    public let usesDefaultWeight: Bool

    public init(
        steps: Int,
        cadenceSpm: Int,
        stepLengthMeters: Double,
        derivedSpeedKmh: Double,
        derivedDistanceKm: Double,
        estimatedActiveKcal: Double,
        estimatedGrossKcal: Double,
        gait: CardioGait,
        method: TreadmillEstimationMethod,
        usesDefaultHeight: Bool,
        usesDefaultWeight: Bool
    ) {
        self.steps = steps
        self.cadenceSpm = cadenceSpm
        self.stepLengthMeters = stepLengthMeters
        self.derivedSpeedKmh = derivedSpeedKmh
        self.derivedDistanceKm = derivedDistanceKm
        self.estimatedActiveKcal = estimatedActiveKcal
        self.estimatedGrossKcal = estimatedGrossKcal
        self.gait = gait
        self.method = method
        self.usesDefaultHeight = usesDefaultHeight
        self.usesDefaultWeight = usesDefaultWeight
    }
}

public enum CardioMetricsEngine: Sendable {
    private static let treadmillExerciseIDs: Set<String> = [
        "incline-treadmill-walk",
        "walk",
        "outdoor-running",
    ]

    private static let excludedKeywords: [String] = [
        "cycl", "bike", "row", "elliptical", "swim", "stair", "ski",
    ]

    private static let treadmillKeywords: [String] = [
        "treadmill", "walk", "run", "jog", "incline", "sprint", "hike",
    ]

    public static func supportsTreadmillMetrics(for exercise: ExerciseDefinition?) -> Bool {
        guard let exercise, exercise.kind == .cardio else { return false }
        if treadmillExerciseIDs.contains(exercise.id) {
            return true
        }
        let haystack = "\(exercise.name) \(exercise.equipment)".lowercased()
        for excluded in excludedKeywords where haystack.contains(excluded) {
            return false
        }
        for keyword in treadmillKeywords where haystack.contains(keyword) {
            return true
        }
        return false
    }

    /// True only for indoor off-body treadmill exercises whose steps/distance are NOT reliably
    /// captured by iPhone/Apple Watch outdoor motion sensors.
    public static func defaultsToOffBodyTreadmill(for exercise: ExerciseDefinition?) -> Bool {
        guard let exercise, exercise.kind == .cardio else { return false }
        if exercise.id == "incline-treadmill-walk" { return true }
        if exercise.id == "outdoor-running" || exercise.id == "walk" { return false }
        let haystack = "\(exercise.name) \(exercise.equipment)".lowercased()
        return haystack.contains("treadmill")
    }

    public static func defaultGait(for exercise: ExerciseDefinition?) -> CardioGait {
        guard let exercise else { return .walking }
        if exercise.id == "outdoor-running" {
            return .running
        }
        let lower = exercise.name.lowercased()
        if lower.contains("run") || lower.contains("jog") || lower.contains("sprint") {
            return .running
        }
        return .walking
    }

    public static func resolvedGait(
        for exercise: ExerciseDefinition?,
        explicit: CardioGait?,
        speedKmh: Double?
    ) -> CardioGait {
        if let explicit {
            return explicit
        }
        if let exercise {
            let lower = exercise.name.lowercased()
            if exercise.id == "outdoor-running" || lower.contains("run") || lower.contains("jog") || lower.contains("sprint") {
                return .running
            }
            if exercise.id == "incline-treadmill-walk" || exercise.id == "walk" || lower.contains("walk") {
                return .walking
            }
        }
        if let speedKmh, speedKmh.isFinite, speedKmh >= 7.2 {
            return .running
        }
        return defaultGait(for: exercise)
    }

    public static func computeACSMCalories(
        speedMPerMin: Double,
        inclinePercent: Double,
        weightKg: Double,
        durationMinutes: Double,
        gait: CardioGait
    ) -> (activeKcal: Double, grossKcal: Double) {
        let grade = max(0.0, min(40.0, inclinePercent.isFinite ? inclinePercent : 0.0)) / 100.0
        let w = max(30.0, min(300.0, weightKg.isFinite ? weightKg : 75.0))
        let v = max(0.0, speedMPerMin.isFinite ? speedMPerMin : 0.0)
        let t = max(0.0, durationMinutes.isFinite ? durationMinutes : 0.0)
        guard v > 0, t > 0 else { return (0, 0) }

        let vo2Net: Double
        switch gait {
        case .walking:
            vo2Net = (0.1 * v) + (1.8 * v * grade)
        case .running:
            vo2Net = (0.2 * v) + (0.9 * v * grade)
        }
        let vo2Gross = vo2Net + 3.5
        let activeKcal = max(0.0, vo2Net * w * 0.005 * t)
        let grossKcal = max(0.0, vo2Gross * w * 0.005 * t)
        return (activeKcal, grossKcal)
    }

    public static func stepLengthMeters(
        speedMPerSec: Double,
        inclinePercent: Double,
        heightCm: Double,
        gender: BiologicalSexOption,
        gait: CardioGait
    ) -> Double {
        let h = max(1.0, min(2.5, (heightCm.isFinite ? heightCm : 172.0) / 100.0))
        let g = max(0.0, min(0.40, (inclinePercent.isFinite ? inclinePercent : 0.0) / 100.0))
        let sexFactor: Double = switch gender {
        case .male: 0.415
        case .female: 0.413
        case .other, .notSpecified: 0.414
        }

        switch gait {
        case .walking:
            let v = max(0.4, min(2.5, speedMPerSec.isFinite ? speedMPerSec : 1.35))
            let flat = sexFactor * h * pow(v / 1.35, 0.42)
            let gradeFactor = max(0.78, 1.0 - 0.75 * g)
            return max(0.35, min(1.10, flat * gradeFactor))
        case .running:
            let v = max(1.5, min(6.5, speedMPerSec.isFinite ? speedMPerSec : 2.68))
            let flat = 0.56 * (sexFactor / 0.414) * h * pow(v / 2.68, 0.72)
            let gradeFactor = max(0.75, 1.0 - 1.10 * g)
            return max(0.55, min(1.85, flat * gradeFactor))
        }
    }

    public static func estimateSet(
        _ set: WorkoutSet,
        exercise: ExerciseDefinition?,
        explicitGait: CardioGait?,
        biometrics: BiometricProfileInput,
        hasCustomHeight: Bool = true,
        hasCustomWeight: Bool = true
    ) -> TreadmillSetEstimate? {
        guard supportsTreadmillMetrics(for: exercise) else { return nil }

        let distKm = (set.distanceKm.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }) ?? 0
        let durSec = (set.durationSec.flatMap { $0 > 0 ? $0 : nil }) ?? 0
        let manualKcal = (set.caloriesKcal.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }) ?? 0
        let incline = max(0.0, min(40.0, (set.inclinePercent.flatMap { $0.isFinite ? $0 : nil }) ?? 0))

        guard distKm > 0 || durSec > 0 || manualKcal > 0 else { return nil }

        let grade = incline / 100.0
        let w = max(30.0, min(300.0, biometrics.weightKg))

        let method: TreadmillEstimationMethod
        let resolvedDistanceMeters: Double
        let resolvedDurationMinutes: Double
        let resolvedSpeedMPerSec: Double
        let gait: CardioGait

        if distKm > 0 && durSec > 0 {
            method = .distanceAndTime
            resolvedDistanceMeters = distKm * 1000.0
            resolvedDurationMinutes = Double(durSec) / 60.0
            resolvedSpeedMPerSec = resolvedDistanceMeters / Double(durSec)
            let kmh = resolvedSpeedMPerSec * 3.6
            gait = resolvedGait(for: exercise, explicit: explicitGait, speedKmh: kmh)
        } else if manualKcal > 0 && durSec > 0 {
            method = .caloriesInvertedACSM
            resolvedDurationMinutes = Double(durSec) / 60.0
            let vo2 = manualKcal / (w * 0.005 * resolvedDurationMinutes)
            let vo2Net = vo2 <= 4.5 ? vo2 : (vo2 - 3.5)

            // Determine gait from explicit preference, exercise name, or inferred intensity
            let preliminaryGait: CardioGait = {
                if let explicitGait { return explicitGait }
                if let exercise {
                    let lower = exercise.name.lowercased()
                    if exercise.id == "outdoor-running" || lower.contains("run") || lower.contains("jog") || lower.contains("sprint") {
                        return .running
                    }
                    if exercise.id == "incline-treadmill-walk" || exercise.id == "walk" || lower.contains("walk") {
                        return .walking
                    }
                }
                let walkMaxVO2 = 134.0 * (0.1 + 1.8 * grade)
                return vo2Net > walkMaxVO2 ? .running : .walking
            }()
            gait = preliminaryGait

            let vMPerMin: Double
            switch gait {
            case .walking:
                let raw = max(1.5, vo2Net) / (0.1 + 1.8 * grade)
                vMPerMin = max(24.0, min(134.0, raw))
            case .running:
                let raw = max(5.0, vo2Net) / (0.2 + 0.9 * grade)
                vMPerMin = max(96.0, min(360.0, raw))
            }
            resolvedSpeedMPerSec = vMPerMin / 60.0
            resolvedDistanceMeters = vMPerMin * resolvedDurationMinutes
        } else if distKm > 0 {
            method = .distanceOnly
            gait = resolvedGait(for: exercise, explicit: explicitGait, speedKmh: nil)
            resolvedSpeedMPerSec = gait == .running ? 2.68 : 1.35
            resolvedDistanceMeters = distKm * 1000.0
            resolvedDurationMinutes = (resolvedDistanceMeters / resolvedSpeedMPerSec) / 60.0
        } else if manualKcal > 0 {
            method = .caloriesOnly
            gait = resolvedGait(for: exercise, explicit: explicitGait, speedKmh: nil)
            resolvedSpeedMPerSec = gait == .running ? 2.68 : 1.35
            let vMPerMin = resolvedSpeedMPerSec * 60.0
            let (_, grossPerMin) = computeACSMCalories(
                speedMPerMin: vMPerMin,
                inclinePercent: incline,
                weightKg: w,
                durationMinutes: 1.0,
                gait: gait
            )
            let safeRate = max(1.0, grossPerMin)
            resolvedDurationMinutes = manualKcal / safeRate
            resolvedDistanceMeters = vMPerMin * resolvedDurationMinutes
        } else {
            method = .timeOnly
            gait = resolvedGait(for: exercise, explicit: explicitGait, speedKmh: nil)
            resolvedSpeedMPerSec = gait == .running ? 2.68 : 1.35
            resolvedDurationMinutes = Double(durSec) / 60.0
            resolvedDistanceMeters = resolvedSpeedMPerSec * Double(durSec)
        }

        let stepLen = stepLengthMeters(
            speedMPerSec: resolvedSpeedMPerSec,
            inclinePercent: incline,
            heightCm: biometrics.heightCm,
            gender: biometrics.gender,
            gait: gait
        )
        let steps = (resolvedDistanceMeters / stepLen).clampedInt(min: 0, max: DomainBounds.maxSteps)
        let cadence = resolvedDurationMinutes > 0
            ? (Double(steps) / resolvedDurationMinutes).clampedInt(min: 0, max: DomainBounds.maxSteps)
            : 0

        let acsm = computeACSMCalories(
            speedMPerMin: resolvedSpeedMPerSec * 60.0,
            inclinePercent: incline,
            weightKg: w,
            durationMinutes: resolvedDurationMinutes,
            gait: gait
        )

        return TreadmillSetEstimate(
            steps: steps,
            cadenceSpm: cadence,
            stepLengthMeters: stepLen,
            derivedSpeedKmh: resolvedSpeedMPerSec * 3.6,
            derivedDistanceKm: resolvedDistanceMeters / 1000.0,
            estimatedActiveKcal: acsm.activeKcal.rounded(),
            estimatedGrossKcal: acsm.grossKcal.rounded(),
            gait: gait,
            method: method,
            usesDefaultHeight: !hasCustomHeight,
            usesDefaultWeight: !hasCustomWeight
        )
    }

    public static func estimateCaloriesForCardioSet(
        _ set: WorkoutSet,
        exercise: ExerciseDefinition?,
        explicitGait: CardioGait?,
        biometrics: BiometricProfileInput
    ) -> Double? {
        if let manual = set.caloriesKcal, manual.isFinite, manual > 0 {
            return manual.rounded()
        }
        if supportsTreadmillMetrics(for: exercise),
           let est = estimateSet(
               set,
               exercise: exercise,
               explicitGait: explicitGait,
               biometrics: biometrics
           ),
           est.estimatedActiveKcal > 0 {
            return est.estimatedActiveKcal.rounded()
        }
        guard let durSec = set.durationSec, durSec > 0 else { return nil }
        let hours = Double(durSec) / 3600.0
        let distKm = (set.distanceKm.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }) ?? 0
        let met: Double = {
            if distKm > 0 {
                let speedKmh = distKm / hours
                if speedKmh >= 10.0 { return 9.8 }
                if speedKmh >= 7.5 { return 7.5 }
                return 5.5
            }
            let haystack = "\(exercise?.id ?? "") \(exercise?.name ?? "")".lowercased()
            if haystack.contains("stair") { return 8.5 }
            if haystack.contains("row") { return 7.5 }
            if haystack.contains("cycl") || haystack.contains("bike") { return 7.0 }
            if haystack.contains("elliptical") { return 6.5 }
            return 6.0
        }()
        return max(0, (met * biometrics.weightKg * hours).rounded())
    }

    public static func totalEstimatedSteps(
        in log: WorkoutExerciseLog,
        exercise: ExerciseDefinition?,
        biometrics: BiometricProfileInput,
        hasCustomHeight: Bool = true,
        hasCustomWeight: Bool = true
    ) -> Int {
        guard supportsTreadmillMetrics(for: exercise) else { return 0 }
        return log.sets.reduce(0) { sum, s in
            let computed = estimateSet(
                s,
                exercise: exercise,
                explicitGait: log.cardioGait,
                biometrics: biometrics,
                hasCustomHeight: hasCustomHeight,
                hasCustomWeight: hasCustomWeight
            )?.steps ?? (s.estimatedSteps ?? 0)
            return sum.saturatingAdd(max(0, computed), max: DomainBounds.maxSteps * 10)
        }
    }

    public static func treadmillStepsByDate(
        workouts: [WorkoutSession],
        exercises: [ExerciseDefinition]
    ) -> [String: Double] {
        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        var byDate: [String: Double] = [:]

        for session in workouts {
            for log in session.exercises where log.countTowardDailySteps == true {
                guard supportsTreadmillMetrics(for: exMap[log.exerciseId]) else { continue }
                for workoutSet in log.sets where workoutSet.completed {
                    if let steps = workoutSet.estimatedSteps, steps > 0 {
                        byDate[session.date, default: 0] += Double(steps)
                    }
                }
            }
        }
        return byDate
    }
}
