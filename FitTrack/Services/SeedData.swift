import Foundation

public enum SeedData {
    public static var defaultExercises: [ExerciseDefinition] {
        ContentBundleStore.shared.exercises ?? compiledDefaultExercises
    }

    public static let compiledDefaultExercises: [ExerciseDefinition] = [
        // MARK: CHEST
        ExerciseDefinition(id: "bench-press-barbell", name: "Bench Press (Barbell)", muscleGroup: .chest, secondaryMuscles: [.triceps, .frontDelts], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "bench-press-dumbbell", name: "Bench Press (Dumbbell)", muscleGroup: .chest, secondaryMuscles: [.triceps, .frontDelts], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "incline-bench-press-barbell", name: "Incline Bench Press (Barbell)", muscleGroup: .chest, secondaryMuscles: [.frontDelts, .triceps], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "incline-db-press", name: "Incline Bench Press (Dumbbell)", muscleGroup: .chest, secondaryMuscles: [.frontDelts, .triceps], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "chest-fly-dumbbell", name: "Chest Fly (Dumbbell)", muscleGroup: .chest, secondaryMuscles: [.frontDelts], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "chest-fly-cable", name: "Chest Fly (Cable)", muscleGroup: .chest, secondaryMuscles: [.frontDelts], equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "cable-crossover", name: "Cable Crossover", muscleGroup: .chest, secondaryMuscles: [.frontDelts], equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "chest-press-machine", name: "Chest Press (Machine)", muscleGroup: .chest, secondaryMuscles: [.triceps, .frontDelts], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "incline-chest-press-machine", name: "Incline Chest Press (Machine)", muscleGroup: .chest, secondaryMuscles: [.frontDelts, .triceps], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "chest-fly-machine", name: "Chest Fly (Machine)", muscleGroup: .chest, secondaryMuscles: [.frontDelts], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "pec-deck", name: "Pec Deck", muscleGroup: .chest, secondaryMuscles: [.frontDelts], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "push-up", name: "Push Up", muscleGroup: .chest, secondaryMuscles: [.triceps, .frontDelts, .abs], equipment: "Bodyweight", kind: .reps),

        // MARK: BACK
        ExerciseDefinition(id: "barbell-row", name: "Barbell Row", muscleGroup: .upperBack, secondaryMuscles: [.lats, .biceps, .lowerBack], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "dumbbell-row", name: "Dumbbell Row", muscleGroup: .lats, secondaryMuscles: [.upperBack, .biceps, .rearDelts], equipment: "Dumbbell", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "seated-row-cable", name: "Seated Row (Cable)", muscleGroup: .upperBack, secondaryMuscles: [.lats, .biceps, .rearDelts], equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "single-arm-iso-row", name: "Single Arm Iso Row", muscleGroup: .lats, secondaryMuscles: [.upperBack, .biceps, .rearDelts], equipment: "Machine", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "chest-supported-row", name: "Chest-Supported Row", muscleGroup: .upperBack, secondaryMuscles: [.lats, .biceps, .rearDelts], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "t-bar-row", name: "T-Bar Row", muscleGroup: .upperBack, secondaryMuscles: [.lats, .biceps, .lowerBack], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "lat-pulldown", name: "Lat Pulldown", muscleGroup: .lats, secondaryMuscles: [.biceps, .upperBack, .forearms], equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "straight-arm-pulldown", name: "Straight-Arm Pulldown (Cable)", muscleGroup: .lats, secondaryMuscles: [.triceps, .abs], equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "pull-up-bodyweight", name: "Pull-Up (Bodyweight)", muscleGroup: .lats, secondaryMuscles: [.biceps, .upperBack, .forearms], equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "pull-up", name: "Pull-Up (Weighted)", muscleGroup: .lats, secondaryMuscles: [.biceps, .upperBack, .forearms], equipment: "Bodyweight", kind: .strength),
        ExerciseDefinition(id: "pull-up-assisted", name: "Pull-Up (Assisted)", muscleGroup: .lats, secondaryMuscles: [.biceps, .upperBack], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "chin-up-bodyweight", name: "Chin-Up (Bodyweight)", muscleGroup: .lats, secondaryMuscles: [.biceps, .upperBack, .forearms], equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "chin-up-weighted", name: "Chin-Up (Weighted)", muscleGroup: .lats, secondaryMuscles: [.biceps, .upperBack, .forearms], equipment: "Bodyweight", kind: .strength),
        ExerciseDefinition(id: "face-pull", name: "Face Pull", muscleGroup: .rearDelts, secondaryMuscles: [.upperBack], equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "pullover-dumbbell", name: "Pullover (Dumbbell)", muscleGroup: .lats, secondaryMuscles: [.chest, .triceps], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "back-extension-weighted", name: "Back Extension (Weighted)", muscleGroup: .lowerBack, secondaryMuscles: [.glutes, .hamstrings], equipment: "Machine", kind: .strength),

        // MARK: SHOULDERS
        ExerciseDefinition(id: "overhead-press", name: "Overhead Press (Barbell)", muscleGroup: .frontDelts, secondaryMuscles: [.middleDelts, .triceps, .abs], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "overhead-press-dumbbell", name: "Overhead Press (Dumbbell)", muscleGroup: .frontDelts, secondaryMuscles: [.middleDelts, .triceps], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "military-press-barbell", name: "Military Press (Barbell)", muscleGroup: .frontDelts, secondaryMuscles: [.middleDelts, .triceps, .abs], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "seated-shoulder-press-dumbbell", name: "Seated Shoulder Press (Dumbbell)", muscleGroup: .frontDelts, secondaryMuscles: [.middleDelts, .triceps], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "arnold-press", name: "Arnold Press", muscleGroup: .frontDelts, secondaryMuscles: [.middleDelts, .triceps], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "lateral-raise", name: "Lateral Raise (Dumbbell)", muscleGroup: .middleDelts, secondaryMuscles: [.upperBack], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "lateral-raise-cable", name: "Lateral Raise (Cable)", muscleGroup: .middleDelts, secondaryMuscles: [.upperBack], equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "lateral-raise-machine", name: "Lateral Raise (Machine)", muscleGroup: .middleDelts, secondaryMuscles: [.upperBack], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "rear-delt-fly-dumbbell", name: "Rear Delt Fly (Dumbbell)", muscleGroup: .rearDelts, secondaryMuscles: [.upperBack], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "reverse-pec-deck", name: "Reverse Pec Deck", muscleGroup: .rearDelts, secondaryMuscles: [.upperBack], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "shrugs-dumbbell", name: "Shrugs (Dumbbell)", muscleGroup: .upperBack, secondaryMuscles: [.forearms, .neck], equipment: "Dumbbell", kind: .strength),

        // MARK: ARMS
        ExerciseDefinition(id: "bicep-curl-barbell", name: "Bicep Curl (Barbell)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "bicep-curl-dumbbell", name: "Bicep Curl (Dumbbell)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "bicep-curl-cable", name: "Bicep Curl (Cable)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "incline-curl-dumbbell", name: "Incline Curl (Dumbbell)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "hammer-curl-cable", name: "Hammer Curl (Cable)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "ez-bar-curl", name: "Bicep Curl (EZ Bar)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "EZ Bar", kind: .strength),
        ExerciseDefinition(id: "bicep-curl-machine", name: "Bicep Curl (Machine)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "incline-hammer-curl-dumbbell", name: "Incline Hammer Curl (Dumbbell)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "preacher-curl", name: "Preacher Curl (EZ Bar)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "EZ Bar", kind: .strength),
        ExerciseDefinition(id: "concentration-curl", name: "Concentration Curl (Dumbbell)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "Dumbbell", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "hammer-curl-dumbbell", name: "Hammer Curl (Dumbbell)", muscleGroup: .biceps, secondaryMuscles: [.forearms], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "dip-bodyweight", name: "Dip (Bodyweight)", muscleGroup: .triceps, secondaryMuscles: [.chest, .frontDelts], equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "dip-weighted", name: "Dip (Weighted)", muscleGroup: .triceps, secondaryMuscles: [.chest, .frontDelts], equipment: "Bodyweight", kind: .strength),
        ExerciseDefinition(id: "close-grip-bench-press", name: "Close-Grip Bench Press (Barbell)", muscleGroup: .triceps, secondaryMuscles: [.chest, .frontDelts], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "tricep-pushdown", name: "Tricep Pushdown (Cable)", muscleGroup: .triceps, equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "v-handle-tricep-pushdown-cable", name: "V-Handle Tricep Pushdown (Cable)", muscleGroup: .triceps, equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "overhead-tricep-extension-cable", name: "Overhead Tricep Extension (Cable)", muscleGroup: .triceps, equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "tricep-extension-dumbbell", name: "Tricep Extension (Dumbbell)", muscleGroup: .triceps, equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "incline-tricep-extension-dumbbell", name: "Incline Tricep Extension (Dumbbell)", muscleGroup: .triceps, equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "tricep-kickback-dumbbell", name: "Tricep Kickback (Dumbbell)", muscleGroup: .triceps, equipment: "Dumbbell", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "skull-crusher-barbell", name: "Skull Crusher (Barbell)", muscleGroup: .triceps, secondaryMuscles: [.forearms], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "french-press", name: "French Press", muscleGroup: .triceps, equipment: "EZ Bar", kind: .strength),

        // MARK: LEGS
        ExerciseDefinition(id: "back-squat-barbell", name: "Squat (Barbell)", muscleGroup: .quadriceps, secondaryMuscles: [.glutes, .lowerBack, .adductors], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "high-bar-squat-barbell", name: "High Bar Squat (Barbell)", muscleGroup: .quadriceps, secondaryMuscles: [.glutes, .lowerBack], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "goblet-squat", name: "Goblet Squat", muscleGroup: .quadriceps, secondaryMuscles: [.glutes, .abs], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "bulgarian-split-squat", name: "Bulgarian Split Squat (Dumbbell)", muscleGroup: .quadriceps, secondaryMuscles: [.glutes, .hamstrings], equipment: "Dumbbell", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "leg-press", name: "Leg Press", muscleGroup: .quadriceps, secondaryMuscles: [.glutes, .hamstrings], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "leg-press-45-degrees", name: "Leg Press (45 Degrees)", muscleGroup: .quadriceps, secondaryMuscles: [.glutes, .hamstrings], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "hack-squat-machine", name: "Hack Squat (Machine)", muscleGroup: .quadriceps, secondaryMuscles: [.glutes], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "leg-extension", name: "Leg Extension", muscleGroup: .quadriceps, equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "single-leg-leg-extension", name: "Single-Leg Leg Extension", muscleGroup: .quadriceps, equipment: "Machine", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "walking-lunge-dumbbell", name: "Walking Lunge (Dumbbell)", muscleGroup: .quadriceps, secondaryMuscles: [.glutes, .hamstrings], equipment: "Dumbbell", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "step-up-dumbbell", name: "Step-Up (Dumbbell)", muscleGroup: .quadriceps, secondaryMuscles: [.glutes, .hamstrings], equipment: "Dumbbell", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "reverse-lunge-dumbbell", name: "Reverse Lunge (Dumbbell)", muscleGroup: .quadriceps, secondaryMuscles: [.glutes, .hamstrings], equipment: "Dumbbell", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "deadlift-barbell", name: "Deadlift (Barbell)", muscleGroup: .hamstrings, secondaryMuscles: [.glutes, .lowerBack, .upperBack], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "romanian-deadlift", name: "Romanian Deadlift (Barbell)", muscleGroup: .hamstrings, secondaryMuscles: [.glutes, .lowerBack], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "romanian-deadlift-dumbbell", name: "Romanian Deadlift (Dumbbell)", muscleGroup: .hamstrings, secondaryMuscles: [.glutes, .lowerBack], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "hamstring-curl", name: "Hamstring Curl", muscleGroup: .hamstrings, secondaryMuscles: [.calves], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "leg-curl", name: "Leg Curl", muscleGroup: .hamstrings, secondaryMuscles: [.calves], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "seated-leg-curl", name: "Seated Leg Curl", muscleGroup: .hamstrings, secondaryMuscles: [.calves], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "single-leg-lying-leg-curl", name: "Single-Leg Lying Leg Curl", muscleGroup: .hamstrings, secondaryMuscles: [.calves], equipment: "Machine", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "kettlebell-swing", name: "Kettlebell Swing", muscleGroup: .hamstrings, secondaryMuscles: [.glutes, .lowerBack, .abs], equipment: "Kettlebell", kind: .strength),
        ExerciseDefinition(id: "hip-abduction-machine", name: "Hip Abduction (Machine)", muscleGroup: .abductors, secondaryMuscles: [.glutes], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "hip-adduction-machine", name: "Hip Adduction (Machine)", muscleGroup: .adductors, secondaryMuscles: [.quadriceps], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "standing-calf-raise", name: "Standing Calf Raise", muscleGroup: .calves, equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "seated-calf-raise", name: "Seated Calf Raise", muscleGroup: .calves, equipment: "Machine", kind: .strength),

        // MARK: GLUTES
        ExerciseDefinition(id: "hip-thrust-barbell", name: "Hip Thrust (Barbell)", muscleGroup: .glutes, secondaryMuscles: [.hamstrings], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "hip-thrust-machine", name: "Hip Thrust (Machine)", muscleGroup: .glutes, secondaryMuscles: [.hamstrings], equipment: "Machine", kind: .strength),
        ExerciseDefinition(id: "cable-glute-kickback", name: "Cable Glute Kickback", muscleGroup: .glutes, secondaryMuscles: [.hamstrings], equipment: "Cable", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "glute-bridge-barbell", name: "Glute Bridge (Barbell)", muscleGroup: .glutes, secondaryMuscles: [.hamstrings], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "glute-bridge-dumbbell", name: "Glute Bridge (Dumbbell)", muscleGroup: .glutes, secondaryMuscles: [.hamstrings], equipment: "Dumbbell", kind: .strength),
        ExerciseDefinition(id: "sumo-deadlift-barbell", name: "Sumo Deadlift (Barbell)", muscleGroup: .glutes, secondaryMuscles: [.quadriceps, .hamstrings, .adductors, .lowerBack], equipment: "Barbell", kind: .strength),
        ExerciseDefinition(id: "cable-pull-through", name: "Cable Pull-Through", muscleGroup: .glutes, secondaryMuscles: [.hamstrings, .lowerBack], equipment: "Cable", kind: .strength),

        // MARK: CORE
        ExerciseDefinition(id: "plank", name: "Plank", muscleGroup: .abs, secondaryMuscles: [.lowerBack], equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "hanging-leg-raise", name: "Hanging Leg Raise", muscleGroup: .abs, secondaryMuscles: [.forearms], equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "sit-up", name: "Sit Up", muscleGroup: .abs, equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "reverse-abs-crunch", name: "Reverse Abs Crunch (Bodyweight)", muscleGroup: .abs, equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "cable-crunch", name: "Cable Crunch", muscleGroup: .abs, equipment: "Cable", kind: .strength),
        ExerciseDefinition(id: "ab-wheel-rollout", name: "Ab Wheel Rollout", muscleGroup: .abs, secondaryMuscles: [.lats, .lowerBack], equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "pallof-press", name: "Pallof Press (Cable)", muscleGroup: .abs, secondaryMuscles: [.frontDelts], equipment: "Cable", kind: .strength, isUnilateral: true),
        ExerciseDefinition(id: "russian-twist", name: "Russian Twist", muscleGroup: .abs, equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "side-plank", name: "Side Plank", muscleGroup: .abs, secondaryMuscles: [.glutes, .lowerBack], equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "dead-bug", name: "Dead Bug", muscleGroup: .abs, secondaryMuscles: [.lowerBack], equipment: "Bodyweight", kind: .reps),

        // MARK: CARDIO
        ExerciseDefinition(id: "outdoor-running", name: "Running", muscleGroup: .cardio, secondaryMuscles: [.quadriceps, .hamstrings, .calves], equipment: "Outdoor / Treadmill", kind: .cardio),
        ExerciseDefinition(id: "zone2-cycling", name: "Zone 2 Cycling", muscleGroup: .cardio, secondaryMuscles: [.quadriceps, .calves], equipment: "Stationary Bike", kind: .cardio),
        ExerciseDefinition(id: "walk", name: "Walk", muscleGroup: .cardio, secondaryMuscles: [.quadriceps, .hamstrings, .calves], equipment: "Outdoor / Treadmill", kind: .cardio),
        ExerciseDefinition(id: "jumping-jack", name: "Jumping Jack", muscleGroup: .cardio, secondaryMuscles: [.fullBody, .calves, .middleDelts], equipment: "Bodyweight", kind: .reps),
        ExerciseDefinition(id: "incline-treadmill-walk", name: "Incline Treadmill Walk", muscleGroup: .cardio, secondaryMuscles: [.glutes, .hamstrings, .calves], equipment: "Treadmill", kind: .cardio),
        ExerciseDefinition(id: "stair-climber", name: "Stair Climber", muscleGroup: .cardio, secondaryMuscles: [.glutes, .quadriceps, .calves], equipment: "Stair Climber", kind: .cardio),
        ExerciseDefinition(id: "rowing-machine", name: "Rowing Machine", muscleGroup: .cardio, secondaryMuscles: [.fullBody, .lats, .quadriceps], equipment: "Rowing Machine", kind: .cardio),
        ExerciseDefinition(id: "elliptical", name: "Elliptical", muscleGroup: .cardio, secondaryMuscles: [.quadriceps, .glutes, .hamstrings], equipment: "Elliptical", kind: .cardio),
        ExerciseDefinition(id: "jump-rope", name: "Jump Rope", muscleGroup: .cardio, secondaryMuscles: [.calves, .fullBody, .middleDelts], equipment: "Jump Rope", kind: .reps),
        ExerciseDefinition(id: "burpees", name: "Burpees", muscleGroup: .cardio, secondaryMuscles: [.fullBody, .quadriceps, .chest], equipment: "Bodyweight", kind: .reps),

        // MARK: WARM-UP & DYNAMIC MOBILITY
        ExerciseDefinition(id: "arm-circles", name: "Arm Circles & Shoulder Rolls", muscleGroup: .frontDelts, secondaryMuscles: [.middleDelts, .rearDelts], equipment: "Bodyweight", kind: .reps, role: .warmup),
        ExerciseDefinition(id: "band-pull-apart", name: "Band Pull-Apart", muscleGroup: .rearDelts, secondaryMuscles: [.upperBack], equipment: "Resistance Band", kind: .reps, role: .warmup),
        ExerciseDefinition(id: "band-shoulder-dislocates", name: "Band Shoulder Dislocates", muscleGroup: .frontDelts, secondaryMuscles: [.chest, .upperBack], equipment: "Resistance Band", kind: .reps, role: .warmup),
        ExerciseDefinition(id: "wall-slides", name: "Scapular Wall Slides", muscleGroup: .upperBack, secondaryMuscles: [.frontDelts, .rearDelts], equipment: "Bodyweight", kind: .reps, role: .warmup),
        ExerciseDefinition(id: "scapular-push-up", name: "Scapular Push-Up", muscleGroup: .chest, secondaryMuscles: [.upperBack, .abs], equipment: "Bodyweight", kind: .reps, role: .warmup),
        ExerciseDefinition(id: "cat-cow", name: "Cat-Cow Spine Mobility", muscleGroup: .lowerBack, secondaryMuscles: [.upperBack, .abs], equipment: "Bodyweight", kind: .reps, role: .warmup),
        ExerciseDefinition(id: "thoracic-open-book", name: "Thoracic Open-Book Rotation", muscleGroup: .upperBack, secondaryMuscles: [.chest, .lowerBack], equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .warmup),
        ExerciseDefinition(id: "worlds-greatest-stretch", name: "World's Greatest Stretch", muscleGroup: .fullBody, secondaryMuscles: [.glutes, .hamstrings, .upperBack], equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .warmup),
        ExerciseDefinition(id: "leg-swings", name: "Dynamic Leg Swings", muscleGroup: .hamstrings, secondaryMuscles: [.glutes, .quadriceps], equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .warmup),
        ExerciseDefinition(id: "ninety-ninety-hip-switches", name: "90/90 Hip Switches", muscleGroup: .glutes, secondaryMuscles: [.abductors, .adductors], equipment: "Bodyweight", kind: .reps, role: .warmup),
        ExerciseDefinition(id: "bodyweight-squat-to-stand", name: "Squat to Stand Mobility", muscleGroup: .quadriceps, secondaryMuscles: [.hamstrings, .glutes], equipment: "Bodyweight", kind: .reps, role: .warmup),
        ExerciseDefinition(id: "inchworm-walkout", name: "Inchworm Walkout", muscleGroup: .fullBody, secondaryMuscles: [.hamstrings, .abs, .frontDelts], equipment: "Bodyweight", kind: .reps, role: .warmup),
        ExerciseDefinition(id: "glute-bridge-activation", name: "Glute Bridge Activation", muscleGroup: .glutes, secondaryMuscles: [.hamstrings, .abs], equipment: "Bodyweight", kind: .reps, role: .warmup),

        // MARK: COOL-DOWN & STATIC STRETCHING
        ExerciseDefinition(id: "doorway-chest-stretch", name: "Doorway Chest Stretch", muscleGroup: .chest, secondaryMuscles: [.frontDelts], equipment: "Bodyweight", kind: .reps, role: .stretch),
        ExerciseDefinition(id: "cross-body-shoulder-stretch", name: "Cross-Body Shoulder Stretch", muscleGroup: .rearDelts, secondaryMuscles: [.middleDelts], equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .stretch),
        ExerciseDefinition(id: "overhead-tricep-stretch", name: "Overhead Tricep Stretch", muscleGroup: .triceps, secondaryMuscles: [.lats], equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .stretch),
        ExerciseDefinition(id: "bicep-wall-stretch", name: "Standing Bicep Wall Stretch", muscleGroup: .biceps, secondaryMuscles: [.forearms, .chest], equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .stretch),
        ExerciseDefinition(id: "childs-pose-lat-stretch", name: "Child's Pose Lat Stretch", muscleGroup: .lats, secondaryMuscles: [.lowerBack, .upperBack], equipment: "Bodyweight", kind: .reps, role: .stretch),
        ExerciseDefinition(id: "thread-the-needle", name: "Thread the Needle Stretch", muscleGroup: .upperBack, secondaryMuscles: [.rearDelts, .lats], equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .stretch),
        ExerciseDefinition(id: "kneeling-hip-flexor-stretch", name: "Kneeling Hip Flexor Stretch", muscleGroup: .quadriceps, secondaryMuscles: [.glutes], equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .stretch),
        ExerciseDefinition(id: "standing-quad-stretch", name: "Standing Quad Stretch", muscleGroup: .quadriceps, equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .stretch),
        ExerciseDefinition(id: "seated-hamstring-stretch", name: "Seated Hamstring Stretch", muscleGroup: .hamstrings, secondaryMuscles: [.calves, .lowerBack], equipment: "Bodyweight", kind: .reps, role: .stretch),
        ExerciseDefinition(id: "supine-figure-four-stretch", name: "Supine Figure-4 Glute Stretch", muscleGroup: .glutes, secondaryMuscles: [.abductors, .lowerBack], equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .stretch),
        ExerciseDefinition(id: "standing-calf-wall-stretch", name: "Standing Calf Wall Stretch", muscleGroup: .calves, equipment: "Bodyweight", kind: .reps, isUnilateral: true, role: .stretch),
        ExerciseDefinition(id: "cobra-abs-stretch", name: "Cobra Abdominal Stretch", muscleGroup: .abs, secondaryMuscles: [.lowerBack], equipment: "Bodyweight", kind: .reps, role: .stretch),
    ]

    public static var defaultExerciseIDs: Set<String> {
        Set(defaultExercises.map(\.id))
    }

    /// Non-destructively appends any built-in exercises missing from `existing` (preserving order, custom exercises, and user edits).
    public static func mergingMissingDefaultExercises(
        into existing: [ExerciseDefinition],
        excludedIDs: Set<String> = []
    ) -> (exercises: [ExerciseDefinition], addedCount: Int) {
        let existingIDs = Set(existing.map(\.id))
        let missing = defaultExercises.filter { !existingIDs.contains($0.id) && !excludedIDs.contains($0.id) }
        guard !missing.isEmpty else { return (existing, 0) }
        return (existing + missing, missing.count)
    }

    public static func createEmptyAppData() -> AppData {
        AppData(
            schemaVersion: 1,
            exercises: defaultExercises,
            workouts: [],
            bodyweight: [],
            measurements: [],
            goals: UserGoals(
                weeklyWorkouts: 4,
                weeklyVolumeKg: 20000,
                targetBodyweightKg: 74,
                startBodyweightKg: 76
            )
        )
    }

    private static func roundToHalf(_ val: Double) -> Double {
        (val * 2.0).rounded() / 2.0
    }

    public static func generateSampleData(referenceDate: Date = Date()) -> AppData {
        var workouts: [WorkoutSession] = []
        var bodyweight: [BodyweightEntry] = []
        var measurements: [MeasurementEntry] = []

        var seed: UInt64 = 4217
        func nextRand() -> Double {
            seed = (seed &* 1664525 &+ 1013904223) % 4294967296
            return Double(seed) / 4294967296.0
        }

        var benchSession = 0
        var squatSession = 0
        var deadliftSession = 0
        var ohpSession = 0
        var rowSession = 0
        var runSession = 0
        var splitSquatSession = 0

        let todayKey = DateKey.format(referenceDate)

        for dayIndex in 0..<70 {
            let daysOffset = dayIndex - 69
            let weekNum = (dayIndex / 7) + 1
            let dayOfWeek = dayIndex % 7
            let dateStr = DateKey.addDays(daysOffset, to: todayKey)

            let skipWeighIn = [12, 23, 24, 25, 41, 53, 61].contains(dayIndex)
            if !skipWeighIn {
                let progress = Double(dayIndex) / 69.0
                let baseWeight = 76.8 - progress * 2.25
                let wave = sin(Double(dayIndex) * 0.65) * 0.25 + (nextRand() - 0.5) * 0.35
                bodyweight.append(
                    BodyweightEntry(
                        id: "bw_\(dayIndex)",
                        date: dateStr,
                        weightKg: ((baseWeight + wave) * 10.0).rounded() / 10.0
                    )
                )
            }

            if [0, 14, 28, 42, 56, 68].contains(dayIndex) {
                let p = Double(dayIndex) / 68.0
                measurements.append(
                    MeasurementEntry(
                        id: "meas_\(dayIndex)",
                        date: dateStr,
                        chestCm: ((99.2 + p * 1.4) * 10.0).rounded() / 10.0,
                        waistCm: ((83.5 - p * 3.1) * 10.0).rounded() / 10.0,
                        hipsCm: ((97.0 - p * 1.1) * 10.0).rounded() / 10.0,
                        armCm: ((35.4 + p * 0.9) * 10.0).rounded() / 10.0,
                        thighCm: ((56.8 + p * 1.0) * 10.0).rounded() / 10.0,
                        neckCm: ((38.2 - p * 0.2) * 10.0).rounded() / 10.0
                    )
                )
            }

            if (22...27).contains(dayIndex) || (44...47).contains(dayIndex) {
                continue
            }

            let isUpperA = dayOfWeek == 0
            let isLowerA = dayOfWeek == 2
            let isUpperB = dayOfWeek == 4
            let isRunDay = dayOfWeek == 5
            let isTodayBonus = dayIndex == 69

            if isUpperA || isTodayBonus {
                let benchWeight = roundToHalf(70.0 + Double(benchSession) * 1.5)
                let rowWeight = roundToHalf(62.5 + Double(rowSession) * 1.25)
                let ohpWeight = roundToHalf(42.5 + Double(ohpSession) * 0.75)
                let repsPattern = benchSession % 3 == 2 ? [8, 8, 7, 6] : [8, 8, 8, 7]

                workouts.append(
                    WorkoutSession(
                        id: "wk_\(dayIndex)",
                        title: "Upper Body Strength",
                        date: dateStr,
                        startedAt: "\(dateStr)T17:30:00.000Z",
                        durationSec: 3240 + Int((nextRand() * 600.0).rounded()),
                        exercises: [
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_1",
                                exerciseId: "bench-press-barbell",
                                restSec: 120,
                                sets: repsPattern.enumerated().map { i, reps in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_1_\(i)",
                                        weightKg: i == 3 ? roundToHalf(benchWeight + 2.5) : benchWeight,
                                        reps: reps,
                                        rpe: i == 3 ? 9 : 8,
                                        completed: true
                                    )
                                }
                            ),
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_2",
                                exerciseId: "barbell-row",
                                restSec: 90,
                                sets: (0..<3).map { i in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_2_\(i)",
                                        weightKg: rowWeight,
                                        reps: 10 - (i == 2 ? 1 : 0),
                                        rpe: 8,
                                        completed: true
                                    )
                                }
                            ),
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_3",
                                exerciseId: "overhead-press",
                                restSec: 90,
                                sets: (0..<3).map { i in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_3_\(i)",
                                        weightKg: ohpWeight,
                                        reps: 8,
                                        rpe: 8,
                                        completed: true
                                    )
                                }
                            ),
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_4",
                                exerciseId: "lateral-raise",
                                restSec: 60,
                                sets: (0..<3).map { i in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_4_\(i)",
                                        weightKg: weekNum >= 6 ? 12 : 10,
                                        reps: 14,
                                        completed: true
                                    )
                                }
                            ),
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_5",
                                exerciseId: "tricep-pushdown",
                                restSec: 60,
                                sets: (0..<3).map { i in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_5_\(i)",
                                        weightKg: roundToHalf(25.0 + Double(weekNum / 2) * 2.5),
                                        reps: 12,
                                        completed: true
                                    )
                                }
                            ),
                        ]
                    )
                )
                benchSession += 1
                rowSession += 1
                ohpSession += 1
            } else if isLowerA {
                let squatWeight = roundToHalf(85.0 + Double(squatSession) * 2.0)
                let rdlWeight = roundToHalf(75.0 + Double(squatSession) * 1.5)
                var lowerExercises: [WorkoutExerciseLog] = [
                    WorkoutExerciseLog(
                        id: "we_\(dayIndex)_1",
                        exerciseId: "back-squat-barbell",
                        restSec: 150,
                        sets: (0..<4).map { i in
                            WorkoutSet(
                                id: "set_\(dayIndex)_1_\(i)",
                                weightKg: i == 3 ? roundToHalf(squatWeight + 2.5) : squatWeight,
                                reps: i == 3 ? 5 : 6,
                                rpe: i == 3 ? 9 : 8,
                                completed: true
                            )
                        }
                    ),
                    WorkoutExerciseLog(
                        id: "we_\(dayIndex)_2",
                        exerciseId: "romanian-deadlift",
                        restSec: 120,
                        sets: (0..<3).map { i in
                            WorkoutSet(
                                id: "set_\(dayIndex)_2_\(i)",
                                weightKg: rdlWeight,
                                reps: 10,
                                rpe: 8,
                                completed: true
                            )
                        }
                    ),
                ]

                if weekNum >= 8 {
                    let splitWeight = roundToHalf(20.0 + Double(splitSquatSession) * 2.5)
                    lowerExercises.append(
                        WorkoutExerciseLog(
                            id: "we_\(dayIndex)_split",
                            exerciseId: "bulgarian-split-squat",
                            note: "Added to address single-leg stability",
                            restSec: 90,
                            sets: (0..<3).map { i in
                                WorkoutSet(
                                    id: "set_\(dayIndex)_split_\(i)",
                                    weightKg: splitWeight,
                                    reps: 10,
                                    rpe: 8,
                                    completed: true
                                )
                            }
                        )
                    )
                    splitSquatSession += 1
                }

                lowerExercises.append(
                    WorkoutExerciseLog(
                        id: "we_\(dayIndex)_core",
                        exerciseId: "hanging-leg-raise",
                        restSec: 60,
                        sets: (0..<3).map { i in
                            WorkoutSet(
                                id: "set_\(dayIndex)_core_\(i)",
                                weightKg: 0,
                                reps: 12 + (weekNum / 4),
                                completed: true
                            )
                        }
                    )
                )

                workouts.append(
                    WorkoutSession(
                        id: "wk_\(dayIndex)",
                        title: "Lower Body Power",
                        date: dateStr,
                        startedAt: "\(dateStr)T18:00:00.000Z",
                        durationSec: 3480 + Int((nextRand() * 480.0).rounded()),
                        exercises: lowerExercises
                    )
                )
                squatSession += 1
            } else if isUpperB {
                let dlWeight = roundToHalf(105.0 + Double(deadliftSession) * 2.5)
                let incWeight = roundToHalf(26.0 + Double(deadliftSession / 2) * 2.0)

                workouts.append(
                    WorkoutSession(
                        id: "wk_\(dayIndex)",
                        title: "Posterior & Pull",
                        date: dateStr,
                        startedAt: "\(dateStr)T17:45:00.000Z",
                        durationSec: 3180 + Int((nextRand() * 420.0).rounded()),
                        exercises: [
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_1",
                                exerciseId: "deadlift-barbell",
                                restSec: 180,
                                sets: (0..<3).map { i in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_1_\(i)",
                                        weightKg: i == 2 ? roundToHalf(dlWeight + 2.5) : dlWeight,
                                        reps: 5,
                                        rpe: i == 2 ? 9 : 8,
                                        completed: true
                                    )
                                }
                            ),
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_2",
                                exerciseId: "incline-db-press",
                                restSec: 90,
                                sets: (0..<3).map { i in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_2_\(i)",
                                        weightKg: incWeight,
                                        reps: 10,
                                        completed: true
                                    )
                                }
                            ),
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_3",
                                exerciseId: "pull-up",
                                restSec: 120,
                                sets: (0..<3).map { i in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_3_\(i)",
                                        weightKg: weekNum >= 5 ? 10 : 5,
                                        reps: 8,
                                        completed: true
                                    )
                                }
                            ),
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_4",
                                exerciseId: "ez-bar-curl",
                                restSec: 60,
                                sets: (0..<3).map { i in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_4_\(i)",
                                        weightKg: roundToHalf(27.5 + Double(weekNum / 3) * 2.5),
                                        reps: 10,
                                        completed: true
                                    )
                                }
                            ),
                        ]
                    )
                )
                deadliftSession += 1
            } else if isRunDay {
                let distKm = ((5.0 + Double(runSession) * 0.35) * 10.0).rounded() / 10.0
                let paceSecPerKm = max(295, 338 - runSession * 3)
                let durationSec = Int((distKm * Double(paceSecPerKm)).rounded())

                workouts.append(
                    WorkoutSession(
                        id: "wk_\(dayIndex)",
                        title: "Tempo Run & Core",
                        date: dateStr,
                        startedAt: "\(dateStr)T07:15:00.000Z",
                        durationSec: durationSec + 600,
                        exercises: [
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_run",
                                exerciseId: "outdoor-running",
                                note: "Steady aerobic pace, negative split final km",
                                sets: [
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_run_0",
                                        weightKg: 0,
                                        reps: 1,
                                        distanceKm: distKm,
                                        durationSec: durationSec,
                                        completed: true
                                    )
                                ]
                            ),
                            WorkoutExerciseLog(
                                id: "we_\(dayIndex)_core",
                                exerciseId: "cable-crunch",
                                restSec: 60,
                                sets: (0..<3).map { i in
                                    WorkoutSet(
                                        id: "set_\(dayIndex)_core_\(i)",
                                        weightKg: roundToHalf(32.5 + Double(weekNum / 3) * 2.5),
                                        reps: 15,
                                        completed: true
                                    )
                                }
                            ),
                        ]
                    )
                )
                runSession += 1
            }
        }

        return AppData(
            schemaVersion: 1,
            exercises: defaultExercises,
            workouts: workouts.sorted { $0.date > $1.date },
            bodyweight: bodyweight.sorted { $0.date > $1.date },
            measurements: measurements.sorted { $0.date > $1.date },
            goals: UserGoals(
                weeklyWorkouts: 4,
                weeklyVolumeKg: 24000,
                targetBodyweightKg: 73.5,
                startBodyweightKg: 76.8
            )
        )
    }
}
