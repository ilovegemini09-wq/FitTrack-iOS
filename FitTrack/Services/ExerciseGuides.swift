import Foundation

public enum ExerciseGuides {
    public static func instructions(for exercise: ExerciseDefinition) -> [String] {
        if let custom = exercise.instructions, !custom.isEmpty {
            return custom
        }
        if let curated = curatedGuides[exercise.id] {
            return curated
        }
        return patternFallbackInstructions(for: exercise)
    }

    public static func extractYouTubeVideoID(from rawURL: String?) -> String? {
        guard let rawURL = rawURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawURL.isEmpty else {
            return nil
        }

        let normalized = (rawURL.hasPrefix("http://") || rawURL.hasPrefix("https://"))
            ? rawURL
            : "https://\(rawURL)"

        guard let components = URLComponents(string: normalized),
              let host = components.host?.lowercased()
                .replacingOccurrences(of: "www.", with: "")
                .replacingOccurrences(of: "m.", with: "")
                .replacingOccurrences(of: "music.", with: "") else {
            return nil
        }

        var candidate: String?
        let pathParts = components.path.split(separator: "/").map(String.init)

        if host == "youtu.be" {
            candidate = pathParts.first
        } else if host == "youtube.com" || host == "youtube-nocookie.com" {
            if pathParts.first == "watch" {
                candidate = components.queryItems?.first(where: { $0.name == "v" })?.value
            } else if pathParts.count >= 2,
                      ["embed", "shorts", "live"].contains(pathParts[0]) {
                candidate = pathParts[1]
            }
        }

        guard let id = candidate,
              id.count == 11,
              id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil else {
            return nil
        }
        return id
    }

    public static func youtubeSearchURL(for exerciseName: String) -> URL? {
        let query = "\(exerciseName) proper form"
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        return URL(string: "https://www.youtube.com/results?search_query=\(encoded)")
    }

    public static func youtubeWatchURL(videoID: String) -> URL? {
        URL(string: "https://www.youtube.com/watch?v=\(videoID)")
    }

    public static func youtubeEmbedURL(videoID: String) -> URL? {
        URL(string: "https://www.youtube.com/embed/\(videoID)?playsinline=1&rel=0")
    }

    public static func youtubeEmbedHTML(videoID: String) -> String {
        let src = youtubeEmbedURL(videoID: videoID)?.absoluteString ?? "https://www.youtube.com/embed/\(videoID)?playsinline=1&rel=0"
        return """
        <!DOCTYPE html>
        <html>
        <head>
            <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
            <meta name="referrer" content="strict-origin-when-cross-origin">
            <style>
                html, body {
                    margin: 0;
                    padding: 0;
                    width: 100%;
                    height: 100%;
                    background: #000;
                    overflow: hidden;
                }
                iframe {
                    width: 100%;
                    height: 100%;
                    border: 0;
                    display: block;
                }
            </style>
        </head>
        <body>
            <iframe
                src="\(src)"
                referrerpolicy="strict-origin-when-cross-origin"
                allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; fullscreen"
                allowfullscreen>
            </iframe>
        </body>
        </html>
        """
    }

    // MARK: - Pattern Fallback

