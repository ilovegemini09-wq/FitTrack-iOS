import Foundation

// MARK: - Dynamic Plan Adaptation & 8-Week Projection

public struct AdaptedProgramResult: Equatable, Sendable {
    public let program: WorkoutProgram
    public let swappedExercisesCount: Int
    public let gentleLoadAdjustedCount: Int
    public let swappedDayIDs: Set<String>
    public let activeInjuryAreas: [InjuryArea]
    public let sensitivityMode: InjurySensitivityMode

    public init(
        program: WorkoutProgram,
        swappedExercisesCount: Int = 0,
        gentleLoadAdjustedCount: Int = 0,
        swappedDayIDs: Set<String> = [],
        activeInjuryAreas: [InjuryArea] = [],
        sensitivityMode: InjurySensitivityMode = .avoidAggravating
    ) {
        self.program = program
        self.swappedExercisesCount = swappedExercisesCount
        self.gentleLoadAdjustedCount = gentleLoadAdjustedCount
        self.swappedDayIDs = swappedDayIDs
        self.activeInjuryAreas = activeInjuryAreas
        self.sensitivityMode = sensitivityMode
    }

    public var hasInjuryAdaptations: Bool {
        !activeInjuryAreas.isEmpty && (swappedExercisesCount > 0 || gentleLoadAdjustedCount > 0)
    }

    public var totalInjuryModifications: Int {
        swappedExercisesCount + gentleLoadAdjustedCount
    }
}

public struct ProjectionPoint: Identifiable, Equatable, Sendable {
    public var id: Int { week }
    public let week: Int
    public let value: Double
    public let milestoneKey: String?

    public init(week: Int, value: Double, milestoneKey: String? = nil) {
        self.week = week
        self.value = value
        self.milestoneKey = milestoneKey
    }
}

public struct PlanProjection: Equatable, Sendable {
    public enum Mode: String, Equatable, Sendable {
        case weightLoss
        case leanGain
        case strengthAndConsistency
    }

    public let mode: Mode
    public let points: [ProjectionPoint]
    public let currentWeightKg: Double?
    public let projectedWeek8WeightKg: Double?
    public let targetWeightKg: Double?
    public let estimatedGoalDate: Date?
    public let weeklyWorkouts: Int
    public let minutesPerSession: Int
    public let totalEightWeekSessions: Int
    public let estimatedWeeklyActiveKcal: Int
    public let projectedStrengthGainPercent: Int

    public init(
        mode: Mode,
        points: [ProjectionPoint],
        currentWeightKg: Double?,
        projectedWeek8WeightKg: Double?,
        targetWeightKg: Double?,
        estimatedGoalDate: Date?,
        weeklyWorkouts: Int,
        minutesPerSession: Int,
        totalEightWeekSessions: Int,
        estimatedWeeklyActiveKcal: Int,
        projectedStrengthGainPercent: Int
    ) {
        self.mode = mode
        self.points = points
        self.currentWeightKg = currentWeightKg
        self.projectedWeek8WeightKg = projectedWeek8WeightKg
        self.targetWeightKg = targetWeightKg
        self.estimatedGoalDate = estimatedGoalDate
        self.weeklyWorkouts = weeklyWorkouts
        self.minutesPerSession = minutesPerSession
        self.totalEightWeekSessions = totalEightWeekSessions
        self.estimatedWeeklyActiveKcal = estimatedWeeklyActiveKcal
        self.projectedStrengthGainPercent = projectedStrengthGainPercent
    }
}

