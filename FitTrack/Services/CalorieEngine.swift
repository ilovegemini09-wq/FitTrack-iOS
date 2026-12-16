import Foundation

// MARK: - Calorie Calculation Types

public enum CalorieSourceTier: String, Equatable, Sendable {
    case tier1ActiveEnergy = "Apple Health Active Energy"
    case tier2HeartRateKeytel = "Heart Rate (Keytel)"
    case tier3EstimatedMET = "Estimated (MET + Steps)"

    public var localizedTitle: String {
        L10n.string(rawValue)
    }

    public var badgeLabel: String {
        switch self {
        case .tier1ActiveEnergy: return L10n.string("Apple Health")
        case .tier2HeartRateKeytel: return L10n.string("Heart Rate")
        case .tier3EstimatedMET: return L10n.string("Estimated")
        }
    }
}

public struct BiometricProfileInput: Equatable, Sendable {
    public let gender: BiologicalSexOption
    public let ageYears: Int
    public let heightCm: Double
    public let weightKg: Double
    public let activityLevel: ActivityLevel

    public init(
        gender: BiologicalSexOption = .notSpecified,
        ageYears: Int = 30,
        heightCm: Double = 172.0,
        weightKg: Double = 75.0,
        activityLevel: ActivityLevel = .moderatelyActive
    ) {
        self.gender = gender
        self.ageYears = max(10, min(120, ageYears))
        self.heightCm = max(100, min(250, heightCm))
        self.weightKg = max(30, min(300, weightKg))
        self.activityLevel = activityLevel
    }

    public static func resolve(
        profile: UserProfile,
        bodyweightEntries: [BodyweightEntry],
        healthMetrics: HealthKitBodyMeasurements,
        asOf referenceDate: Date = Date()
    ) -> BiometricProfileInput {
        let gender: BiologicalSexOption = {
            if profile.overrides.genderOverridden || profile.gender != .notSpecified {
                return profile.gender
            }
            return healthMetrics.gender ?? .notSpecified
        }()

        let ageYears: Int = {
            if let age = profile.effectiveAge(asOf: referenceDate) {
                return age
            }
            if let dob = healthMetrics.dateOfBirth {
                let years = Calendar(identifier: .gregorian).dateComponents([.year], from: dob, to: referenceDate).year ?? 30
                return max(10, min(120, years))
            }
            return 30
        }()

        let heightCm: Double = {
            if let h = profile.heightCm, h > 0 {
                return h
            }
            if let h = healthMetrics.heightCm, h > 0 {
                return h
            }
            return 172.0
        }()

        let weightKg: Double = {
            if let w = profile.currentWeightKg, w > 0 {
                return w
            }
            if let latest = bodyweightEntries.sorted(by: { $0.date > $1.date }).first?.weightKg, latest > 0 {
                return latest
            }
            if let w = healthMetrics.weightKg, w > 0 {
                return w
            }
            return 75.0
        }()

        return BiometricProfileInput(
            gender: gender,
            ageYears: ageYears,
            heightCm: heightCm,
            weightKg: weightKg,
            activityLevel: profile.activityLevel
        )
    }
}

public struct WorkoutCalorieEstimate: Equatable, Sendable {
    public let workoutId: String
    public let caloriesKcal: Double
    public let tier: CalorieSourceTier
    public let metUsed: Double?
    public let averageHeartRateBpm: Double?

    public init(
        workoutId: String,
        caloriesKcal: Double,
        tier: CalorieSourceTier,
        metUsed: Double? = nil,
        averageHeartRateBpm: Double? = nil
    ) {
        self.workoutId = workoutId
        self.caloriesKcal = caloriesKcal
        self.tier = tier
        self.metUsed = metUsed
        self.averageHeartRateBpm = averageHeartRateBpm
    }
}

public struct DailyCalorieSummary: Equatable, Sendable {
    public let dateKey: String
    public let bmrKcal: Double
    public let tdeeKcal: Double
    public let activeKcal: Double
    public let workoutKcal: Double
    public let stepDistanceKcal: Double
    public let totalEstimatedKcal: Double
    public let tier: CalorieSourceTier