    private static func patternFallbackInstructions(for exercise: ExerciseDefinition) -> [String] {
        let n = exercise.name.lowercased()
        let equip = exercise.equipment.trimmingCharacters(in: .whitespacesAndNewlines)
        let equipLower = equip.isEmpty ? "bodyweight" : equip.lowercased()

        func matches(_ pattern: String) -> Bool {
            n.range(of: pattern, options: .regularExpression) != nil
        }

        if exercise.kind == .cardio || matches(#"\b(run|running|jog|sprint|cycling|cycle|bike|treadmill|elliptical|stair)\b"#) {
            if matches(#"\b(cycling|cycle|bike)\b"#) || equipLower.contains("bike") || equipLower.contains("cycle") {
                return [
                    "Adjust your \(equipLower) seat height so your knee maintains a slight 25–35 degree bend at the bottom of the pedal stroke.",
                    "Warm up with 3–5 minutes of light spinning to establish a smooth, circular cadence around 80–95 RPM.",
                    "Maintain relaxed shoulders, neutral spine, and steady nasal or rhythmic breathing at your target effort.",
                    "Cool down with 2–3 minutes of low-resistance pedaling before finishing your session.",
                ]
            }
            return [
                "Begin \(exercise.name) with 3–5 minutes of easy movement or dynamic warm-up drills to prepare your joints and calves.",
                "Keep an upright posture with relaxed shoulders and a steady cadence using your \(equipLower) setup.",
                "Land softly beneath your center of mass and maintain controlled breathing aligned with your target pace or RPE.",
                "Finish with a 2–3 minute cool-down at low intensity to bring your heart rate down smoothly.",
            ]
        }

        if matches(#"\b(calf|calves)\b"#) {
            return [
                "Set up securely on the \(equipLower) with the balls of your feet firmly positioned on the platform edge and knees aligned.",
                "Lower your heels slowly into a full ankle dorsiflexion stretch at the bottom and pause briefly to remove bounce.",
                "Drive up through the balls of your feet and big toes to achieve peak plantarflexion contraction.",
                "Hold the top squeeze for a beat, then lower smoothly over 2–3 seconds to keep constant calf tension.",
            ]
        }

        if matches(#"\b(leg\s*curl|hamstring\s*curl)\b"#) {
            return [
                "Align your knee joints with the \(equipLower) pivot point and secure the pad comfortably against your lower calves.",
                "Press your hips and torso firmly into the bench or seat pad to prevent lumbar arching.",
                "Curl your heels smoothly toward your glutes through a full range of motion without lifting your hips.",
                "Pause briefly at peak hamstring contraction, then extend slowly back under control.",
            ]
        }

        if matches(#"\bleg\s*extension\b"#) {
            return [
                "Adjust the \(equipLower) backrest and ankle pad so your knees align cleanly with the pivot axis and the pad rests above your ankles.",
                "Grip the side handles tightly and anchor your hips into the seat throughout the set.",
                "Extend your knees smoothly to full lockout and squeeze your quadriceps for a beat at the top.",
                "Lower the weight slowly under control without letting the stack slam between reps.",
            ]
        }

        if matches(#"\b(back\s*extension|hyperextension)\b"#) {
            return [
                "Position the \(equipLower) pad just below your hip creases so your pelvis can hinge freely with a neutral spine.",
                "Brace your core, tuck your chin slightly, and keep your upper back flat as you hinge forward at the hips.",
                "Descend until you feel a controlled stretch in your hamstrings and glutes without rounding your lower back.",
                "Contract your glutes and spinal erectors to raise your torso back to a straight line without overextending.",
            ]
        }

        if matches(#"\b(hip\s*thrust|glute\s*bridge)\b"#) {
            return [
                "Set up with your upper back braced securely and the \(equipLower) load positioned comfortably across your hip crease.",
                "Plant your feet flat at roughly shoulder width so your shins are vertical when your hips reach full extension.",
                "Drive through your heels, keep your ribs tucked down, and squeeze your glutes hard at lockout.",
                "Lower your hips smoothly under control without letting your lower back arch.",
            ]
        }

        if matches(#"\b(deadlift|rdl|romanian)\b"#) {
            let isRdl = matches(#"\b(rdl|romanian)\b"#)
            return isRdl ? [
                "Stand tall holding the \(equipLower) at hip height with a soft, fixed bend in your knees and lats engaged.",
                "Push your hips straight backward while keeping the weight skimming close down your thighs and shins.",
                "Stop descending once your hips finish moving back and you feel a deep hamstring stretch with a flat spine.",
                "Drive your hips forward smoothly by squeezing your glutes and hamstrings back to upright lockout.",
            ] : [
                "Set your stance with mid-foot balanced and hinge at the hips to grip the \(equipLower) with a flat, neutral spine.",
                "Pull slack out of the setup, depress your lats, and brace your core tightly before initiating the lift.",
                "Push the floor away with your legs while keeping the load close to your center of mass.",
                "Lock out hips and knees together without leaning back, then hinge smoothly to lower under control.",
            ]
        }

        if matches(#"\b(squat|lunge|leg\s*press|step[\s-]?up|hack)\b"#) {
            return [
                "Establish a stable stance and secure the \(equipLower) load while bracing your core and keeping your chest proud.",
                "Initiate the descent smoothly by flexing at the hips and knees with knees tracking in line with your toes.",
                "Lower to a controlled, comfortable depth while keeping your heels planted and lower back neutral.",
                "Drive evenly through your mid-foot and heels to return to the starting position without locking your knees abruptly.",
            ]
        }

        if matches(#"\b(crunch|plank|leg\s*raise|sit[\s-]?up|ab\s*wheel|twist)\b"#) {
            if matches(#"\bplank\b"#) {
                return [
                    "Set up in a rigid straight line from head to heels using your \(equipLower) support with elbows stacked under shoulders.",
                    "Posteriorly tilt your pelvis slightly, squeeze your glutes, and brace your abs tightly.",
                    "Keep your neck neutral and avoid letting your hips sag or pike upward.",
                    "Breathe steadily behind your abdominal brace while holding full-body tension.",
                ]
            }
            return [
                "Set up securely with your \(equipLower) and stabilize your pelvis and lower back before initiating the rep.",
                "Exhale and curl your ribcage toward your pelvis—or lift your legs by flexing the spine—without swinging.",
                "Pause briefly at peak abdominal contraction to maximize core tension.",
                "Return slowly under control to the starting stretch without losing abdominal engagement.",
            ]
        }

        if matches(#"\b(pulldown|pull[\s-]?up|chin[\s-]?up)\b"#) {
            return [
                "Take a firm grip on the \(equipLower) slightly wider than or at shoulder width and hang or sit with arms fully extended.",
                "Brace your core and pull your shoulder blades down away from your ears before bending your elbows.",
                "Drive your elbows downward toward your ribs to bring the bar to your upper chest or chin above the bar.",
                "Control the return smoothly back to a full overhead lat stretch without using momentum.",
            ]
        }

        if matches(#"\brow\b"#) {
            return [
                "Set your torso in a stable, neutral-spine position with your \(equipLower) grip set and core braced.",
                "Initiate the pull by retracting your shoulder blades before driving your elbows straight back.",
                "Row smoothly toward your lower ribs or abdomen without twisting or jerking your torso.",
                "Pause briefly to squeeze your back, then extend your arms slowly into a controlled stretch.",
            ]
        }

        if matches(#"\b(fly|flye|crossover|pec\s*deck)\b"#) {
            let isRear = matches(#"\b(rear|reverse)\b"#)
            return isRear ? [
                "Set up with a stable torso and grasp the \(equipLower) handles with palms facing inward and a soft elbow bend.",
                "Keep your shoulder blades relaxed rather than shrugging up toward your ears.",
                "Sweep your arms outward in a wide arc until upper arms align with your torso.",
                "Squeeze your rear delts briefly at peak contraction, then return slowly under control.",
            ] : [
                "Set your shoulder blades back and down against the bench or stance and grip the \(equipLower) with a fixed slight elbow bend.",
                "Open your arms in a wide, controlled arc until you feel a comfortable stretch across your chest.",
                "Avoid dropping your elbows too far behind your torso or bending them into a press.",
                "Squeeze your pecs to bring your arms back together along the same wide arc.",
            ]
        }

        if matches(#"\bcurl\b"#) {
            return [
                "Stand or sit upright holding the \(equipLower) with your elbows pinned steadily close to your sides.",
                "Brace your core and keep your wrists neutral so your upper arms remain stationary.",
                "Curl the resistance smoothly upward until peak bicep contraction without swinging your torso.",
                "Lower slowly over 2–3 seconds back to near-full elbow extension to maintain constant tension.",
            ]
        }

        if matches(#"\b(pushdown|dip|tricep|skull\s*crusher|french\s*press|extension)\b"#) {
            return [
                "Stabilize your shoulders and anchor your upper arms in position using the \(equipLower) setup.",
                "Brace your core and keep your elbows tucked consistently rather than letting them flare wide.",
                "Extend smoothly through the elbows to full lockout and squeeze the triceps at peak contraction.",
                "Control the eccentric return back to a full tricep stretch without losing elbow position.",
            ]
        }

        if matches(#"\braise\b"#) {
            return [
                "Stand or sit tall holding the \(equipLower) with a slight bend in your elbows and a braced core.",
                "Raise your arms smoothly along your target plane up to shoulder height while leading with your elbows.",
                "Keep your traps relaxed and pause briefly at the top without swinging your torso.",
                "Lower slowly under control back to the starting position to keep steady tension on the delts.",
            ]
        }

        if matches(#"\b(press|push[\s-]?up)\b"#) {
            let isOverhead = matches(#"\b(overhead|shoulder|military|arnold)\b"#) || exercise.muscleGroup == .frontDelts
            return isOverhead ? [
                "Position the \(equipLower) at shoulder height with wrists stacked over elbows, glutes squeezed, and core braced.",
                "Tuck your ribs down so your lower back stays neutral throughout the lift.",
                "Press smoothly straight overhead until your arms reach controlled lockout aligned over mid-foot.",
                "Lower the resistance slowly back to shoulder level before beginning the next rep.",
            ] : [
                "Pin your shoulder blades back and down and stabilize your torso with your \(equipLower) setup.",
                "Lower under control toward mid-chest with elbows tucked roughly 45 degrees from your sides.",
                "Pause briefly at the bottom stretch without bouncing or letting your shoulders roll forward.",
                "Press smoothly back to full arm extension while maintaining a strong, braced position.",
            ]
        }

        return [
            "Set up \(exercise.name) with your \(equipLower) at a stable stance and brace your core before moving.",
            "Perform the primary motion for \(exercise.muscleGroup.rawValue) through a smooth, controlled range of motion.",
            "Pause briefly at peak contraction while keeping your posture and alignment steady.",
            "Return the weight slowly under control to the starting position without using momentum.",
        ]
    }

    // MARK: - Curated Guides (All 59 Built-in Exercises)

    public static let curatedGuides: [String: [String]] = [
        // CHEST
        "bench-press-barbell": [
            "Lie flat with eyes under the bar, feet planted, and shoulder blades pinched back and down.",
            "Grip slightly wider than shoulder width, unrack, and lower the bar with control to mid-chest.",
            "Keep elbows tucked around 45 degrees rather than flared straight out to protect your shoulders.",
            "Drive feet into the floor and press the bar back up to lockout without lifting your glutes.",
        ],
        "bench-press-dumbbell": [
            "Sit on a flat bench with dumbbells on your thighs, then kick them up as you lie back.",
            "Retract your shoulder blades and lower the dumbbells until they reach chest level with forearms vertical.",
            "Keep elbows angled roughly 45 degrees from your torso at the bottom stretch.",
            "Press the dumbbells smoothly up and slightly inward until arms are extended.",
        ],
        "incline-bench-press-barbell": [
            "Set the bench to a 30–45 degree incline and lock your upper back and shoulders into the pad.",
            "Unrack the bar over your upper chest with wrists stacked directly above your elbows.",
            "Lower the bar under control to your upper chest just below the collarbone.",
            "Press smoothly back up along the same path without letting your shoulders roll forward.",
        ],
        "incline-db-press": [
            "Set the bench to 30–45 degrees, retract your shoulder blades, and hold dumbbells above your upper chest.",
            "Lower the weights slowly until your upper arms are parallel to or slightly below the torso.",
            "Maintain a 45-degree elbow angle and keep wrists neutral throughout the descent.",
            "Press the dumbbells back up smoothly without clanging them together at the top.",
        ],
        "chest-fly-dumbbell": [
            "Lie on a flat bench holding dumbbells directly over your chest with palms facing each other.",
            "Maintain a slight, fixed bend in your elbows as you open your arms wide in a controlled arc.",
            "Lower until you feel a deep stretch across your pecs without dropping elbows too low.",
            "Squeeze your chest to bring the dumbbells back together along the same wide arc.",
        ],
        "chest-fly-cable": [
            "Set both pulleys to chest height, grab the handles, and step forward into a staggered stance.",
            "Keep your chest proud, shoulders down, and a slight fixed bend in both elbows.",
            "Bring your hands together in front of your sternum in a wide hugging motion.",
            "Pause and squeeze your pecs at peak contraction, then control the cables back to a stretch.",
        ],
        "cable-crossover": [
            "Set pulleys above shoulder height, grip both handles, and step forward with a slight torso lean.",
            "Keep your core braced and elbows slightly bent throughout the entire repetition.",
            "Sweep your arms downward and across until your hands meet in front of your lower chest.",
            "Control the return back up until you feel a controlled chest stretch.",
        ],
        "chest-press-machine": [
            "Adjust the seat so the handles align with mid-chest and pin your shoulder blades to the backrest.",
            "Grip the handles firmly with wrists straight and feet flat on the floor.",
            "Press forward smoothly until your arms are nearly locked out without protracting your shoulders.",
            "Return the handles slowly until the weight stack stops just shy of resting.",
        ],
        "incline-chest-press-machine": [
            "Adjust the seat height so the handles align with your upper chest and plant your feet flat on the floor.",
            "Pin your shoulder blades back and down against the backrest and grip the handles with neutral wrists.",
            "Press the handles smoothly forward and upward until your arms are nearly locked out without rolling your shoulders forward.",
            "Lower the handles under control until your hands return to upper-chest level just shy of the weight stack resting.",
        ],
        "chest-fly-machine": [
            "Adjust the seat so the handles sit at mid-chest height and keep your upper back pressed firmly into the pad.",
            "Grip the handles with a slight, fixed bend in your elbows and shoulders depressed away from your ears.",
            "Bring the handles together in a wide arc until they meet in front of your sternum, squeezing your pecs hard.",
            "Open your arms slowly under control back to a comfortable chest stretch without letting your shoulders roll forward.",
        ],
        "push-up": [
            "Place hands slightly wider than shoulder width and form a straight rigid line from head to heels.",
            "Brace your abs and glutes so your hips neither sag nor pike upward.",
            "Lower your chest toward the floor with elbows tucked at about 45 degrees.",
            "Push firmly through your palms back to full arm extension.",
        ],

        // BACK
        "barbell-row": [
            "Hinge at the hips with a flat back until your torso is roughly 30–45 degrees above parallel.",
            "Grip the bar just outside shoulder width and brace your core tightly before pulling.",
            "Drive your elbows back to row the bar into your lower ribs or upper abdomen.",
            "Lower the bar under control to full arm extension without jerking your torso.",
        ],
        "dumbbell-row": [
            "Brace one hand and knee on a bench (or hand on a rack) with your back flat and parallel to the floor.",
            "Let the dumbbell hang at full arm extension to stretch the lat.",
            "Pull the dumbbell toward your hip by driving your elbow straight back past your torso.",
            "Lower the weight slowly back to a full stretch without twisting your spine.",
        ],
        "seated-row-cable": [
            "Sit tall with knees slightly bent, chest lifted, and shoulders depressed away from your ears.",
            "Initiate the pull by squeezing your shoulder blades together first.",
            "Row the handle smoothly into your lower abdomen while keeping your torso upright.",
            "Extend your arms slowly forward to feel a controlled mid-back stretch without rounding.",
        ],
        "single-arm-iso-row": [
            "Set the chest pad so your working arm reaches the handle comfortably with a slight forward stretch, and brace your torso against the pad.",
            "Grip the handle with one hand, depress your shoulder blade, and keep your non-working hand braced on the frame.",
            "Drive your elbow straight back close to your hip until your hand reaches your lower ribs, squeezing your lat at peak contraction.",
            "Extend your arm slowly forward to a full lat stretch without twisting your torso away from the pad.",
        ],
        "lat-pulldown": [
            "Lock your thighs firmly under the pad and grip the bar slightly wider than shoulder width.",
            "Lean back slightly, lift your chest, and pull your shoulder blades down before bending your elbows.",
            "Drive your elbows down toward your sides to pull the bar to your upper chest.",
            "Control the bar smoothly back up to a full overhead stretch.",
        ],
        "pull-up-bodyweight": [
            "Hang from the bar with an overhand grip slightly wider than shoulder width and shoulders engaged.",
            "Brace your core and legs together to eliminate swinging.",
            "Pull your chest toward the bar by driving your elbows down and back until your chin clears.",
            "Lower yourself under full control back to a straight-arm hang.",
        ],
        "pull-up": [
            "Secure your dip belt or dumbbell weight, then take an overhand grip slightly wider than shoulders.",
            "Engage your lats by pulling your shoulder blades down before initiating the pull.",
            "Drive your elbows down smoothly until your chin clears the bar without kicking.",
            "Lower slowly to a full dead hang to keep tension on the lats.",
        ],
        "pull-up-assisted": [
            "Select your counterweight, kneel or stand steadily on the platform, and take an overhand grip.",
            "Keep your chest tall and pull your shoulder blades down away from your ears.",
            "Drive your elbows down until your chin rises cleanly above the bar.",
            "Lower with control all the way to full arm extension before the next rep.",
        ],
        "chin-up-bodyweight": [
            "Grip the bar with palms facing you at shoulder width and hang with active shoulders.",
            "Brace your core and keep your ribs tucked down throughout the movement.",
            "Pull smoothly until your chin clears the bar, focusing on driving elbows down.",
            "Lower yourself slowly back to full extension.",
        ],
        "chin-up-weighted": [
            "Attach your load securely and grab the bar with an underhand, shoulder-width grip.",
            "Start from a controlled hang with shoulders packed down and core braced.",
            "Pull your upper chest toward the bar until your chin clears cleanly.",
            "Control the eccentric descent all the way to straight arms.",
        ],
        "face-pull": [
            "Set a rope attachment at upper-chest or eye height and step back into a staggered stance.",
            "Grip the rope with thumbs pointing back toward you and brace your core.",
            "Pull the center of the rope toward your forehead while separating the ends and rotating externally.",
            "Squeeze your rear delts and upper back for a beat, then return smoothly.",
        ],
        "pullover-dumbbell": [
            "Lie across or along a flat bench holding one dumbbell with both hands over your chest.",
            "Keep a slight, steady bend in your elbows and brace your abs so your ribs stay down.",
            "Lower the dumbbell slowly behind your head until you feel a deep stretch in your lats.",
            "Pull the dumbbell back over your chest using your lats and upper torso.",
        ],
        "back-extension-weighted": [
            "Adjust the pad just below your hip creases so your pelvis can hinge freely without blocking.",
            "Hold a weight plate or dumbbell snugly against your chest and keep your spine neutral.",
            "Hinge forward at the hips with control until your torso approaches 60–90 degrees.",
            "Squeeze your glutes and lower back to raise your torso back to a straight line without hyperextending.",
        ],

        // SHOULDERS
        "overhead-press": [
            "Unrack the barbell at collarbone height with hands just outside shoulder width and wrists straight.",
            "Brace your abs and glutes tightly so your lower back stays neutral.",
            "Press the bar straight up, moving your head slightly back then through once the bar passes.",
            "Lower the bar under control back to your upper chest.",
        ],
        "overhead-press-dumbbell": [
            "Stand tall holding dumbbells at shoulder height with palms facing forward and core braced.",
            "Press both dumbbells smoothly overhead until your biceps align near your ears.",
            "Avoid flaring your ribs or leaning backward as you lock out.",
            "Lower the dumbbells slowly back to shoulder level.",
        ],
        "military-press-barbell": [
            "Set your heels together or hip-width with knees locked and glutes and abs braced hard.",
            "Grip the bar just outside your shoulders with elbows slightly in front of the bar.",
            "Press strictly overhead without any leg drive until arms are fully locked out.",
            "Control the descent back to your front delts before starting the next rep.",
        ],
        "seated-shoulder-press-dumbbell": [
            "Sit against an upright bench with your lower back supported and feet planted firmly.",
            "Start with dumbbells at ear level and elbows angled slightly forward of your torso.",
            "Press the weights overhead in a smooth arc until arms are extended.",
            "Lower under control back to ear height without bouncing.",
        ],
        "arnold-press": [
            "Sit upright or stand tall holding dumbbells at upper-chest height with palms facing toward you and elbows tucked in front.",
            "Brace your core and begin pressing the dumbbells overhead while smoothly rotating your palms outward.",
            "Finish with palms facing forward and arms extended overhead without flaring your ribs or arching your lower back.",
            "Lower the dumbbells under control while rotating your palms back toward your chest to the starting position.",
        ],
        "lateral-raise": [
            "Stand upright holding dumbbells at your sides with a slight bend in your elbows.",
            "Raise your arms out in the scapular plane (slightly forward of your torso) to shoulder height.",
            "Lead with your elbows and keep your traps relaxed rather than shrugging.",
            "Lower the dumbbells slowly over 2–3 seconds to maintain tension.",
        ],
        "lateral-raise-cable": [
            "Set the pulley to the lowest notch, stand sideways, and hold the handle with your outside hand.",
            "Keep a slight bend in your elbow and brace your torso so you do not lean excessively.",
            "Sweep your arm out and up until your hand reaches shoulder height.",
            "Control the cable back down without letting the weight stack touch.",
        ],
        "lateral-raise-machine": [
            "Adjust the seat so your shoulder joints line up directly with the machine pivot axis.",
            "Place your forearms firmly against the pads and keep your chest upright.",
            "Drive your elbows outward and upward until your upper arms are parallel to the floor.",
            "Lower the pads slowly back to the start position.",
        ],
        "rear-delt-fly-dumbbell": [
            "Hinge forward at the hips with a flat back until your torso is nearly parallel to the floor.",
            "Hold dumbbells beneath your chest with palms facing each other and elbows slightly bent.",
            "Sweep your arms out wide to the sides until upper arms align with your torso.",
            "Pause briefly to squeeze your rear delts, then lower with control.",
        ],

        // ARMS
        "bicep-curl-barbell": [
            "Stand tall holding a barbell with an underhand, shoulder-width grip and elbows by your sides.",
            "Brace your core and glutes so your torso stays completely still.",
            "Curl the bar upward smoothly until your forearms reach vertical.",
            "Lower the bar slowly back to full elbow extension.",
        ],
        "bicep-curl-dumbbell": [
            "Stand or sit holding dumbbells at your sides with palms facing inward or forward.",
            "Keep your upper arms pinned quietly beside your ribs.",
            "Curl the weights up while supinating (turning palms up) and squeeze the biceps at the top.",
            "Lower slowly all the way down without swinging.",
        ],
        "bicep-curl-cable": [
            "Attach a straight or EZ handle to a low pulley and stand tall with elbows tucked at your sides.",
            "Keep your shoulders back and wrists neutral throughout the curl.",
            "Curl the handle upward smoothly against constant cable tension.",
            "Control the return back to full arm extension.",
        ],
        "incline-curl-dumbbell": [
            "Set a bench to 45–60 degrees and rest your back and head firmly against the pad.",
            "Let your arms hang straight down behind your torso for a deep long-head bicep stretch.",
            "Curl the dumbbells upward while keeping your elbows pointed down and back.",
            "Lower slowly back into the full stretch at the bottom of every rep.",
        ],
        "hammer-curl-cable": [
            "Attach a rope to a low pulley and hold the ends with a neutral (palms-facing) grip.",
            "Pin your elbows close to your sides and stand upright with a braced core.",
            "Curl your thumbs toward your shoulders without letting your elbows drift forward.",
            "Lower the rope under control until your arms are fully extended.",
        ],
        "ez-bar-curl": [
            "Grip the angled inner or outer curves of the EZ bar with wrists comfortably aligned.",
            "Keep your elbows tucked at your sides and shoulders relaxed.",
            "Curl the bar smoothly up toward shoulder level without leaning back.",
            "Lower the bar slowly to a full stretch at the bottom.",
        ],
        "bicep-curl-machine": [
            "Adjust the seat height so the backs of your upper arms rest flat on the pad and your elbows align with the machine pivot axis.",
            "Grip the handles with an underhand grip and keep your shoulders relaxed and pressed down.",
            "Curl the handles upward smoothly toward your shoulders, squeezing your biceps at peak contraction.",
            "Lower the weight slowly back to near-full arm extension without letting the stack slam.",
        ],
        "incline-hammer-curl-dumbbell": [
            "Set an incline bench to 45–60 degrees and rest your back and head firmly against the pad with dumbbells hanging straight down.",
            "Hold the dumbbells with a neutral (palms-facing-each-other) grip and keep your elbows pointed down and slightly back.",
            "Curl the weights upward smoothly without letting your elbows drift forward or swinging your torso.",
            "Lower the dumbbells slowly all the way back to a full stretch at the bottom of every rep.",
        ],
        "dip-bodyweight": [
            "Support yourself on parallel bars with arms locked out and shoulders pushed down.",
            "Keep your torso upright to emphasize triceps or lean slightly forward for lower chest.",
            "Lower smoothly until your upper arms reach parallel to the floor.",
            "Press firmly through your palms back to full elbow lockout.",
        ],
        "dip-weighted": [
            "Secure your dip belt weight and lock out firmly at the top of the parallel bars.",
            "Depress your shoulder blades and brace your core to keep the weight steady.",
            "Descend under control until your elbows reach roughly 90 degrees.",
            "Drive straight back up to full lockout without shrugging.",
        ],
        "tricep-pushdown": [
            "Attach a straight bar or rope to a high pulley and pin your elbows tight to your sides.",
            "Hinge slightly forward at the hips and brace your core.",
            "Extend your forearms downward until your elbows lock out cleanly.",
            "Return the handle slowly until your forearms reach just above parallel.",
        ],
        "v-handle-tricep-pushdown-cable": [
            "Grip the V-bar on a high pulley with wrists neutral and elbows locked to your ribs.",
            "Keep your chest tall and shoulders down throughout the set.",
            "Press the V-bar straight down until your arms reach full extension.",
            "Control the upward return to roughly a 90-degree elbow angle.",
        ],
        "overhead-tricep-extension-cable": [
            "Set a rope at a low or mid pulley, face away, and step forward with elbows bent overhead.",
            "Keep your upper arms angled up beside your head and brace your abs.",
            "Extend your elbows smoothly forward and upward until arms are straight.",
            "Lower the rope behind your head under control for a deep tricep stretch.",
        ],
        "tricep-extension-dumbbell": [
            "Hold a dumbbell overhead with both hands (or one hand) and keep elbows pointed upward.",
            "Brace your core so your lower back does not arch.",
            "Lower the dumbbell behind your head by bending only at the elbows.",
            "Extend your arms smoothly back to full lockout overhead.",
        ],
        "incline-tricep-extension-dumbbell": [
            "Lie back on a 30–45 degree incline bench holding dumbbells with arms extended overhead.",
            "Angle your upper arms slightly back behind vertical to keep continuous tension.",
            "Bend at the elbows to lower the dumbbells beside your head.",
            "Press your forearms back up to lockout without moving your upper arms.",
        ],
        "skull-crusher-barbell": [
            "Lie flat on a bench holding a barbell or EZ bar above your upper chest with shoulder-width grip.",
            "Angle your upper arms slightly back toward your head and keep them fixed.",
            "Bend your elbows to lower the bar smoothly toward your forehead or just behind your crown.",
            "Extend your elbows forcefully back to the starting lockout.",
        ],
        "french-press": [
            "Sit upright or lie on a slight incline holding an EZ bar overhead with palms facing forward.",
            "Keep your elbows tucked in rather than flaring wide and brace your core.",
            "Lower the bar behind your head until your forearms pass parallel.",
            "Drive through your triceps to extend your elbows back to the top.",
        ],

        // LEGS
        "back-squat-barbell": [
            "Set the bar across your upper back, unrack, and take a balanced shoulder-width stance.",
            "Take a deep breath into your brace and initiate by bending hips and knees together.",
            "Descend under control until your hip crease reaches at least parallel with knees tracking over toes.",
            "Drive evenly through your mid-foot back to a strong upright lockout.",
        ],
        "high-bar-squat-barbell": [
            "Rest the barbell high on top of your traps and pull your elbows down under the bar.",
            "Brace your core and keep your torso as upright as possible as you descend.",
            "Sit straight down between your heels into full depth with knees tracking forward over toes.",
            "Push through your mid-foot and quads to stand tall without pitching forward.",
        ],
        "goblet-squat": [
            "Hold a dumbbell vertically against your upper chest with elbows tucked underneath.",
            "Stand slightly wider than shoulder width with toes turned out comfortably.",
            "Squat deep between your knees while keeping your chest upright and heels flat.",
            "Drive through your feet to stand back up and squeeze your glutes at the top.",
        ],
        "bulgarian-split-squat": [
            "Place your rear foot on a bench behind you and step your front foot far enough forward for balance.",
            "Brace your core with a slight forward torso lean and hold dumbbells at your sides.",
            "Lower your back knee toward the floor while keeping your front knee aligned over your toes.",
            "Push firmly through your front mid-foot and heel to return to the top.",
        ],
        "leg-press": [
            "Place your feet shoulder-width apart on the sled and keep your lower back flat against the pad.",
            "Release the safety catches and brace your core before bending your knees.",
            "Lower the sled smoothly until your knees reach at least 90 degrees without your hips curling up.",
            "Press through your full foot back to just short of knee lockout.",
        ],
        "leg-press-45-degrees": [
            "Position your feet mid-platform at shoulder width with toes turned slightly outward.",
            "Grip the side handles tightly to anchor your hips and lower back into the seat.",
            "Lower the carriage under control until thighs approach your torso without lumbar rounding.",
            "Drive evenly through heels and mid-foot back to the starting position.",
        ],
        "leg-extension": [
            "Align your knee joint with the machine pivot point and set the ankle pad just above your shoes.",
            "Grip the side handles and keep your hips planted firmly in the seat.",
            "Extend your knees smoothly until your legs are straight and squeeze your quads at the top.",
            "Lower the weight slowly without letting the stack slam.",
        ],
        "single-leg-leg-extension": [
            "Align your working knee with the machine pivot axis and brace your torso against the backrest.",
            "Extend one leg smoothly to full lockout and hold peak quad contraction for a beat.",
            "Lower the pad slowly under control to the starting angle.",
            "Complete all reps on one side before switching to the other leg.",
        ],
        "walking-lunge-dumbbell": [
            "Stand tall holding dumbbells at your sides and take a controlled medium-long step forward.",
            "Lower your back knee smoothly toward the ground with your front shin nearly vertical.",
            "Push through your front heel and mid-foot to step directly into the next stride.",
            "Keep your torso upright and core braced throughout every step.",
        ],
        "deadlift-barbell": [
            "Stand with mid-foot under the barbell, hinge down to grip just outside your knees, and flatten your back.",
            "Pull the slack out of the bar, engage your lats, and brace your core tightly.",
            "Push the floor away with your legs while keeping the bar dragging close up your shins and thighs.",
            "Lock out hips and knees together at the top, then hinge back down under control.",
        ],
        "romanian-deadlift": [
            "Start standing tall holding the barbell at hip level with knees unlocked and lats engaged.",
            "Push your hips straight back while keeping the bar skimming close down your thighs and shins.",
            "Stop when your hips stop moving back and you feel a deep hamstring stretch with a flat back.",
            "Drive your hips forward to stand tall and squeeze your glutes at lockout.",
        ],
        "romanian-deadlift-dumbbell": [
            "Hold dumbbells in front of your thighs with knees slightly bent and shoulders pulled back.",
            "Hinge at the hips by pushing your glutes backward while keeping the dumbbells close to your legs.",
            "Descend until you feel maximum hamstring tension without rounding your lower back.",
            "Drive your hips forward smoothly back to upright standing.",
        ],
        "hamstring-curl": [
            "Align your knee joint with the machine pivot and secure the pad comfortably against your lower calves.",
            "Keep your hips and torso pressed firmly against the pad throughout the movement.",
            "Curl your heels toward your glutes smoothly without lifting your pelvis.",
            "Lower the weight slowly back to near-full knee extension.",
        ],
        "leg-curl": [
            "Set the machine pivot inline with your knees and lock the thigh or hip pad securely.",
            "Flex your ankles slightly and curl the pad through a full range of motion.",
            "Pause briefly at peak hamstring contraction.",
            "Control the return smoothly to keep continuous tension on the hamstrings.",
        ],
        "single-leg-lying-leg-curl": [
            "Lie face down with your knee aligned to the machine pivot and hips pressed into the bench.",
            "Curl one heel smoothly toward your glute while keeping your pelvis flat.",
            "Pause at the top contraction, then lower slowly over 2–3 seconds.",
            "Finish all reps on one leg before switching sides.",
        ],
        "kettlebell-swing": [
            "Stand slightly wider than shoulder width with the kettlebell a foot in front of you.",
            "Hike the bell high between your thighs with a flat back and knees slightly bent.",
            "Snap your hips forward explosively to float the kettlebell to chest height with straight arms.",
            "Let the bell fall back into your hip hinge and absorb the momentum smoothly.",
        ],
        "standing-calf-raise": [
            "Place the balls of your feet on the platform edge with shoulders snug under the pads.",
            "Lower your heels slowly into a deep ankle stretch at the bottom for a 1-second pause.",
            "Drive straight up onto your big toes as high as possible and squeeze your calves.",
            "Lower back down under control without bouncing at the bottom.",
        ],

        // GLUTES
        "hip-thrust-barbell": [
            "Rest your upper back (just below shoulder blades) on the bench with a padded barbell across your hip crease.",
            "Plant your feet flat so your shins are vertical when your hips reach full extension.",
            "Drive through your heels, tuck your chin slightly, and squeeze your glutes hard at the top.",
            "Lower your hips smoothly under control without overarching your lower back.",
        ],
        "hip-thrust-machine": [
            "Set the back pad just below your shoulder blades and fasten the belt snugly across your hips.",
            "Place your feet flat on the platform with shins vertical at top lockout.",
            "Push through your heels to extend your hips fully and hold the glute squeeze for a beat.",
            "Control the weight back down to the bottom without losing pelvic control.",
        ],

        // CORE
        "plank": [
            "Set your forearms on the floor with elbows directly under shoulders and legs extended straight.",
            "Tuck your pelvis slightly, squeeze your glutes, and brace your abs as if bracing for a punch.",
            "Keep your head neutral and body in one straight line without letting hips sag or pike.",
            "Breathe steadily through your ribs while holding full-body tension.",
        ],
        "hanging-leg-raise": [
            "Hang from a pull-up bar with shoulders active and legs straight together.",
            "Initiate by curling your pelvis upward toward your ribs rather than just swinging your legs.",
            "Raise your legs to hip height or higher with smooth control.",
            "Lower slowly back to the start position without swinging.",
        ],
        "sit-up": [
            "Lie on your back with knees bent, feet anchored or flat, and hands lightly behind your head or across chest.",
            "Exhale and curl your spine up smoothly one vertebra at a time.",
            "Sit tall at the top without yanking on your neck.",
            "Lower your torso back to the floor under control.",
        ],
        "reverse-abs-crunch": [
            "Lie flat on your back with arms at your sides and knees bent at 90 degrees.",
            "Press your lower back into the floor and curl your knees and hips upward toward your chest.",
            "Pause briefly as your tailbone lifts off the floor and squeeze your lower abs.",
            "Lower your hips and legs slowly back down without letting your lower back arch.",
        ],
        "cable-crunch": [
            "Kneel facing a high pulley holding the rope ends beside your temples or upper chest.",
            "Keep your hips stationary over your knees and brace your core.",
            "Exhale and curl your ribcage downward toward your pelvis until your elbows approach your thighs.",
            "Return slowly to the starting upright torso position while keeping tension on your abs.",
        ],

        // CARDIO
        "outdoor-running": [
            "Start with 3–5 minutes of brisk walking or easy jogging to warm up your joints and calves.",
            "Maintain tall posture with a slight forward lean from the ankles and relaxed shoulders.",
            "Land softly beneath your center of mass with a quick, steady cadence.",
            "Finish with a brief cool-down walk to gradually bring your heart rate down.",
        ],
        "zone2-cycling": [
            "Adjust saddle height so your knee retains a slight bend at the bottom of the pedal stroke.",
            "Maintain a smooth, even cadence around 80–95 RPM with relaxed upper body posture.",
            "Keep effort at a conversational aerobic pace where you can breathe steadily through your nose or short sentences.",
            "Spin at light resistance for 3–5 minutes at the end to cool down.",
        ],
        "walk": [
            "Stand tall with your head up, shoulders relaxed, and core lightly engaged.",
            "Step forward smoothly, rolling from heel to toe with a natural, brisk stride length.",
            "Swing your arms naturally at your sides with elbows bent roughly 90 degrees to maintain rhythm.",
            "Keep steady breathing and a consistent pace for your target distance or duration.",
        ],
        "jumping-jack": [
            "Stand upright with your feet together, knees soft, and arms resting at your sides.",
            "Jump your feet out past shoulder width while simultaneously swinging both arms overhead.",
            "Land softly on the balls of your feet with knees slightly bent to absorb impact.",
            "Immediately jump your feet back together and lower your arms to the starting position in a smooth, continuous rhythm.",
        ],
    ]
}
