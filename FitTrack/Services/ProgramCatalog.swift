import Foundation

public enum ProgramCatalog: Sendable {
    public static var allPrograms: [WorkoutProgram] {
        ContentBundleStore.shared.programs ?? compiledAllPrograms
    }

    public static let compiledAllPrograms: [WorkoutProgram] = [
        // MARK: - 1. Upper / Lower Hypertrophy (4d)
        WorkoutProgram(
            id: "program-ul-hypertrophy-4d",
            titleKey: "Upper / Lower Hypertrophy",
            subtitleKey: "Balanced 4-day strength & hypertrophy split",
            overviewKey: "Hits every major muscle group twice weekly with heavy compounds first and stretch-mediated hypertrophy accessories after—ideal for sustainable muscle growth.",
            goal: .muscleBuilding,
            level: .intermediate,
            daysPerWeek: 4,
            scheduleBadgeKey: "4 days/wk",
            durationWeeks: 8,
            minutesPerSession: 55,
            audienceTagKey: "Men & Women",
            iconName: "figure.strengthtraining.traditional",
            requiredEquipment: .fullGym,
            supportedDayCounts: [4],
            targetFocusAreas: [.fullBody, .upperBody, .lowerAndGlutes],
            targetMuscles: [.chest, .lats, .upperBack, .frontDelts, .middleDelts, .biceps, .triceps, .quadriceps, .hamstrings, .glutes, .calves, .abs],
            days: [
                ProgramDay(
                    id: "ul-day-1",
                    dayNumber: 1,
                    titleKey: "Upper A · Strength & Chest",
                    focusKey: "Horizontal press, chest-supported pull, arms",
                    estimatedMinutes: 55,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "bench-press-barbell", sets: 3, repRange: "6–8", restSec: 180, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "chest-supported-row", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "incline-db-press", sets: 3, repRange: "8–12", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "lat-pulldown", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "lateral-raise-cable", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "tricep-pushdown", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "preacher-curl", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                    ]
                ),
                ProgramDay(
                    id: "ul-day-2",
                    dayNumber: 2,
                    titleKey: "Lower A · Quads & Strength",
                    focusKey: "Squat pattern, RDL hinge, calves & abs",
                    estimatedMinutes: 55,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "back-squat-barbell", sets: 3, repRange: "5–8", restSec: 180, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "romanian-deadlift", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "leg-press", sets: 3, repRange: "10–12", restSec: 120, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "seated-leg-curl", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "standing-calf-raise", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "hanging-leg-raise", sets: 3, repRange: "10–15", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "ul-day-3",
                    dayNumber: 3,
                    titleKey: "Upper B · Vertical & Arms",
                    focusKey: "Overhead press, pull-ups, pec & rear delt isolation",
                    estimatedMinutes: 55,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "overhead-press-dumbbell", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "pull-up-bodyweight", sets: 3, repRange: "6–10", restSec: 120, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "pec-deck", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "seated-row-cable", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "reverse-pec-deck", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "overhead-tricep-extension-cable", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "incline-curl-dumbbell", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                    ]
                ),
                ProgramDay(
                    id: "ul-day-4",
                    dayNumber: 4,
                    titleKey: "Lower B · Glutes & Unilateral",
                    focusKey: "Hip thrust, hack squat, lunges & seated calves",
                    estimatedMinutes: 55,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "hip-thrust-barbell", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "hack-squat-machine", sets: 3, repRange: "8–12", restSec: 120, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "walking-lunge-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "leg-extension", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "seated-calf-raise", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "cable-crunch", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                    ]
                ),
            ]
        ),

        // MARK: - 2. Push / Pull / Legs (3d / 6d)
        WorkoutProgram(
            id: "program-ppl-3d6d",
            titleKey: "Push / Pull / Legs",
            subtitleKey: "Repeatable 3-day or 6-day hypertrophy rotation",
            overviewKey: "Groups synergistic pushing, pulling, and lower-body muscles so joints recover smoothly. Run 3 days/week for busy schedules or 6 days/week for maximum hypertrophy.",
            goal: .muscleBuilding,
            level: .intermediate,
            daysPerWeek: 3,
            scheduleBadgeKey: "3 or 6 days/wk",
            durationWeeks: 8,
            minutesPerSession: 60,
            audienceTagKey: "Men & Women",
            iconName: "dumbbell.fill",
            requiredEquipment: .fullGym,
            supportedDayCounts: [3, 6],
            targetFocusAreas: [.upperBody, .armsAndShoulders, .fullBody],
            targetMuscles: [.chest, .frontDelts, .middleDelts, .rearDelts, .lats, .upperBack, .biceps, .triceps, .quadriceps, .hamstrings, .calves],
            days: [
                ProgramDay(
                    id: "ppl-day-1",
                    dayNumber: 1,
                    titleKey: "Push · Chest, Delts & Triceps",
                    focusKey: "Incline press, flyes, lateral delts & triceps",
                    estimatedMinutes: 60,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "incline-db-press", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "chest-press-machine", sets: 3, repRange: "8–12", restSec: 120, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "pec-deck", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "seated-shoulder-press-dumbbell", sets: 3, repRange: "8–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "lateral-raise", sets: 4, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "close-grip-bench-press", sets: 3, repRange: "8–10", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "overhead-tricep-extension-cable", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                    ]
                ),
                ProgramDay(
                    id: "ppl-day-2",
                    dayNumber: 2,
                    titleKey: "Pull · Back, Rear Delts & Biceps",
                    focusKey: "Lat width, mid-back thickness, traps & curls",
                    estimatedMinutes: 60,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "lat-pulldown", sets: 3, repRange: "8–12", restSec: 120, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "t-bar-row", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "chest-supported-row", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "straight-arm-pulldown", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "face-pull", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "shrugs-dumbbell", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "preacher-curl", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "hammer-curl-cable", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                    ]
                ),
                ProgramDay(
                    id: "ppl-day-3",
                    dayNumber: 3,
                    titleKey: "Legs · Quads, Hams & Calves",
                    focusKey: "Hack squat, RDL, split squats & calves",
                    estimatedMinutes: 60,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "hack-squat-machine", sets: 3, repRange: "8–10", restSec: 180, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "romanian-deadlift", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "bulgarian-split-squat", sets: 3, repRange: "8–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "leg-extension", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "seated-leg-curl", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "standing-calf-raise", sets: 4, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "cable-crunch", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                    ]
                ),
            ]
        ),

        // MARK: - 3. Full Body Foundations (3d)
        WorkoutProgram(
            id: "program-full-body-foundations-3d",
            titleKey: "Full Body Foundations",
            subtitleKey: "3-day full-body strength & muscle builder",
            overviewKey: "Trains all fundamental movement patterns 3 days per week with clean progression—perfect for beginners, busy lifters, or returning after a break.",
            goal: .muscleBuilding,
            level: .beginner,
            daysPerWeek: 3,
            scheduleBadgeKey: "3 days/wk",
            durationWeeks: 8,
            minutesPerSession: 50,
            audienceTagKey: "Men & Women",
            iconName: "figure.core.training",
            requiredEquipment: .fullGym,
            supportedDayCounts: [3],
            targetFocusAreas: [.fullBody],
            targetMuscles: [.quadriceps, .hamstrings, .glutes, .chest, .lats, .upperBack, .frontDelts, .middleDelts, .biceps, .triceps, .abs],
            days: [
                ProgramDay(
                    id: "fb-day-1",
                    dayNumber: 1,
                    titleKey: "Full Body A · Squat & Press",
                    focusKey: "Squat, bench press, seated row & core",
                    estimatedMinutes: 50,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "back-squat-barbell", sets: 3, repRange: "6–8", restSec: 180, targetRPE: 7.5),
                        ProgramExercisePrescription(exerciseId: "bench-press-barbell", sets: 3, repRange: "6–8", restSec: 120, targetRPE: 7.5),
                        ProgramExercisePrescription(exerciseId: "seated-row-cable", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "romanian-deadlift-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "lateral-raise", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "plank", sets: 3, repRange: "45s", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "fb-day-2",
                    dayNumber: 2,
                    titleKey: "Full Body B · Hinge & Vertical",
                    focusKey: "Deadlift, overhead press, pulldown & arms",
                    estimatedMinutes: 50,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "deadlift-barbell", sets: 3, repRange: "5–6", restSec: 180, targetRPE: 7.5),
                        ProgramExercisePrescription(exerciseId: "overhead-press", sets: 3, repRange: "6–8", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "lat-pulldown", sets: 3, repRange: "8–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "goblet-squat", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "hammer-curl-dumbbell", sets: 2, repRange: "10–12", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "tricep-pushdown", sets: 2, repRange: "10–12", restSec: 60, targetRPE: 8.5),
                    ]
                ),
                ProgramDay(
                    id: "fb-day-3",
                    dayNumber: 3,
                    titleKey: "Full Body C · Hypertrophy Balance",
                    focusKey: "Leg press, incline press, hip thrust & posture",
                    estimatedMinutes: 50,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "leg-press", sets: 3, repRange: "10–12", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "incline-db-press", sets: 3, repRange: "8–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "dumbbell-row", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "hip-thrust-barbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "face-pull", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "dead-bug", sets: 3, repRange: "12", restSec: 60, targetRPE: 8),
                    ]
                ),
            ]
        ),

        // MARK: - 4. Glute & Lower Focus + Upper Toning (4d)
        WorkoutProgram(
            id: "program-glute-lower-toning-4d",
            titleKey: "Glute & Lower Focus + Upper Toning",
            subtitleKey: "3× glute/lower frequency + sculpted upper body",
            overviewKey: "Built around glute biomechanics (bridge/thrust, hinge, abduction, and unilateral work) 3 times a week, balanced with 1 dedicated upper-body toning & posture session.",
            goal: .glutesAndToning,
            level: .allLevels,
            daysPerWeek: 4,
            scheduleBadgeKey: "4 days/wk",
            durationWeeks: 8,
            minutesPerSession: 50,
            audienceTagKey: "Women-Friendly · Lower Focus",
            iconName: "sparkles",
            requiredEquipment: .fullGym,
            supportedDayCounts: [4],
            targetFocusAreas: [.lowerAndGlutes, .upperBody],
            targetMuscles: [.glutes, .quadriceps, .hamstrings, .abductors, .adductors, .lats, .middleDelts, .rearDelts, .abs],
            recommendedGenderAffinity: .female,
            days: [
                ProgramDay(
                    id: "glute-day-1",
                    dayNumber: 1,
                    titleKey: "Glutes & Quads Sculpt",
                    focusKey: "Hip thrust, split squats, step-ups & abduction",
                    estimatedMinutes: 50,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "hip-thrust-barbell", sets: 4, repRange: "8–12", restSec: 120, targetRPE: 8.5, noteKey: "Pause 1s at top lockout"),
                        ProgramExercisePrescription(exerciseId: "bulgarian-split-squat", sets: 3, repRange: "8–10", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "step-up-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "hip-abduction-machine", sets: 3, repRange: "15–20", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "cable-glute-kickback", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "dead-bug", sets: 3, repRange: "12", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "glute-day-2",
                    dayNumber: 2,
                    titleKey: "Upper Toning & Posture",
                    focusKey: "Sculpted shoulders, back posture & toned arms",
                    estimatedMinutes: 45,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "incline-db-press", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "lat-pulldown", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "seated-row-cable", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "lateral-raise", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "reverse-pec-deck", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "tricep-kickback-dumbbell", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "concentration-curl", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8.5),
                    ]
                ),
                ProgramDay(
                    id: "glute-day-3",
                    dayNumber: 3,
                    titleKey: "Glutes & Posterior Chain",
                    focusKey: "Sumo deadlift, RDL, glute bridge & adductors",
                    estimatedMinutes: 50,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "sumo-deadlift-barbell", sets: 3, repRange: "6–8", restSec: 180, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "romanian-deadlift-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "glute-bridge-barbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "reverse-lunge-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "hip-adduction-machine", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "side-plank", sets: 3, repRange: "30s", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "glute-day-4",
                    dayNumber: 4,
                    titleKey: "Glute Pump, Upper & Core",
                    focusKey: "Metabolic glute pump, upper finishers & anti-rotation",
                    estimatedMinutes: 50,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "hip-thrust-machine", sets: 3, repRange: "12–15", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "cable-pull-through", sets: 3, repRange: "12–15", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "cable-glute-kickback", sets: 3, repRange: "15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "seated-calf-raise", sets: 3, repRange: "15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "chest-fly-cable", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "straight-arm-pulldown", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "pallof-press", sets: 3, repRange: "12", restSec: 60, targetRPE: 8),
                    ]
                ),
            ]
        ),

        // MARK: - 5. Strength + Zone 2 Conditioning (4d)
        WorkoutProgram(
            id: "program-strength-zone2-4d",
            titleKey: "Strength + Zone 2 Conditioning",
            subtitleKey: "Lean muscle retention + aerobic fat-loss engine",
            overviewKey: "Pairs compound lifting to preserve lean mass during a calorie deficit with low-impact Zone 2 cardio (incline walk, rowing, stair climber, bike) that won't crush recovery.",
            goal: .fatLossRecomp,
            level: .allLevels,
            daysPerWeek: 4,
            scheduleBadgeKey: "4 days/wk",
            durationWeeks: 8,
            minutesPerSession: 50,
            audienceTagKey: "Men & Women",
            iconName: "heart.circle.fill",
            requiredEquipment: .fullGym,
            supportedDayCounts: [4],
            targetFocusAreas: [.coreAndConditioning, .fullBody],
            targetMuscles: [.chest, .lats, .upperBack, .quadriceps, .hamstrings, .glutes, .abs, .cardio],
            days: [
                ProgramDay(
                    id: "sz2-day-1",
                    dayNumber: 1,
                    titleKey: "Upper Strength + Incline Walk",
                    focusKey: "Compound upper strength + 20m incline Zone 2",
                    estimatedMinutes: 55,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "bench-press-dumbbell", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "chest-supported-row", sets: 3, repRange: "8–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "overhead-press-dumbbell", sets: 3, repRange: "8–10", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "lat-pulldown", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "lateral-raise-cable", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "incline-treadmill-walk", sets: 1, repRange: "20 min", restSec: 0, targetDurationMin: 20, noteKey: "Zone 2 aerobic pace"),
                    ]
                ),
                ProgramDay(
                    id: "sz2-day-2",
                    dayNumber: 2,
                    titleKey: "Lower Strength + Core",
                    focusKey: "Quad & posterior strength + anti-rotation core",
                    estimatedMinutes: 50,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "hack-squat-machine", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "romanian-deadlift", sets: 3, repRange: "8–10", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "reverse-lunge-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "seated-leg-curl", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "hanging-leg-raise", sets: 3, repRange: "10–15", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "pallof-press", sets: 3, repRange: "12", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "sz2-day-3",
                    dayNumber: 3,
                    titleKey: "Zone 2 Aerobic & Core Engine",
                    focusKey: "Rowing, stair climber & deep core stability",
                    estimatedMinutes: 45,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "rowing-machine", sets: 1, repRange: "20 min", restSec: 0, targetDurationMin: 20, noteKey: "Zone 2 aerobic pace"),
                        ProgramExercisePrescription(exerciseId: "stair-climber", sets: 1, repRange: "15 min", restSec: 0, targetDurationMin: 15, noteKey: "Steady rhythmic steps"),
                        ProgramExercisePrescription(exerciseId: "ab-wheel-rollout", sets: 3, repRange: "8–12", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "side-plank", sets: 3, repRange: "30s", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "dead-bug", sets: 3, repRange: "12", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "sz2-day-4",
                    dayNumber: 4,
                    titleKey: "Full Body + Zone 2 Cycling",
                    focusKey: "Full-body hypertrophy + 20m stationary bike",
                    estimatedMinutes: 55,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "hip-thrust-barbell", sets: 3, repRange: "8–12", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "incline-chest-press-machine", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "seated-row-cable", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "leg-extension", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "hammer-curl-cable", sets: 2, repRange: "12", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "tricep-pushdown", sets: 2, repRange: "12", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "zone2-cycling", sets: 1, repRange: "20 min", restSec: 0, targetDurationMin: 20, noteKey: "Zone 2 aerobic pace"),
                    ]
                ),
            ]
        ),

        // MARK: - 6. Metabolic Full Body + Core/HIIT (3d)
        WorkoutProgram(
            id: "program-metabolic-fullbody-3d",
            titleKey: "Metabolic Full Body + Core/HIIT",
            subtitleKey: "High-output 3-day fat-loss & conditioning split",
            overviewKey: "Time-efficient 40-minute sessions combining big compound movements with kettlebell swings, jump rope, burpees, and rotational core for maximum calorie burn.",
            goal: .fatLossRecomp,
            level: .allLevels,
            daysPerWeek: 3,
            scheduleBadgeKey: "3 days/wk",
            durationWeeks: 6,
            minutesPerSession: 40,
            audienceTagKey: "Men & Women",
            iconName: "flame.fill",
            requiredEquipment: .fullGym,
            supportedDayCounts: [3],
            targetFocusAreas: [.coreAndConditioning, .fullBody],
            targetMuscles: [.quadriceps, .hamstrings, .glutes, .chest, .lats, .frontDelts, .abs, .cardio, .fullBody],
            days: [
                ProgramDay(
                    id: "met-day-1",
                    dayNumber: 1,
                    titleKey: "Metabolic A · Conditioning & Core",
                    focusKey: "Goblet squat, swings, jump rope & core",
                    estimatedMinutes: 40,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "goblet-squat", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "push-up", sets: 3, repRange: "10–15", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "dumbbell-row", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "kettlebell-swing", sets: 4, repRange: "15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "jump-rope", sets: 4, repRange: "45s", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "russian-twist", sets: 3, repRange: "20", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "met-day-2",
                    dayNumber: 2,
                    titleKey: "Metabolic B · Posterior & HIIT",
                    focusKey: "RDL, Arnold press, burpees & elliptical finisher",
                    estimatedMinutes: 40,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "romanian-deadlift-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "arnold-press", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "lat-pulldown", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "walking-lunge-dumbbell", sets: 3, repRange: "12", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "burpees", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "plank", sets: 3, repRange: "45s", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "elliptical", sets: 1, repRange: "12 min", restSec: 0, targetDurationMin: 12, noteKey: "Moderate-brisk finisher"),
                    ]
                ),
                ProgramDay(
                    id: "met-day-3",
                    dayNumber: 3,
                    titleKey: "Metabolic C · Glutes, Row & Core",
                    focusKey: "Glute bridge, step-ups, rowing & jacks",
                    estimatedMinutes: 40,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "glute-bridge-dumbbell", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "incline-db-press", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "face-pull", sets: 3, repRange: "15", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "step-up-dumbbell", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "rowing-machine", sets: 1, repRange: "15 min", restSec: 0, targetDurationMin: 15, noteKey: "Steady-to-brisk intervals"),
                        ProgramExercisePrescription(exerciseId: "cable-crunch", sets: 3, repRange: "15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "jumping-jack", sets: 3, repRange: "30", restSec: 60, targetRPE: 8),
                    ]
                ),
            ]
        ),

        // MARK: - 7. Home Dumbbell Upper / Lower (4d)
        WorkoutProgram(
            id: "program-home-dumbbell-ul-4d",
            titleKey: "Home Dumbbell Upper / Lower",
            subtitleKey: "4-day dumbbell & bench strength and hypertrophy split",
            overviewKey: "Complete 4-day home hypertrophy program using only dumbbells and a bench—covering heavy presses, rows, split squats, RDLs, and targeted arm & core work.",
            goal: .muscleBuilding,
            level: .allLevels,
            daysPerWeek: 4,
            scheduleBadgeKey: "4 days/wk",
            durationWeeks: 8,
            minutesPerSession: 45,
            audienceTagKey: "Home · Dumbbells & Bench",
            iconName: "house.fill",
            requiredEquipment: .homeDumbbells,
            supportedDayCounts: [3, 4],
            targetFocusAreas: [.fullBody, .upperBody, .lowerAndGlutes, .armsAndShoulders],
            targetMuscles: [.chest, .lats, .upperBack, .frontDelts, .middleDelts, .rearDelts, .biceps, .triceps, .quadriceps, .hamstrings, .glutes, .abs],
            days: [
                ProgramDay(
                    id: "db-day-1",
                    dayNumber: 1,
                    titleKey: "Dumbbell Upper A · Press & Row",
                    focusKey: "Dumbbell press, single-arm row, delts & arms",
                    estimatedMinutes: 45,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "bench-press-dumbbell", sets: 3, repRange: "8–12", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "dumbbell-row", sets: 3, repRange: "8–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "incline-db-press", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "rear-delt-fly-dumbbell", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "lateral-raise", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "tricep-extension-dumbbell", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "bicep-curl-dumbbell", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 8.5),
                    ]
                ),
                ProgramDay(
                    id: "db-day-2",
                    dayNumber: 2,
                    titleKey: "Dumbbell Lower A · Quads & Glutes",
                    focusKey: "Goblet squat, RDL, split squats & core",
                    estimatedMinutes: 45,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "goblet-squat", sets: 3, repRange: "10–12", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "romanian-deadlift-dumbbell", sets: 3, repRange: "8–12", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "bulgarian-split-squat", sets: 3, repRange: "8–10", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "glute-bridge-dumbbell", sets: 3, repRange: "12–15", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "plank", sets: 3, repRange: "45s", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "dead-bug", sets: 3, repRange: "12", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "db-day-3",
                    dayNumber: 3,
                    titleKey: "Dumbbell Upper B · Shoulders & Arms",
                    focusKey: "Arnold press, pullover, flyes & arm pump",
                    estimatedMinutes: 45,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "arnold-press", sets: 3, repRange: "8–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "pullover-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "chest-fly-dumbbell", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "shrugs-dumbbell", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "incline-curl-dumbbell", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "incline-tricep-extension-dumbbell", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                        ProgramExercisePrescription(exerciseId: "hammer-curl-dumbbell", sets: 3, repRange: "10–12", restSec: 60, targetRPE: 9),
                    ]
                ),
                ProgramDay(
                    id: "db-day-4",
                    dayNumber: 4,
                    titleKey: "Dumbbell Lower B · Posterior & Core",
                    focusKey: "Hinge, lunges, step-ups & oblique stability",
                    estimatedMinutes: 45,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "romanian-deadlift-dumbbell", sets: 3, repRange: "10–12", restSec: 120, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "walking-lunge-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "step-up-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "reverse-lunge-dumbbell", sets: 3, repRange: "10–12", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "glute-bridge-dumbbell", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "side-plank", sets: 3, repRange: "30s", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "russian-twist", sets: 3, repRange: "20", restSec: 60, targetRPE: 8),
                    ]
                ),
            ]
        ),

        // MARK: - 8. Bodyweight Calisthenics & Core (3d)
        WorkoutProgram(
            id: "program-bodyweight-calisthenics-3d",
            titleKey: "Bodyweight Calisthenics & Core",
            subtitleKey: "3-day zero-gym calisthenics, core & conditioning split",
            overviewKey: "Build relative strength, crisp push/pull control, and athletic conditioning anywhere with zero weights—combining push-ups, pull-ups, dips, deep core, and metabolic intervals.",
            goal: .fatLossRecomp,
            level: .allLevels,
            daysPerWeek: 3,
            scheduleBadgeKey: "3 days/wk",
            durationWeeks: 6,
            minutesPerSession: 35,
            audienceTagKey: "Anywhere · No Equipment",
            iconName: "figure.strengthtraining.functional",
            requiredEquipment: .bodyweightOnly,
            supportedDayCounts: [2, 3, 4],
            targetFocusAreas: [.coreAndConditioning, .fullBody, .upperBody],
            targetMuscles: [.chest, .lats, .triceps, .abs, .cardio, .fullBody],
            days: [
                ProgramDay(
                    id: "bw-day-1",
                    dayNumber: 1,
                    titleKey: "Calisthenics Push & Core",
                    focusKey: "Push-ups, dips, anti-extension & lateral core",
                    estimatedMinutes: 35,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "push-up", sets: 4, repRange: "10–15", restSec: 90, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "dip-bodyweight", sets: 3, repRange: "8–12", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "plank", sets: 3, repRange: "45s", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "dead-bug", sets: 3, repRange: "12", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "side-plank", sets: 3, repRange: "30s", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "jumping-jack", sets: 3, repRange: "30", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "bw-day-2",
                    dayNumber: 2,
                    titleKey: "Calisthenics Pull & Abs",
                    focusKey: "Pull-ups, chin-ups & complete abdominal control",
                    estimatedMinutes: 35,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "pull-up-bodyweight", sets: 4, repRange: "6–10", restSec: 120, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "chin-up-bodyweight", sets: 3, repRange: "6–10", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "hanging-leg-raise", sets: 3, repRange: "10–15", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "reverse-abs-crunch", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "russian-twist", sets: 3, repRange: "20", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "sit-up", sets: 3, repRange: "15", restSec: 60, targetRPE: 8),
                    ]
                ),
                ProgramDay(
                    id: "bw-day-3",
                    dayNumber: 3,
                    titleKey: "Athletic Conditioning & Full Body",
                    focusKey: "Burpees, bodyweight compounds & aerobic run",
                    estimatedMinutes: 35,
                    prescriptions: [
                        ProgramExercisePrescription(exerciseId: "burpees", sets: 4, repRange: "10–12", restSec: 60, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "push-up", sets: 3, repRange: "12–15", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "pull-up-bodyweight", sets: 3, repRange: "6–10", restSec: 90, targetRPE: 8.5),
                        ProgramExercisePrescription(exerciseId: "jumping-jack", sets: 3, repRange: "30", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "plank", sets: 3, repRange: "45s", restSec: 60, targetRPE: 8),
                        ProgramExercisePrescription(exerciseId: "outdoor-running", sets: 1, repRange: "15 min", restSec: 0, targetDurationMin: 15, noteKey: "Steady aerobic pace"),
                    ]
                ),
            ]
        ),
    ]

    public static func program(id: String) -> WorkoutProgram? {
        allPrograms.first { $0.id == id }
    }

    public static func programs(for goal: ProgramGoal?) -> [WorkoutProgram] {
        guard let goal else { return allPrograms }
        return allPrograms.filter { $0.goal == goal }
    }

    public static func programs(for equipment: TrainingEnvironment) -> [WorkoutProgram] {
        allPrograms.filter { equipment.supports(required: $0.requiredEquipment) }
    }

    public static func day(programId: String, dayId: String) -> (WorkoutProgram, ProgramDay)? {
        guard let program = program(id: programId),
              let day = program.days.first(where: { $0.id == dayId }) else {
            return nil
        }
        return (program, day)
    }
}