public enum ProgramPersonalizer: Sendable {
    public static func adapt(
        _ baseProgram: WorkoutProgram,
        for survey: OnboardingSurveyInput?,
        injuryProfile: InjuryProfile? = nil
    ) -> AdaptedProgramResult {
        let effectiveInjury: InjuryProfile? = {
            if let injuryProfile {
                return injuryProfile.isActive ? injuryProfile : nil
            }
            if let surveyInjury = survey?.injuryProfile, surveyInjury.isActive {
                return surveyInjury
            }
            return nil
        }()

        let equipment = survey?.equipment ?? baseProgram.requiredEquipment
        let targetDays = max(2, min(6, survey?.daysPerWeek ?? baseProgram.daysPerWeek))
        let targetMinutes = max(30, min(120, survey?.minutesPerSession ?? baseProgram.minutesPerSession))
        let focusMuscles = survey?.effectiveFocusMuscles ?? []
        let experienceLevel = survey?.experienceLevel ?? baseProgram.level
        let includeMobility = survey?.includeWarmupAndCooldown ?? false

        let exerciseByID = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })

        // 1. Exact Weekly Day Count
        var adaptedDays = adaptDayCount(
            baseDays: baseProgram.days,
            programId: baseProgram.id,
            goal: baseProgram.goal,
            targetDays: targetDays,
            equipment: equipment,
            focusMuscles: focusMuscles,
            exerciseByID: exerciseByID
        )

        // 2. Session Length & Experience Scaling
        adaptedDays = adaptedDays.map { day in
            scaleDayForDurationAndLevel(
                day,
                targetMinutes: targetMinutes,
                experienceLevel: experienceLevel,
                equipment: equipment,
                focusMuscles: focusMuscles,
                exerciseByID: exerciseByID
            )
        }

        // 2.5 Equipment Compatibility Pass (ensures alternates match user's equipment)
        if equipment != .fullGym && baseProgram.requiredEquipment != equipment {
            adaptedDays = adaptedDays.map { day in
                var updatedDay = day
                var usedIDs = Set(day.prescriptions.map(\.exerciseId))
                updatedDay.prescriptions = day.prescriptions.enumerated().map { idx, rx in
                    guard let def = exerciseByID[rx.exerciseId],
                          !isEquipmentAllowed(def, env: equipment) else {
                        return rx
                    }
                    if let replacement = findEquipmentCompatibleReplacement(
                        for: def,
                        equipment: equipment,
                        usedIDs: usedIDs
                    ) {
                        usedIDs.remove(rx.exerciseId)
                        usedIDs.insert(replacement.id)
                        var copy = rx
                        copy.exerciseId = replacement.id
                        copy.id = "\(day.id)-\(replacement.id)-\(idx)"
                        return copy
                    }
                    return rx
                }
                return updatedDay
            }
        }

        // 3. Injury Safety Pass
        var swappedCount = 0
        var gentleCount = 0
        var swappedDayIDs: Set<String> = []

        if let injury = effectiveInjury, injury.isActive {
            let contraindicatedIDs = injury.activeAreas.reduce(into: Set<String>()) { acc, area in
                acc.formUnion(area.contraindicatedExerciseIDs)
            }

            adaptedDays = adaptedDays.map { day in
                var updatedDay = day
                var usedIDs = Set(day.prescriptions.map(\.exerciseId))
                var dayModified = false

                updatedDay.prescriptions = day.prescriptions.enumerated().map { idx, rx in
                    guard contraindicatedIDs.contains(rx.exerciseId) else { return rx }

                    switch injury.sensitivityMode {
                    case .avoidAggravating:
                        let matchingArea = injury.activeAreas.first { $0.contraindicatedExerciseIDs.contains(rx.exerciseId) }
                        if let replacement = findSafeReplacement(
                            for: rx.exerciseId,
                            matchingArea: matchingArea,
                            allAreas: injury.activeAreas,
                            contraindicatedIDs: contraindicatedIDs,
                            equipment: equipment,
                            usedIDs: usedIDs,
                            exerciseByID: exerciseByID
                        ) {
                            usedIDs.remove(rx.exerciseId)
                            usedIDs.insert(replacement.id)
                            var copy = rx
                            copy.exerciseId = replacement.id
                            copy.id = "\(day.id)-\(replacement.id)-\(idx)"
                            if replacement.kind == .cardio {
                                copy.restSec = 0
                                if copy.targetDurationMin == nil {
                                    copy.targetDurationMin = 15
                                    copy.repRange = "15 min"
                                    copy.sets = 1
                                }
                            } else {
                                if copy.targetDurationMin != nil {
                                    copy.targetDurationMin = nil
                                    copy.sets = max(3, copy.sets)
                                    copy.repRange = "10–15"
                                }
                                if copy.restSec == 0 {
                                    copy.restSec = 60
                                }
                            }
                            swappedCount += 1
                            dayModified = true
                            return copy
                        }
                        var copy = rx
                        let def = exerciseByID[rx.exerciseId]
                        if def?.kind != .cardio {
                            copy.sets = max(2, rx.sets - 1)
                        }
                        copy.targetRPE = min(rx.targetRPE ?? 7.5, 7.5)
                        copy.noteKey = "Gentle load: control tempo & stay pain-free"
                        gentleCount += 1
                        dayModified = true
                        return copy

                    case .gentleLoad:
                        var copy = rx
                        let def = exerciseByID[rx.exerciseId]
                        if def?.kind != .cardio {
                            copy.sets = max(2, rx.sets - 1)
                        }
                        copy.targetRPE = min(rx.targetRPE ?? 7.5, 7.5)
                        copy.noteKey = "Gentle load: control tempo & stay pain-free"
                        gentleCount += 1
                        dayModified = true
                        return copy
                    }
                }

                if dayModified {
                    swappedDayIDs.insert(updatedDay.id)
                }
                return updatedDay
            }
        }

        // 4. Muscle-Matched & Injury-Safe Warm-Up / Cool-Down Phases + Honest Time Estimate
        adaptedDays = adaptedDays.map { day in
            var updatedDay = day
            let mainOnly = updatedDay.prescriptions.filter { $0.resolvedPhase == .main }
            if includeMobility {
                let mobility = MobilityPrescriptionBuilder.buildMobilityPhases(
                    for: mainOnly,
                    dayId: updatedDay.id,
                    targetMinutes: targetMinutes,
                    equipment: equipment,
                    injuryProfile: effectiveInjury,
                    exerciseByID: exerciseByID
                )
                updatedDay.prescriptions = mobility.warmup + mainOnly + mobility.cooldown
            } else {
                updatedDay.prescriptions = mainOnly
            }
            updatedDay.estimatedMinutes = MobilityPrescriptionBuilder.estimateDayMinutes(
                prescriptions: updatedDay.prescriptions,
                exerciseByID: exerciseByID
            )
            return updatedDay
        }

        var adaptedProgram = baseProgram
        adaptedProgram.days = adaptedDays
        adaptedProgram.daysPerWeek = targetDays
        adaptedProgram.scheduleBadgeKey = "\(targetDays) days/wk"
        adaptedProgram.minutesPerSession = targetMinutes
        adaptedProgram.supportedDayCounts = [targetDays]

        return AdaptedProgramResult(
            program: adaptedProgram,
            swappedExercisesCount: swappedCount,
            gentleLoadAdjustedCount: gentleCount,
            swappedDayIDs: swappedDayIDs,
            activeInjuryAreas: effectiveInjury?.activeAreas ?? [],
            sensitivityMode: effectiveInjury?.sensitivityMode ?? .avoidAggravating
        )
    }

    // MARK: - Eight-Week Projection

    public static func buildEightWeekProjection(
        for survey: OnboardingSurveyInput,
        adaptedProgram: WorkoutProgram,
        referenceDate: Date = Date()
    ) -> PlanProjection {
        let weeks = 8
        let weeklyWorkouts = max(2, adaptedProgram.daysPerWeek)
        let minutesPerSession = max(30, adaptedProgram.minutesPerSession)
        let totalSessions = weeklyWorkouts * weeks

        let weightFactor = max(0.75, min(1.4, (survey.currentWeightKg ?? 70.0) / 70.0))
        let goalMultiplier: Double = switch adaptedProgram.goal {
        case .fatLossRecomp: 7.2
        case .glutesAndToning: 6.2
        case .muscleBuilding: 6.0
        }
        let weeklyActiveKcal = Int(((Double(weeklyWorkouts * minutesPerSession) * goalMultiplier * weightFactor) / 10.0).rounded() * 10.0)
        let durationBonus = minutesPerSession >= 90 ? 4 : (minutesPerSession >= 55 ? 2 : 0)
        let strengthGainPct = min(32, 12 + weeklyWorkouts * 2 + durationBonus)

        if let current = survey.currentWeightKg,
           let target = survey.targetWeightKg,
           current.isFinite, target.isFinite,
           current > 30, target > 30,
           abs(target - current) >= 0.4 {
            let isLoss = target < current
            let totalDelta = abs(target - current)
            let weeklyRate = isLoss ? min(0.55, max(0.25, totalDelta / 10.0)) : min(0.28, max(0.15, totalDelta / 12.0))
            let signedRate = isLoss ? -weeklyRate : weeklyRate
            let projectedWeek8Raw = current + signedRate * 8.0
            let projectedWeek8 = isLoss ? max(target, projectedWeek8Raw) : min(target, projectedWeek8Raw)
            let roundedWeek8 = (projectedWeek8 * 10.0).rounded() / 10.0

            let points: [ProjectionPoint] = [0, 2, 4, 6, 8].map { wk in
                let fraction = Double(wk) / 8.0
                let eased = 1.0 - pow(1.0 - fraction, 1.12)
                let val = ((current + (roundedWeek8 - current) * eased) * 10.0).rounded() / 10.0
                let milestone: String? = switch wk {
                case 2: "Wk 2: Momentum"
                case 4: "Wk 4: Visible Changes"
                case 8: "Wk 8: Goal Milestone"
                default: nil
                }
                return ProjectionPoint(week: wk, value: val, milestoneKey: milestone)
            }

            let weeksToGoal = ceil(totalDelta / max(0.01, weeklyRate)).clampedInt(min: 4, max: 36, fallback: 8)
            let goalDate = Calendar(identifier: .gregorian).date(byAdding: .day, value: weeksToGoal * 7, to: referenceDate)

            return PlanProjection(
                mode: isLoss ? .weightLoss : .leanGain,
                points: points,
                currentWeightKg: (current * 10.0).rounded() / 10.0,
                projectedWeek8WeightKg: roundedWeek8,
                targetWeightKg: (target * 10.0).rounded() / 10.0,
                estimatedGoalDate: goalDate,
                weeklyWorkouts: weeklyWorkouts,
                minutesPerSession: minutesPerSession,
                totalEightWeekSessions: totalSessions,
                estimatedWeeklyActiveKcal: weeklyActiveKcal,
                projectedStrengthGainPercent: strengthGainPct
            )
        }

        let points: [ProjectionPoint] = [0, 2, 4, 6, 8].map { wk in
            let gain = Double(strengthGainPct) * (Double(wk) / 8.0)
            let milestone: String? = switch wk {
            case 2: "Wk 2: Momentum"
            case 4: "Wk 4: Visible Changes"
            case 8: "Wk 8: New Baseline"
            default: nil
            }
            return ProjectionPoint(week: wk, value: (100.0 + gain).rounded(), milestoneKey: milestone)
        }

        return PlanProjection(
            mode: .strengthAndConsistency,
            points: points,
            currentWeightKg: survey.currentWeightKg,
            projectedWeek8WeightKg: nil,
            targetWeightKg: survey.targetWeightKg,
            estimatedGoalDate: nil,
            weeklyWorkouts: weeklyWorkouts,
            minutesPerSession: minutesPerSession,
            totalEightWeekSessions: totalSessions,
            estimatedWeeklyActiveKcal: weeklyActiveKcal,
            projectedStrengthGainPercent: strengthGainPct
        )
    }

    // MARK: - Internal Helpers

    private static func isEquipmentAllowed(_ def: ExerciseDefinition, env: TrainingEnvironment) -> Bool {
        switch env {
        case .fullGym:
            return true
        case .homeDumbbells:
            return ["Dumbbell", "Bodyweight", "Outdoor / Treadmill"].contains(def.equipment)
        case .bodyweightOnly:
            return ["Bodyweight", "Outdoor / Treadmill"].contains(def.equipment)
        }
    }

    private static func adaptDayCount(
        baseDays: [ProgramDay],
        programId: String,
        goal: ProgramGoal,
        targetDays: Int,
        equipment: TrainingEnvironment,
        focusMuscles: Set<MuscleGroup>,
        exerciseByID: [String: ExerciseDefinition]
    ) -> [ProgramDay] {
        guard !baseDays.isEmpty else { return [] }

        if targetDays == baseDays.count {
            return baseDays
        }

        if targetDays < baseDays.count {
            let trimmed = Array(baseDays.prefix(targetDays)).enumerated().map { idx, day in
                var copy = day
                copy.dayNumber = idx + 1
                return copy
            }
            return trimmed
        }

        var result = baseDays

        // Special clean expansion for Push / Pull / Legs 3d -> 6d
        if programId == "program-ppl-3d6d" && targetDays == 6 && baseDays.count == 3 {
            let extraSuffixes = ["B", "B", "B"]
            for (offset, baseDay) in baseDays.enumerated() {
                var copy = baseDay
                let nextNum = 4 + offset
                copy.id = "ppl-day-\(nextNum)"
                copy.dayNumber = nextNum
                if offset == 0 {
                    copy.titleKey = "Push B · Volume & Delts"
                } else if offset == 1 {
                    copy.titleKey = "Pull B · Width & Rear Delts"
                } else {
                    copy.titleKey = "Legs B · Posterior & Core"
                }
                _ = extraSuffixes[offset]
                result.append(copy)
            }
            return result
        }

        while result.count < targetDays {
            let nextNumber = result.count + 1
            let extraDay = synthesizeExtraDay(
                dayNumber: nextNumber,
                programId: programId,
                goal: goal,
                equipment: equipment,
                focusMuscles: focusMuscles,
                exerciseByID: exerciseByID
            )
            result.append(extraDay)
        }

        return result
    }

    private static func synthesizeExtraDay(
        dayNumber: Int,
        programId: String,
        goal: ProgramGoal,
        equipment: TrainingEnvironment,
        focusMuscles: Set<MuscleGroup>,
        exerciseByID: [String: ExerciseDefinition]
    ) -> ProgramDay {
        let titleKey: String
        let focusKey: String
        switch dayNumber {
        case 4:
            titleKey = "Day 4 · Focus & Conditioning"
            focusKey = "Targeted volume, weak-point work & core"
        case 5:
            titleKey = "Day 5 · Upper & Core Balance"
            focusKey = "Upper posture, arms & core stability"
        default:
            titleKey = "Day 6 · Athletic Pump & Mobility"
            focusKey = "Joint-friendly pump, conditioning & core"
        }

        let preferredPool: [String] = switch goal {
        case .glutesAndToning:
            ["hip-thrust-barbell", "glute-bridge-dumbbell", "cable-glute-kickback", "hip-abduction-machine", "lateral-raise", "face-pull", "dead-bug", "plank", "push-up", "pull-up-bodyweight"]
        case .fatLossRecomp:
            ["goblet-squat", "incline-db-press", "dumbbell-row", "kettlebell-swing", "push-up", "pull-up-bodyweight", "plank", "dead-bug", "incline-treadmill-walk", "zone2-cycling", "outdoor-running"]
        case .muscleBuilding:
            ["incline-db-press", "chest-supported-row", "dumbbell-row", "lateral-raise", "hammer-curl-dumbbell", "tricep-pushdown", "goblet-squat", "romanian-deadlift-dumbbell", "push-up", "pull-up-bodyweight", "plank"]
        }

        var chosen: [ProgramExercisePrescription] = []
        var used = Set<String>()

        // 1) Add up to 2 exercises matching user focusMuscles
        if !focusMuscles.isEmpty {
            for def in SeedData.defaultExercises where !def.isMobilityOrWarmup && isEquipmentAllowed(def, env: equipment) {
                if focusMuscles.contains(def.muscleGroup) && !used.contains(def.id) {
                    used.insert(def.id)
                    chosen.append(
                        ProgramExercisePrescription(
                            exerciseId: def.id,
                            sets: def.kind == .cardio ? 1 : 3,
                            repRange: def.kind == .cardio ? "15 min" : "10–12",
                            restSec: def.kind == .cardio ? 0 : 90,
                            targetRPE: 8.0,
                            targetDurationMin: def.kind == .cardio ? 15 : nil
                        )
                    )
                    if chosen.count >= 2 { break }
                }
            }
        }

        // 2) Fill up to 5 exercises from goal pool
        for id in preferredPool where chosen.count < 5 {
            guard !used.contains(id), let def = exerciseByID[id], !def.isMobilityOrWarmup, isEquipmentAllowed(def, env: equipment) else { continue }
            used.insert(id)
            chosen.append(
                ProgramExercisePrescription(
                    exerciseId: id,
                    sets: def.kind == .cardio ? 1 : 3,
                    repRange: def.kind == .cardio ? "15 min" : "10–12",
                    restSec: def.kind == .cardio ? 0 : 75,
                    targetRPE: 8.0,
                    targetDurationMin: def.kind == .cardio ? 15 : nil
                )
            )
        }

        // 3) Fallback from any equipment-allowed exercise if still < 4
        if chosen.count < 4 {
            for def in SeedData.defaultExercises where !def.isMobilityOrWarmup && isEquipmentAllowed(def, env: equipment) && !used.contains(def.id) {
                used.insert(def.id)
                chosen.append(
                    ProgramExercisePrescription(
                        exerciseId: def.id,
                        sets: def.kind == .cardio ? 1 : 3,
                        repRange: def.kind == .cardio ? "15 min" : "10–12",
                        restSec: def.kind == .cardio ? 0 : 60,
                        targetRPE: 8.0,
                        targetDurationMin: def.kind == .cardio ? 15 : nil
                    )
                )
                if chosen.count >= 5 { break }
            }
        }

        return ProgramDay(
            id: "\(programId)-adapted-day-\(dayNumber)",
            dayNumber: dayNumber,
            titleKey: titleKey,
            focusKey: focusKey,
            estimatedMinutes: 45,
            prescriptions: chosen
        )
    }

    private static func scaleDayForDurationAndLevel(
        _ day: ProgramDay,
        targetMinutes: Int,
        experienceLevel: ProgramLevel,
        equipment: TrainingEnvironment,
        focusMuscles: Set<MuscleGroup>,
        exerciseByID: [String: ExerciseDefinition]
    ) -> ProgramDay {
        var copy = day
        copy.estimatedMinutes = targetMinutes

        if experienceLevel == .beginner {
            copy.prescriptions = copy.prescriptions.map { rx in
                var p = rx
                p.sets = min(3, max(1, p.sets))
                if let rpe = p.targetRPE {
                    p.targetRPE = min(7.5, rpe)
                }
                return p
            }
        }

        if targetMinutes <= 35 {
            // 30 min (Quick Express): 3 focused main lifts, tight rests (<= 60s isolations, <= 90s compound)
            copy.prescriptions = selectBalancedMainPrescriptions(
                from: copy.prescriptions,
                maxCount: 3,
                focusMuscles: focusMuscles,
                exerciseByID: exerciseByID
            )
            copy.prescriptions = copy.prescriptions.enumerated().map { idx, rx in
                var p = rx
                let kind = exerciseByID[rx.exerciseId]?.kind ?? .strength
                if kind == .cardio {
                    p.targetDurationMin = min(p.targetDurationMin ?? 10, 10)
                    p.repRange = "\(p.targetDurationMin ?? 10) min"
                    p.restSec = 0
                } else {
                    p.sets = min(3, max(2, p.sets))
                    let maxRest = idx == 0 ? 90 : 60
                    if p.restSec > maxRest { p.restSec = maxRest }
                }
                return p
            }
        } else if targetMinutes <= 52 {
            // 45 min (Focused): 4 main lifts, rest capped at 90s
            copy.prescriptions = selectBalancedMainPrescriptions(
                from: copy.prescriptions,
                maxCount: 4,
                focusMuscles: focusMuscles,
                exerciseByID: exerciseByID
            )
            copy.prescriptions = copy.prescriptions.map { rx in
                var p = rx
                let kind = exerciseByID[rx.exerciseId]?.kind ?? .strength
                if kind == .cardio {
                    p.targetDurationMin = min(p.targetDurationMin ?? 12, 12)
                    p.repRange = "\(p.targetDurationMin ?? 12) min"
                    p.restSec = 0
                } else {
                    p.sets = min(3, max(2, p.sets))
                    if p.restSec > 90 { p.restSec = 90 }
                }
                return p
            }
        } else if targetMinutes <= 74 {
            // 60 min (1-Hour Fit): 5 main lifts (~15–16 working sets), finishes inside ~55–61 min with mobility
            copy.prescriptions = selectBalancedMainPrescriptions(
                from: copy.prescriptions,
                maxCount: 5,
                focusMuscles: focusMuscles,
                exerciseByID: exerciseByID
            )
            copy.prescriptions = copy.prescriptions.map { rx in
                var p = rx
                let kind = exerciseByID[rx.exerciseId]?.kind ?? .strength
                if kind == .cardio {
                    p.targetDurationMin = min(p.targetDurationMin ?? 15, 15)
                    p.repRange = "\(p.targetDurationMin ?? 15) min"
                    p.restSec = 0
                } else {
                    p.sets = min(3, max(2, p.sets))
                    if p.restSec > 150 { p.restSec = 150 }
                }
                return p
            }
        } else if targetMinutes <= 104 {
            // 90 min (Full Volume): 7–8 main lifts, top 2 non-cardio lifts boosted to 4 sets
            if experienceLevel != .beginner {
                var boosted = 0
                copy.prescriptions = copy.prescriptions.map { rx in
                    var p = rx
                    let kind = exerciseByID[rx.exerciseId]?.kind ?? .strength
                    if kind != .cardio && boosted < 2 {
                        p.sets = max(p.sets, 4)
                        boosted += 1
                    }
                    return p
                }
            }
            appendComplementaryMainLifts(
                to: &copy.prescriptions,
                targetCount: 7,
                equipment: equipment,
                focusMuscles: focusMuscles,
                experienceLevel: experienceLevel,
                exerciseByID: exerciseByID
            )
        } else {
            // 120 min (Extended / Athlete): 8–10 main lifts, top 3 non-cardio lifts boosted to 4 sets + optional Zone 2 finisher
            let boostTarget = experienceLevel == .beginner ? 2 : 3
            var boosted = 0
            copy.prescriptions = copy.prescriptions.map { rx in
                var p = rx
                let kind = exerciseByID[rx.exerciseId]?.kind ?? .strength
                if kind != .cardio && boosted < boostTarget {
                    p.sets = max(p.sets, 4)
                    boosted += 1
                }
                return p
            }
            appendComplementaryMainLifts(
                to: &copy.prescriptions,
                targetCount: 9,
                equipment: equipment,
                focusMuscles: focusMuscles,
                experienceLevel: experienceLevel,
                exerciseByID: exerciseByID
            )
            let hasCardio = copy.prescriptions.contains { exerciseByID[$0.exerciseId]?.kind == .cardio }
            if !hasCardio {
                let cardioPool = ["incline-treadmill-walk", "zone2-cycling", "outdoor-running"]
                if let cardioDef = cardioPool.compactMap({ exerciseByID[$0] }).first(where: { isEquipmentAllowed($0, env: equipment) }) {
                    copy.prescriptions.append(
                        ProgramExercisePrescription(
                            exerciseId: cardioDef.id,
                            sets: 1,
                            repRange: "15 min",
                            restSec: 0,
                            targetRPE: nil,
                            targetDurationMin: 15,
                            noteKey: "Zone 2 aerobic pace"
                        )
                    )
                }
            }
        }

        return copy
    }

    private static func selectBalancedMainPrescriptions(
        from prescriptions: [ProgramExercisePrescription],
        maxCount: Int,
        focusMuscles: Set<MuscleGroup>,
        exerciseByID: [String: ExerciseDefinition]
    ) -> [ProgramExercisePrescription] {
        guard prescriptions.count > maxCount else { return prescriptions }
        let anchorCount = min(maxCount, min(3, max(2, maxCount - 2)))
        var kept = Array(prescriptions.prefix(anchorCount))
        var keptIDs = Set(kept.map(\.exerciseId))
        var coveredMuscles = Set(kept.compactMap { exerciseByID[$0.exerciseId]?.muscleGroup })

        let remaining = Array(prescriptions.dropFirst(anchorCount))
        let sortedRemaining = remaining.enumerated().sorted { lhs, rhs in
            let lMuscle = exerciseByID[lhs.element.exerciseId]?.muscleGroup
            let rMuscle = exerciseByID[rhs.element.exerciseId]?.muscleGroup
            let lFocus = lMuscle.map { focusMuscles.contains($0) } ?? false
            let rFocus = rMuscle.map { focusMuscles.contains($0) } ?? false
            if lFocus != rFocus { return lFocus && !rFocus }
            let lNew = lMuscle.map { !coveredMuscles.contains($0) } ?? false
            let rNew = rMuscle.map { !coveredMuscles.contains($0) } ?? false
            if lNew != rNew { return lNew && !rNew }
            return lhs.offset < rhs.offset
        }.map(\.element)

        for rx in sortedRemaining where kept.count < maxCount {
            if !keptIDs.contains(rx.exerciseId) {
                kept.append(rx)
                keptIDs.insert(rx.exerciseId)
                if let m = exerciseByID[rx.exerciseId]?.muscleGroup {
                    coveredMuscles.insert(m)
                }
            }
        }
        // Preserve original relative order from the base day
        let selectedIDs = Set(kept.map(\.id))
        return prescriptions.filter { selectedIDs.contains($0.id) }
    }

    private static func appendComplementaryMainLifts(
        to prescriptions: inout [ProgramExercisePrescription],
        targetCount: Int,
        equipment: TrainingEnvironment,
        focusMuscles: Set<MuscleGroup>,
        experienceLevel: ProgramLevel,
        exerciseByID: [String: ExerciseDefinition]
    ) {
        let finisherPool: [String] = [
            "lateral-raise", "face-pull", "plank", "dead-bug",
            "hammer-curl-dumbbell", "tricep-pushdown", "seated-calf-raise",
            "push-up", "side-plank", "rear-delt-fly-dumbbell",
        ]
        var usedIDs = Set(prescriptions.map(\.exerciseId))
        while prescriptions.count < targetCount {
            var candidateDef: ExerciseDefinition?
            if !focusMuscles.isEmpty {
                candidateDef = SeedData.defaultExercises.first { def in
                    !def.isMobilityOrWarmup
                        && !usedIDs.contains(def.id)
                        && isEquipmentAllowed(def, env: equipment)
                        && focusMuscles.contains(def.muscleGroup)
                }
            }
            if candidateDef == nil {
                for id in finisherPool where !usedIDs.contains(id) {
                    if let def = exerciseByID[id], !def.isMobilityOrWarmup, isEquipmentAllowed(def, env: equipment) {
                        candidateDef = def
                        break
                    }
                }
            }
            guard let def = candidateDef else { break }
            usedIDs.insert(def.id)
            prescriptions.append(
                ProgramExercisePrescription(
                    exerciseId: def.id,
                    sets: def.kind == .cardio ? 1 : 3,
                    repRange: def.kind == .cardio ? "12 min" : "12–15",
                    restSec: def.kind == .cardio ? 0 : 60,
                    targetRPE: experienceLevel == .beginner ? 7.5 : 8.5,
                    targetDurationMin: def.kind == .cardio ? 12 : nil
                )
            )
        }
    }

    private static func findSafeReplacement(
        for exerciseId: String,
        matchingArea: InjuryArea?,
        allAreas: [InjuryArea],
        contraindicatedIDs: Set<String>,
        equipment: TrainingEnvironment,
        usedIDs: Set<String>,
        exerciseByID: [String: ExerciseDefinition]
    ) -> ExerciseDefinition? {
        let originalDef = exerciseByID[exerciseId]
        let preferredList = matchingArea?.safeReplacementCandidates ?? allAreas.flatMap(\.safeReplacementCandidates)

        // 1. Prefer unique candidate from safeReplacementCandidates
        for candID in preferredList where !usedIDs.contains(candID) && !contraindicatedIDs.contains(candID) {
            if let def = exerciseByID[candID], isEquipmentAllowed(def, env: equipment) {
                return def
            }
        }

        // 2. Fallback: any SeedData exercise of same muscleGroup or kind that is safe + equipment-allowed
        if let orig = originalDef {
            if let sameMuscle = SeedData.defaultExercises.first(where: { def in
                !def.isMobilityOrWarmup
                    && !usedIDs.contains(def.id)
                    && !contraindicatedIDs.contains(def.id)
                    && isEquipmentAllowed(def, env: equipment)
                    && def.muscleGroup == orig.muscleGroup
            }) {
                return sameMuscle
            }
            if let sameKind = SeedData.defaultExercises.first(where: { def in
                !def.isMobilityOrWarmup
                    && !usedIDs.contains(def.id)
                    && !contraindicatedIDs.contains(def.id)
                    && isEquipmentAllowed(def, env: equipment)
                    && def.kind == orig.kind
            }) {
                return sameKind
            }
        }

        // 3. Final unique safe fallback: prefer low-impact core/abs, then any safe equipment-allowed exercise
        if let safeCore = SeedData.defaultExercises.first(where: { def in
            !def.isMobilityOrWarmup
                && !usedIDs.contains(def.id)
                && !contraindicatedIDs.contains(def.id)
                && isEquipmentAllowed(def, env: equipment)
                && def.muscleGroup == .abs
        }) {
            return safeCore
        }
        if let anySafe = SeedData.defaultExercises.first(where: { def in
            !def.isMobilityOrWarmup
                && !usedIDs.contains(def.id)
                && !contraindicatedIDs.contains(def.id)
                && isEquipmentAllowed(def, env: equipment)
        }) {
            return anySafe
        }

        return nil
    }

    private static func findEquipmentCompatibleReplacement(
        for original: ExerciseDefinition,
        equipment: TrainingEnvironment,
        usedIDs: Set<String>
    ) -> ExerciseDefinition? {
        if let sameMuscle = SeedData.defaultExercises.first(where: { def in
            !def.isMobilityOrWarmup
                && !usedIDs.contains(def.id)
                && isEquipmentAllowed(def, env: equipment)
                && def.muscleGroup == original.muscleGroup
        }) {
            return sameMuscle
        }
        return SeedData.defaultExercises.first(where: { def in
            !def.isMobilityOrWarmup
                && !usedIDs.contains(def.id)
                && isEquipmentAllowed(def, env: equipment)
                && def.kind == original.kind
        })
    }
}