    public init(
        dateKey: String,
        bmrKcal: Double,
        tdeeKcal: Double,
        activeKcal: Double,
        workoutKcal: Double,
        stepDistanceKcal: Double,
        totalEstimatedKcal: Double,
        tier: CalorieSourceTier
    ) {
        self.dateKey = dateKey
        self.bmrKcal = bmrKcal
        self.tdeeKcal = tdeeKcal
        self.activeKcal = activeKcal
        self.workoutKcal = workoutKcal
        self.stepDistanceKcal = stepDistanceKcal
        self.totalEstimatedKcal = totalEstimatedKcal
        self.tier = tier
    }
}

// MARK: - 3-Tier Calorie Engine

public enum CalorieEngine: Sendable {
    public static let maxTrackedWorkoutDurationSec: Int = 4 * 3600

    // MARK: - Mifflin-St Jeor BMR & TDEE

    public static func computeBMR(biometrics: BiometricProfileInput) -> Double {
        let base = 10.0 * biometrics.weightKg + 6.25 * biometrics.heightCm - 5.0 * Double(biometrics.ageYears)
        let offset: Double = switch biometrics.gender {
        case .male: 5.0
        case .female: -161.0
        case .other, .notSpecified: -78.0
        }
        return max(800.0, (base + offset).rounded())
    }

    public static func computeTDEE(biometrics: BiometricProfileInput) -> Double {
        (computeBMR(biometrics: biometrics) * biometrics.activityLevel.multiplier).rounded()
    }

    // MARK: - Tier 2: Keytel Heart-Rate Formula

    public static func computeKeytelCalories(
        gender: BiologicalSexOption,
        ageYears: Int,
        weightKg: Double,
        averageHeartRateBpm: Double,
        durationSeconds: Int
    ) -> Double {
        guard averageHeartRateBpm.isFinite, averageHeartRateBpm >= 40, durationSeconds > 0 else {
            return 0
        }
        let minutes = Double(durationSeconds) / 60.0
        let age = Double(max(10, ageYears))
        let weight = max(30.0, weightKg)
        let hr = averageHeartRateBpm

        let maleRatePerMin = (-55.0969 + (0.6309 * hr) + (0.1988 * weight) + (0.2017 * age)) / 4.184
        let femaleRatePerMin = (-20.4022 + (0.4472 * hr) - (0.1263 * weight) + (0.074 * age)) / 4.184

        let kcalPerMin: Double = switch gender {
        case .male: maleRatePerMin
        case .female: femaleRatePerMin
        case .other, .notSpecified: (maleRatePerMin + femaleRatePerMin) / 2.0
        }

        return max(0, (kcalPerMin * minutes).rounded())
    }

    // MARK: - Tier 3: Dynamic MET & Step/Distance Fallback

    /// Scales MET dynamically by logged RPE (~3.5 light, ~5.0 moderate RPE 6–7, ~6.0 heavy compound RPE 8+),
    /// with structural fallback when RPE is not logged.
    public static func computeDynamicMET(
        for session: WorkoutSession,
        exercises: [ExerciseDefinition]
    ) -> Double {
        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })

        var rpeValues: [Double] = []
        var workingSetCount = 0
        var highIntensitySetCount = 0
        var cardioSetCount = 0
        var totalCardioDistanceKm = 0.0
        var totalCardioDurationSec = 0

        for log in session.exercises {
            let def = exMap[log.exerciseId]
            let isCardio = def?.kind == .cardio

            for workoutSet in log.sets where workoutSet.completed {
                if isCardio {
                    cardioSetCount += 1
                    totalCardioDistanceKm += max(0, workoutSet.distanceKm ?? 0)
                    totalCardioDurationSec += max(0, workoutSet.durationSec ?? 0)
                    if let rpe = workoutSet.rpe, rpe.isFinite, rpe > 0 {
                        rpeValues.append(rpe)
                    }
                    continue
                }

                guard workoutSet.setType != .warmup else { continue }
                workingSetCount += 1
                if workoutSet.setType == .failure || workoutSet.setType == .drop || workoutSet.setType == .superset {
                    highIntensitySetCount += 1
                }
                if let rpe = workoutSet.rpe, rpe.isFinite, rpe > 0 {
                    rpeValues.append(rpe)
                }
            }
        }

        // Pure cardio workout without RPE -> pace-scaled cardio MET
        if workingSetCount == 0 && cardioSetCount > 0 && rpeValues.isEmpty {
            if totalCardioDistanceKm > 0 && totalCardioDurationSec > 0 {
                let speedKmh = totalCardioDistanceKm / (Double(totalCardioDurationSec) / 3600.0)
                if speedKmh >= 10.0 { return 9.8 }
                if speedKmh >= 7.5 { return 7.5 }
                return 5.5
            }
            return 6.0
        }

        if !rpeValues.isEmpty {
            let avgRPE = rpeValues.reduce(0, +) / Double(rpeValues.count)
            if avgRPE < 6.0 {
                return 3.5
            } else if avgRPE < 8.0 {
                return 5.0
            } else {
                return 6.0
            }
        }

        // Fallback when no RPE is logged
        if workingSetCount == 0 {
            return 3.5
        }
        let highRatio = Double(highIntensitySetCount) / Double(workingSetCount)
        if highRatio >= 0.35 {
            return 6.0
        }
        return 5.0
    }

    public static func estimateWorkoutBurn(
        session: WorkoutSession,
        exercises: [ExerciseDefinition],
        biometrics: BiometricProfileInput,
        healthMetrics: WorkoutHealthMetrics?
    ) -> WorkoutCalorieEstimate {
        // Tier 1: Apple Watch / Tracker Active Energy
        if let activeKcal = healthMetrics?.activeEnergyKcal, activeKcal.isFinite, activeKcal > 0 {
            return WorkoutCalorieEstimate(
                workoutId: session.id,
                caloriesKcal: activeKcal.rounded(),
                tier: .tier1ActiveEnergy,
                metUsed: nil,
                averageHeartRateBpm: healthMetrics?.averageHeartRateBpm
            )
        }

        let completedSets = AnalyticsEngine.computeWorkoutCompletedSets(session)
        let rawActiveDurationSec = session.durationSec > 0
            ? session.durationSec
            : max(0, completedSets * 150)
        let activeDurationSec = min(Self.maxTrackedWorkoutDurationSec, rawActiveDurationSec)

        // Tier 2: Heart-Rate Keytel Formula
        if let avgHR = healthMetrics?.averageHeartRateBpm, avgHR.isFinite, avgHR >= 40, activeDurationSec > 0 {
            let kcal = computeKeytelCalories(
                gender: biometrics.gender,
                ageYears: biometrics.ageYears,
                weightKg: biometrics.weightKg,
                averageHeartRateBpm: avgHR,
                durationSeconds: activeDurationSec
            )
            if kcal > 0 {
                return WorkoutCalorieEstimate(
                    workoutId: session.id,
                    caloriesKcal: kcal,
                    tier: .tier2HeartRateKeytel,
                    metUsed: nil,
                    averageHeartRateBpm: avgHR
                )
            }
        }

        // Tier 3: iPhone-Only Dynamic MET & ACSM / Manual Cardio Fallback
        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        var hasCardioSetWithMetrics = false
        var hasCompletedCardio = false
        var hasCompletedStrengthOrReps = false

        for log in session.exercises {
            let def = exMap[log.exerciseId]
            let isCardio = def?.kind == .cardio
            for s in log.sets where s.completed {
                if isCardio {
                    hasCompletedCardio = true
                    if (s.caloriesKcal ?? 0) > 0 || (s.inclinePercent ?? 0) > 0 || (s.durationSec ?? 0) > 0 || (s.distanceKm ?? 0) > 0 {
                        hasCardioSetWithMetrics = true
                    }
                } else if s.setType != .warmup {
                    hasCompletedStrengthOrReps = true
                }
            }
        }

        if hasCardioSetWithMetrics || (hasCompletedCardio && hasCompletedStrengthOrReps) {
            var cardioKcal = 0.0
            var cardioDurationSec = 0
            var strengthLogs: [WorkoutExerciseLog] = []
            var strengthWorkingSets = 0

            for log in session.exercises {
                let def = exMap[log.exerciseId]
                if def?.kind == .cardio {
                    for s in log.sets where s.completed {
                        cardioDurationSec += max(0, s.durationSec ?? 0)
                        if let setKcal = CardioMetricsEngine.estimateCaloriesForCardioSet(
                            s,
                            exercise: def,
                            explicitGait: log.cardioGait,
                            biometrics: biometrics
                        ) {
                            cardioKcal += setKcal
                        }
                    }
                } else {
                    let completedNonWarmup = log.sets.filter { $0.completed && $0.setType != .warmup }
                    if !completedNonWarmup.isEmpty {
                        strengthWorkingSets += completedNonWarmup.count
                        strengthLogs.append(log)
                    }
                }
            }

            var strengthKcal = 0.0
            if !strengthLogs.isEmpty {
                let remainingSec = max(0, activeDurationSec - cardioDurationSec)
                let minPlausibleStrengthSec = strengthWorkingSets * 45
                let strengthSec = remainingSec >= minPlausibleStrengthSec
                    ? remainingSec
                    : max(remainingSec, strengthWorkingSets * 90)
                let strengthSession = WorkoutSession(
                    id: session.id,
                    title: session.title,
                    date: session.date,
                    startedAt: session.startedAt,
                    durationSec: strengthSec,
                    exercises: strengthLogs,
                    note: session.note
                )
                let strengthMET = computeDynamicMET(for: strengthSession, exercises: exercises)
                strengthKcal = strengthMET * biometrics.weightKg * (Double(strengthSec) / 3600.0)
            }

            let totalKcal = max(0, (cardioKcal + strengthKcal).rounded())
            if totalKcal > 0 || hasCompletedStrengthOrReps {
                return WorkoutCalorieEstimate(
                    workoutId: session.id,
                    caloriesKcal: totalKcal,
                    tier: .tier3EstimatedMET,
                    metUsed: nil,
                    averageHeartRateBpm: nil
                )
            }
        }

        let met = computeDynamicMET(for: session, exercises: exercises)
        let hours = Double(activeDurationSec) / 3600.0
        let kcal = max(0, (met * biometrics.weightKg * hours).rounded())
        return WorkoutCalorieEstimate(
            workoutId: session.id,
            caloriesKcal: kcal,
            tier: .tier3EstimatedMET,
            metUsed: met,
            averageHeartRateBpm: nil
        )
    }

    public static func estimateStepDistanceBurn(
        steps: Double?,
        distanceKm: Double?,
        loggedCardioDistanceKm: Double,
        biometrics: BiometricProfileInput
    ) -> Double {
        let effectiveDistanceKm: Double = {
            if let dist = distanceKm, dist.isFinite, dist > 0 {
                return max(0, dist - max(0, loggedCardioDistanceKm))
            }
            if let steps, steps.isFinite, steps > 0 {
                // Stride length approx 0.415 * heightCm (in meters)
                let strideMeters = (biometrics.heightCm / 100.0) * 0.415
                let derivedKm = (steps * strideMeters) / 1000.0
                return max(0, derivedKm - max(0, loggedCardioDistanceKm))
            }
            return 0
        }()

        guard effectiveDistanceKm > 0 else { return 0 }
        // Net walking/running energy cost ~ 0.65 kcal per kg per km
        return (0.65 * biometrics.weightKg * effectiveDistanceKm).rounded()
    }

    // MARK: - Daily Calorie Summary (Zero Double-Counting)

    public static func computeDailySummary(
        dateKey: String,
        workouts: [WorkoutSession],
        exercises: [ExerciseDefinition],
        biometrics: BiometricProfileInput,
        dailySnapshot: HealthKitDailySnapshot,
        workoutMetricsByID: [String: WorkoutHealthMetrics]
    ) -> DailyCalorieSummary {
        let bmr = computeBMR(biometrics: biometrics)
        let tdee = computeTDEE(biometrics: biometrics)

        let todaysWorkouts = workouts.filter { $0.date == dateKey }

        // Tier 1: HealthKit daily activeEnergyBurned matches Apple Fitness directly,
        // topped up with any FitTrack workouts today that have no HealthKit active energy recorded.
        if dailySnapshot.dateKey == dateKey,
           let hkActive = dailySnapshot.activeEnergyKcal,
           hkActive.isFinite,
           hkActive > 0 {
            var recordedHKWorkoutKcal = 0.0
            var unrecordedFitTrackKcal = 0.0
            for session in todaysWorkouts {
                if let recorded = workoutMetricsByID[session.id]?.activeEnergyKcal,
                   recorded.isFinite,
                   recorded > 0 {
                    recordedHKWorkoutKcal += recorded
                } else {
                    let est = estimateWorkoutBurn(
                        session: session,
                        exercises: exercises,
                        biometrics: biometrics,
                        healthMetrics: workoutMetricsByID[session.id]
                    )
                    unrecordedFitTrackKcal += est.caloriesKcal
                }
            }
            let totalActive = (hkActive + unrecordedFitTrackKcal).rounded()
            let totalWorkout = (recordedHKWorkoutKcal + unrecordedFitTrackKcal).rounded()
            let nonWorkoutActive = max(0, hkActive - recordedHKWorkoutKcal).rounded()
            return DailyCalorieSummary(
                dateKey: dateKey,
                bmrKcal: bmr,
                tdeeKcal: tdee,
                activeKcal: totalActive,
                workoutKcal: totalWorkout,
                stepDistanceKcal: nonWorkoutActive,
                totalEstimatedKcal: (bmr + totalActive).rounded(),
                tier: .tier1ActiveEnergy
            )
        }

        // Tier 2 / Tier 3: Sum today's workout burn + net step/distance expenditure
        var totalWorkoutKcal = 0.0
        var usedHeartRateTier = false
        var loggedCardioDistanceKm = 0.0

        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })

        for session in todaysWorkouts {
            let est = estimateWorkoutBurn(
                session: session,
                exercises: exercises,
                biometrics: biometrics,
                healthMetrics: workoutMetricsByID[session.id]
            )
            totalWorkoutKcal += est.caloriesKcal
            if est.tier == .tier2HeartRateKeytel {
                usedHeartRateTier = true
            }

            for log in session.exercises {
                // Off-body treadmill sessions (countTowardDailySteps == true) were not captured by phone sensors,
                // so do not subtract their distance from everyday CoreMotion walking distance.
                if exMap[log.exerciseId]?.kind == .cardio && log.countTowardDailySteps != true {
                    for workoutSet in log.sets where workoutSet.completed {
                        loggedCardioDistanceKm += max(0, workoutSet.distanceKm ?? 0)
                    }
                }
            }
        }

        let sensorStepsForBurn: Double? = if dailySnapshot.source == .loggedWorkout {
            nil
        } else if let sensor = dailySnapshot.sensorSteps {
            sensor
        } else if dailySnapshot.treadmillSteps != nil {
            nil
        } else {
            dailySnapshot.steps
        }

        let stepDistKcal: Double = if dailySnapshot.dateKey == dateKey {
            estimateStepDistanceBurn(
                steps: sensorStepsForBurn,
                distanceKm: dailySnapshot.walkingRunningDistanceKm,
                loggedCardioDistanceKm: loggedCardioDistanceKm,
                biometrics: biometrics
            )
        } else {
            0
        }

        let activeKcal = (totalWorkoutKcal + stepDistKcal).rounded()
        let tier: CalorieSourceTier = usedHeartRateTier ? .tier2HeartRateKeytel : .tier3EstimatedMET

        return DailyCalorieSummary(
            dateKey: dateKey,
            bmrKcal: bmr,
            tdeeKcal: tdee,
            activeKcal: activeKcal,
            workoutKcal: totalWorkoutKcal.rounded(),
            stepDistanceKcal: stepDistKcal,
            totalEstimatedKcal: (bmr + activeKcal).rounded(),
            tier: tier
        )
    }
}
