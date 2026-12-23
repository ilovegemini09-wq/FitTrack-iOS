import Foundation

public enum ExerciseGuides {
    public static func instructions(
        for exercise: ExerciseDefinition,
        languageCode: String = AppLocalization.effectiveLanguageCode()
    ) -> [String] {
        if let custom = exercise.instructions, !custom.isEmpty {
            return custom
        }
        if languageCode == "vi" {
            if let otaVI = ContentBundleStore.shared.guides?.vi[exercise.id], !otaVI.isEmpty {
                return otaVI
            }
            if let curatedVI = curatedGuidesVI[exercise.id] {
                return curatedVI
            }
            return patternFallbackInstructionsVI(for: exercise)
        }
        if let otaEN = ContentBundleStore.shared.guides?.en[exercise.id], !otaEN.isEmpty {
            return otaEN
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

    public static func youtubeSearchURL(
        for exerciseName: String,
        languageCode: String = AppLocalization.effectiveLanguageCode()
    ) -> URL? {
        let suffix = languageCode == "vi" ? "hướng dẫn kỹ thuật" : "proper form"
        let query = "\(exerciseName) \(suffix)"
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

    // MARK: - Curated Guides (All 112 Built-in Exercises)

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
        "pec-deck": [
            "Set the seat height so your forearms or handles align cleanly with mid-chest and press your upper back into the pad.",
            "Pin your shoulder blades back and down before gripping the handles or resting forearms on the pads.",
            "Squeeze your pecs to bring the arms together in front of your sternum and hold the contraction for a beat.",
            "Open slowly under control until you feel a comfortable chest stretch without letting your shoulders roll forward.",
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
        "chest-supported-row": [
            "Adjust the seat and chest pad so your upper chest rests firmly on the pad while your arms reach the handles at full stretch.",
            "Grip the handles, depress your shoulder blades, and keep your chest glued to the pad throughout the set.",
            "Pull your elbows back smoothly toward your ribs and squeeze your mid-back at peak contraction.",
            "Lower the weight slowly under control back to full arm extension.",
        ],
        "t-bar-row": [
            "Stand over the T-bar or landmine setup with feet shoulder-width apart and hinge your hips back to a flat 45-degree torso angle.",
            "Grip the handles with straight arms, depress your lats, and brace your core tightly.",
            "Row the weight smoothly toward your upper abdomen while keeping your chest lifted and lower back neutral.",
            "Lower the bar under control to full arm extension without jerking your torso upright.",
        ],
        "lat-pulldown": [
            "Lock your thighs firmly under the pad and grip the bar slightly wider than shoulder width.",
            "Lean back slightly, lift your chest, and pull your shoulder blades down before bending your elbows.",
            "Drive your elbows down toward your sides to pull the bar to your upper chest.",
            "Control the bar smoothly back up to a full overhead stretch.",
        ],
        "straight-arm-pulldown": [
            "Attach a straight bar or rope to a high pulley, step back, and hinge slightly at the hips with a flat back.",
            "Lock a soft, fixed bend into your elbows and engage your lats to pull your shoulders down.",
            "Sweep the bar downward in a smooth arc toward your thighs while keeping your arms nearly straight.",
            "Control the bar slowly back overhead until you feel a deep stretch across your lats.",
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
        "reverse-pec-deck": [
            "Face the pec deck pad with the seat adjusted so the handles sit directly at shoulder height.",
            "Grip the handles with palms facing inward or downward, shoulders relaxed away from your ears, and elbows softly bent.",
            "Sweep your arms back in a wide horizontal arc until your upper arms align with your torso.",
            "Pause for a beat to squeeze your rear delts, then return slowly without letting the stack touch.",
        ],
        "shrugs-dumbbell": [
            "Stand upright holding dumbbells at your sides with arms straight, chest proud, and core braced.",
            "Elevate your shoulders straight up toward your ears (and slightly back) without rolling them in circles.",
            "Hold the peak trap squeeze at the top for a full second.",
            "Lower the dumbbells slowly under control to a complete shoulder-blade stretch.",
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
        "preacher-curl": [
            "Adjust the preacher bench seat so your armpits rest comfortably over the top edge of the pad and your upper arms sit flat.",
            "Grip the EZ bar with an underhand grip and brace your torso against the pad.",
            "Curl the bar smoothly upward toward your shoulders without lifting your elbows off the pad.",
            "Lower slowly over 2–3 seconds to near-full extension without hyperextending your elbows.",
        ],
        "concentration-curl": [
            "Sit on a bench with legs wide and brace the back of your working upper arm firmly against your inner thigh.",
            "Let the dumbbell hang with arm extended and palm facing forward.",
            "Curl the weight smoothly toward your shoulder while keeping your upper arm completely pinned against your leg.",
            "Squeeze your bicep at the top, then lower slowly under full control.",
        ],
        "hammer-curl-dumbbell": [
            "Stand or sit tall holding dumbbells at your sides with a neutral (palms-facing-each-other) grip.",
            "Pin your elbows close to your ribs and brace your core so your torso stays still.",
            "Curl the dumbbells smoothly upward toward your shoulders without rotating your wrists.",
            "Lower the weights slowly back to full arm extension.",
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
        "close-grip-bench-press": [
            "Lie flat on the bench and grip the barbell at roughly shoulder width with wrists stacked over forearms.",
            "Unrack the bar and tuck your elbows close to your sides at roughly 30 degrees as you lower.",
            "Touch the lower chest or sternum lightly under full control.",
            "Drive the bar smoothly back up to lockout by extending forcefully through your triceps.",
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
        "tricep-kickback-dumbbell": [
            "Hinge forward at the hips with a flat back (or brace one hand on a bench) and raise your upper arm parallel to your torso.",
            "Keep your upper arm pinned tightly beside your ribs throughout the entire set.",
            "Extend your forearm straight back until your arm is fully locked out and squeeze your tricep.",
            "Lower the dumbbell slowly back to a 90-degree elbow angle without swinging.",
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
        "hack-squat-machine": [
            "Press your upper back and hips flat against the pad and place feet shoulder-width apart on the footplate.",
            "Release the safety stops, brace your core tightly, and keep your heels glued to the platform.",
            "Lower smoothly into deep knee flexion until your hamstrings approach your calves without your lower back lifting.",
            "Drive evenly through your mid-foot back to near-full lockout.",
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
        "step-up-dumbbell": [
            "Stand facing a sturdy box or bench (knee height or slightly below) holding dumbbells at your sides.",
            "Plant one full foot squarely on the box and lean your torso slightly forward over that front foot.",
            "Drive firmly through your elevated heel and mid-foot without pushing off your back toes.",
            "Lower yourself slowly back down under full control and complete all reps before switching sides.",
        ],
        "reverse-lunge-dumbbell": [
            "Stand tall holding dumbbells at your sides with feet hip-width apart and core braced.",
            "Step one foot smoothly backward and lower your back knee toward the floor while keeping your front shin near vertical.",
            "Keep a slight forward torso lean for glute engagement or upright posture for more quads.",
            "Drive through your front mid-foot and heel to return to standing.",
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
        "seated-leg-curl": [
            "Adjust the backrest and align your knees with the machine pivot, then lock the lap pad snugly over your thighs.",
            "Start with legs extended out in front to feel a deep hamstring stretch.",
            "Pull your heels smoothly down and under the seat through a full range of motion.",
            "Control the return slowly back to the starting stretch without letting the stack rest.",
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
        "hip-abduction-machine": [
            "Sit upright (or lean slightly forward for extra upper-glute bias) with outer knees resting against the pads.",
            "Brace your core and keep your pelvis anchored against the seat.",
            "Press your knees outward smoothly as wide as your hip mobility comfortably allows.",
            "Hold the peak outer-glute squeeze for a beat, then return slowly under control.",
        ],
        "hip-adduction-machine": [
            "Sit firmly against the backrest with the inner pads positioned cleanly against your inner knees or thighs.",
            "Start from a controlled, comfortable stretch without forcing your hip joints.",
            "Squeeze your inner thighs together smoothly until the pads meet in front of you.",
            "Open your legs slowly under control back to the starting stretch.",
        ],
        "standing-calf-raise": [
            "Place the balls of your feet on the platform edge with shoulders snug under the pads.",
            "Lower your heels slowly into a deep ankle stretch at the bottom for a 1-second pause.",
            "Drive straight up onto your big toes as high as possible and squeeze your calves.",
            "Lower back down under control without bouncing at the bottom.",
        ],
        "seated-calf-raise": [
            "Sit with the balls of your feet on the footplate and lock the knee pad snugly over your lower thighs.",
            "Lower your heels all the way down into a deep stretch and pause for 1 second to eliminate bounce.",
            "Press up forcefully through the balls of your feet and squeeze your calves at the top.",
            "Lower smoothly over 2–3 seconds for full soleus tension.",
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
        "cable-glute-kickback": [
            "Secure an ankle cuff to a low pulley, face the machine, and brace both hands on the frame with a slight torso lean.",
            "Keep your standing knee soft, core braced, and lower back completely neutral.",
            "Kick your cuffed leg smoothly backward and slightly outward by squeezing your glute—not arching your spine.",
            "Pause briefly at peak extension, then return slowly under control.",
        ],
        "glute-bridge-barbell": [
            "Lie flat on the floor with knees bent, feet planted shoulder-width apart, and a padded barbell across your hip crease.",
            "Brace your abs and tuck your ribs down so your lower back stays neutral.",
            "Drive through your heels to lift your hips until thighs and torso form a straight line, squeezing glutes hard.",
            "Lower your hips smoothly back toward the floor under control.",
        ],
        "glute-bridge-dumbbell": [
            "Lie on your back with knees bent, feet flat on the floor, and a dumbbell resting securely across your hip crease.",
            "Tuck your pelvis slightly and brace your core before pressing.",
            "Drive through your heels to bridge your hips upward and squeeze your glutes at peak lockout.",
            "Lower smoothly under control without losing abdominal tension.",
        ],
        "sumo-deadlift-barbell": [
            "Take a wide stance with toes pointed out 30–45 degrees and grip the barbell inside your knees with straight arms.",
            "Push your knees out over your toes, drop your hips into position, and lift your chest with a flat spine.",
            "Push the floor apart with your feet while keeping the bar close to your body.",
            "Lock out your hips and glutes smoothly at the top, then hinge back down under control.",
        ],
        "cable-pull-through": [
            "Attach a rope to a low pulley, face away from the machine, and straddle the cable with a shoulder-width stance.",
            "Hinge your hips straight back with soft knees and a flat spine until you feel a deep stretch in your hamstrings and glutes.",
            "Keep your arms straight between your legs like passive hooks.",
            "Snap your hips forward by squeezing your glutes hard at lockout without hyperextending your lower back.",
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
        "ab-wheel-rollout": [
            "Kneel on a mat holding the ab wheel handles directly beneath your shoulders with pelvis tucked slightly.",
            "Brace your abs and glutes tightly before rolling forward so your lower back never sags.",
            "Roll forward smoothly as far as you can maintain a rigid, neutral spine.",
            "Pull back to the starting kneeling position by squeezing your abs and lats.",
        ],
        "pallof-press": [
            "Set a cable handle at chest height, stand sideways to the stack, and hold the handle at your sternum with both hands.",
            "Step away for tension, soften your knees, and brace your abs and glutes squarely forward.",
            "Press the handle straight out in front of your chest without letting your torso rotate toward the cable.",
            "Hold for 1–2 seconds with arms extended, then bring your hands back under control.",
        ],
        "russian-twist": [
            "Sit on the floor with knees bent, lean your torso back roughly 45 degrees with a flat spine, and brace your core.",
            "Keep your chest lifted (feet grounded or slightly elevated) to maintain abdominal tension.",
            "Rotate your ribcage smoothly from side to side rather than just swinging your arms.",
            "Keep breathing rhythmically and control every rotation without rounding your lower back.",
        ],
        "side-plank": [
            "Lie on one side with your forearm flat on the floor and elbow stacked directly under your shoulder.",
            "Stack or stagger your feet, lift your hips off the ground, and form a straight line from head to heels.",
            "Squeeze your obliques and glutes so your hips stay elevated without twisting forward or back.",
            "Breathe steadily while holding, then repeat evenly on the opposite side.",
        ],
        "dead-bug": [
            "Lie flat on your back with arms extended toward the ceiling and knees bent at 90 degrees over your hips.",
            "Press your lower back gently into the floor and exhale to engage your deep core.",
            "Slowly extend one arm overhead and the opposite leg straight out just above the floor without lifting your lower back.",
            "Return to center smoothly and alternate sides with full control.",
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
        "incline-treadmill-walk": [
            "Set the treadmill incline between 6% and 12% and choose a brisk walking speed without holding onto the handrails.",
            "Stand tall with a slight natural forward lean from your ankles and drive smoothly through your glutes and calves.",
            "Keep a steady nasal or conversational Zone 2 breathing pace throughout the session.",
            "Lower the incline to flat for 2–3 minutes at the end to cool down.",
        ],
        "stair-climber": [
            "Step onto the machine with an upright posture and rest fingertips lightly on the rails for balance only—avoid leaning on your forearms.",
            "Place your whole foot squarely on each step and drive up through your heel and mid-foot to engage your glutes and quads.",
            "Maintain a steady, rhythmic pace aligned with your target heart-rate zone.",
            "Slow the step rate for the final 2–3 minutes to cool down safely.",
        ],
        "rowing-machine": [
            "Strap your feet in snugly and grip the handle lightly with shoulders relaxed and back flat.",
            "Initiate each stroke by pushing powerfully through your legs, then lean back slightly and pull the handle to your lower ribs.",
            "Recover smoothly in reverse order: extend arms forward first, hinge torso forward, then bend knees back to the catch.",
            "Maintain a steady stroke rate (22–28 SPM) with strong, rhythmic breathing.",
        ],
        "elliptical": [
            "Step onto the pedals securely and stand tall with core engaged and shoulders relaxed.",
            "Drive evenly through your full feet while pushing and pulling the moving handles in rhythm.",
            "Avoid bouncing on your toes or hunching forward onto the console.",
            "Reduce resistance for the last 2–3 minutes to bring your heart rate down smoothly.",
        ],
        "jump-rope": [
            "Hold the handles lightly at hip height with elbows tucked near your ribs and knees softly bent.",
            "Turn the rope primarily from your wrists—not your shoulders—in smooth, compact circles.",
            "Jump just high enough (1–2 inches) to clear the rope and land softly on the balls of your feet.",
            "Keep your core braced and breathe rhythmically across timed intervals or rep sets.",
        ],
        "burpees": [
            "Start standing tall, squat down to plant both hands shoulder-width apart on the floor, and jump or step feet back into a plank.",
            "Keep your core braced so your hips stay level—optionally lower your chest to the floor for a full push-up.",
            "Snap your feet back outside your hands into an athletic squat stance.",
            "Explode upward into a controlled vertical jump (or stand tall) with soft knees on landing.",
        ],
        "arm-circles": [
            "Stand tall with feet hip-width apart and extend both arms straight out to your sides at shoulder height.",
            "Draw smooth, controlled small-to-medium circles forward, gradually opening your range without shrugging your traps.",
            "Reverse direction for the same reps or duration, finishing with a few slow shoulder rolls down and back.",
        ],
        "band-pull-apart": [
            "Hold a light resistance band in front of your chest with arms straight and palms facing down, hands shoulder-width apart.",
            "Squeeze your shoulder blades together and pull the band apart until it lightly touches your sternum.",
            "Control the return back to center without letting your shoulders round forward or your lower back arch.",
        ],
        "band-shoulder-dislocates": [
            "Grip a light resistance band or broomstick wide in front of your thighs with straight elbows and relaxed neck.",
            "Keep your ribs down as you slowly lift the band overhead and behind your head only as far as feels pain-free.",
            "Reverse smoothly back to the front, narrowing the grip slightly over time only as mobility improves.",
        ],
        "wall-slides": [
            "Stand with your heels slightly away from a wall, pressing your lower back, upper back, and head gently against it.",
            "Raise your elbows and wrists against the wall into a goalpost (W) shape without flaring your ribcage.",
            "Slowly slide your arms upward into a Y shape, pause briefly, and lower back down with full shoulder-blade control.",
        ],
        "scapular-push-up": [
            "Set up in a high plank with wrists stacked under shoulders, elbows locked straight, and glutes and core braced.",
            "Let your chest sink slightly toward the floor by gliding your shoulder blades together without bending your elbows.",
            "Push the floor away to spread your shoulder blades apart and dome your upper back slightly, then repeat smoothly.",
        ],
        "cat-cow": [
            "Start on all fours with hands under shoulders and knees under hips in a neutral spine.",
            "Inhale as you gently drop your belly, lift your tailbone, and open your chest forward (Cow).",
            "Exhale as you tuck your pelvis, round your upper back toward the ceiling, and relax your neck (Cat).",
        ],
        "thoracic-open-book": [
            "Lie on your side with hips and knees bent at 90 degrees and both arms stacked straight out in front of you.",
            "Keeping your top knee pressed down on the floor or a foam roller, open your top arm across your body toward the opposite side.",
            "Follow your moving hand with your eyes, exhale into a gentle mid-back rotation, then return slowly and repeat both sides.",
        ],
        "worlds-greatest-stretch": [
            "Step into a long forward lunge and place both hands inside your front foot while keeping your back leg straight and glute active.",
            "Drop your inside elbow lightly toward your front ankle to deepen the hip opener.",
            "Rotate your chest open toward your front knee, reaching your inside arm skyward, then switch sides smoothly.",
        ],
        "leg-swings": [
            "Stand tall beside a wall or rack for balance and shift weight firmly onto one slightly soft standing leg.",
            "Keep your core braced and swing your free leg forward and backward in a smooth, controlled pendulum arc.",
            "Switch to side-to-side swings across your body if desired, then repeat evenly on the opposite leg.",
        ],
        "ninety-ninety-hip-switches": [
            "Sit tall with both knees bent at 90 degrees—one shin in front of you and the other out to the side.",
            "Keep your chest proud (use fingertips behind you for support if needed) and slowly lift both knees to rotate to the opposite 90/90 position.",
            "Move deliberately through both hips without forcing end-range pinching, pausing for a beat on each side.",
        ],
        "bodyweight-squat-to-stand": [
            "Stand slightly wider than hip-width, hinge down, and grab underneath your toes or ankles with straight arms.",
            "Pull your hips down between your knees into a deep squat while lifting your chest tall and keeping heels flat.",
            "Keep hold of your toes as you gently extend your hips upward for a light hamstring stretch, then flow back into the squat.",
        ],
        "inchworm-walkout": [
            "Stand tall, hinge at the hips with soft knees, and place your palms flat on the floor in front of your feet.",
            "Walk your hands forward step by step until you reach a strong, level high-plank position with core braced.",
            "Pause for a second, then walk your hands back toward your feet (or walk feet to hands) and stand tall.",
        ],
        "glute-bridge-activation": [
            "Lie on your back with knees bent, feet planted hip-width apart, and arms relaxed at your sides.",
            "Drive through your heels and squeeze your glutes to lift your hips until knees, hips, and shoulders form a straight line.",
            "Pause 2 seconds at the top without arching your lower back, then lower smoothly and repeat.",
        ],
        "doorway-chest-stretch": [
            "Stand in a doorway and place your forearms or palms on the frame with elbows at shoulder height.",
            "Step one foot gently forward and lean your chest through until you feel a comfortable stretch across your pecs.",
            "Keep your core braced and shoulders away from your ears while breathing slowly for the full hold.",
        ],
        "cross-body-shoulder-stretch": [
            "Bring one straight arm horizontally across your chest at shoulder height.",
            "Use your opposite forearm just above or below the elbow joint to draw the arm gently closer to your body.",
            "Keep the stretched shoulder relaxed downward and breathe steadily before switching sides.",
        ],
        "overhead-tricep-stretch": [
            "Raise one arm overhead, bend your elbow, and let your hand drop gently between your shoulder blades.",
            "Place your opposite hand on the raised elbow and apply light downward pressure while keeping your ribs tucked.",
            "Stay tall through your torso without straining your neck, hold steadily, then switch arms.",
        ],
        "bicep-wall-stretch": [
            "Stand beside a wall and place your palm flat behind you at shoulder height with fingers pointing back or slightly down.",
            "Keep your elbow straight and slowly rotate your chest away from the wall until you feel a mild stretch along the bicep and front shoulder.",
            "Hold comfortably without pinching the front of the shoulder, then repeat on the opposite side.",
        ],
        "childs-pose-lat-stretch": [
            "Kneel on a mat with big toes touching and knees comfortably wide, then sit your hips back toward your heels.",
            "Walk both hands far forward across the floor and gently melt your chest toward the mat.",
            "Breathe deeply into your ribcage and lats—optionally walk both hands slightly left and right to stretch each side.",
        ],
        "thread-the-needle": [
            "Start on all fours with hands under shoulders and knees under hips.",
            "Slide one arm palm-up underneath your torso along the floor until your shoulder and temple rest lightly on the mat.",
            "Relax your neck and breathe slowly into the stretch across your upper back and rear shoulder, then switch sides.",
        ],
        "kneeling-hip-flexor-stretch": [
            "Set up in a half-kneeling stance with your back knee cushioned on a mat and front foot flat under your knee.",
            "Tuck your tailbone under (posterior pelvic tilt) and squeeze your back glute to lock in the hip flexor stretch.",
            "Shift slightly forward without overarching your lower back, hold steadily, then switch legs.",
        ],
        "standing-quad-stretch": [
            "Stand tall near a wall or rack for balance and pull one heel gently toward your glute by holding the front of your ankle.",
            "Keep both knees close together and tuck your pelvis slightly to target the front of the thigh cleanly.",
            "Hold steadily with relaxed shoulders and switch to the other leg.",
        ],
        "seated-hamstring-stretch": [
            "Sit tall on the floor with legs extended straight in front of you and toes gently pulled toward your shins.",
            "Hinge forward from your hips with a flat back until you feel a comfortable stretch along the back of your thighs.",
            "Avoid aggressively rounding your lower back; relax your shoulders and breathe slowly throughout the hold.",
        ],
        "supine-figure-four-stretch": [
            "Lie on your back with knees bent, then cross one ankle over the opposite thigh just above the knee.",
            "Reach behind the uncrossed thigh and gently pull both legs toward your chest while keeping your tailbone heavy on the mat.",
            "Breathe calmly to release tension in the glutes and outer hip, then switch sides evenly.",
        ],
        "standing-calf-wall-stretch": [
            "Face a wall with both hands planted at chest height and step one leg straight back with your heel pressed firmly into the floor.",
            "Bend your front knee slightly and lean gently toward the wall until you feel a smooth stretch through the back calf.",
            "Hold without bouncing, then switch legs.",
        ],
        "cobra-abs-stretch": [
            "Lie face down on a mat with legs extended behind you and palms planted beneath your shoulders.",
            "Press gently through your hands to lift your chest upward while keeping your hips resting softly on the floor.",
            "Relax your glutes slightly, keep your shoulders away from your ears, and breathe deeply into your abdomen.",
        ],
    ]

    // MARK: - Vietnamese Pattern Fallback (17 Movement Patterns)

    private static func patternFallbackInstructionsVI(for exercise: ExerciseDefinition) -> [String] {
        let n = ExerciseLocalization.foldForSearch(exercise.name)
        let equipRaw = exercise.equipment.trimmingCharacters(in: .whitespacesAndNewlines)
        let equipLower = ExerciseLocalization.localizedEquipment(
            equipRaw.isEmpty ? "Bodyweight" : equipRaw,
            locale: Locale(identifier: "vi")
        ).lowercased()

        func matches(_ pattern: String) -> Bool {
            n.range(of: pattern, options: .regularExpression) != nil
        }

        if exercise.kind == .cardio || matches(#"\b(run|running|jog|sprint|cycling|cycle|bike|treadmill|elliptical|stair|chay|dap\s*xe|di\s*bo)\b"#) {
            if matches(#"\b(cycling|cycle|bike|dap\s*xe)\b"#) || equipLower.contains("xe đạp") || equipLower.contains("bike") {
                return [
                    "Điều chỉnh chiều cao yên \(equipLower) sao cho đầu gối hơi chùng 25–35 độ ở điểm đạp thấp nhất.",
                    "Khởi động 3–5 phút đạp nhẹ để duy trì nhịp vòng chân đều khoảng 80–95 vòng/phút.",
                    "Giữ vai thả lỏng, lưng thẳng tự nhiên và hít thở nhịp nhàng theo cường độ mục tiêu.",
                    "Hạ nhiệt 2–3 phút với mức kháng lực nhẹ trước khi kết thúc buổi tập.",
                ]
            }
            return [
                "Bắt đầu \(ExerciseLocalization.localizedName(for: exercise, locale: Locale(identifier: "vi"))) với 3–5 phút khởi động nhẹ hoặc giãn cơ động để làm nóng khớp và bắp chân.",
                "Giữ thân người thẳng, vai thả lỏng và duy trì nhịp độ ổn định với \(equipLower).",
                "Tiếp đất nhẹ nhàng dưới trọng tâm cơ thể và hít thở đều theo tốc độ hoặc RPE mục tiêu.",
                "Kết thúc bằng 2–3 phút đi bộ thả lỏng để nhịp tim hạ xuống từ từ.",
            ]
        }

        if matches(#"\b(calf|calves|bap\s*chan|nhon\s*chan)\b"#) {
            return [
                "Đứng vững trên \(equipLower) với phần mũi bàn chân đặt chắc trên mép bệ và đầu gối thẳng hàng.",
                "Hạ gót chân xuống chậm rãi để kéo giãn tối đa bắp chân ở điểm dưới cùng và dừng nhẹ để triệt tiêu đà bật.",
                "Đạp mạnh qua mũi bàn chân và ngón chân cái để siết chặt bắp chân ở điểm cao nhất.",
                "Giữ điểm siết trên cùng một nhịp, sau đó hạ xuống có kiểm soát trong 2–3 giây.",
            ]
        }

        if matches(#"\b(leg\s*curl|hamstring\s*curl|cuon\s*dui\s*sau|moc\s*dui)\b"#) {
            return [
                "Căn chỉnh khớp gối thẳng hàng với trục xoay của \(equipLower) và đặt đệm êm ngay phía trên gót chân.",
                "Ép chặt hông và thân trên xuống ghế đệm để tránh võng lưng dưới.",
                "Cuộn gót chân mượt mà về phía mông hết biên độ mà không nhấc hông khỏi ghế.",
                "Dừng nhẹ khi cơ đùi sau siết tối đa, rồi duỗi chân ra chậm rãi có kiểm soát.",
            ]
        }

        if matches(#"\b(leg\s*extension|da\s*dui|duoi\s*dui)\b"#) {
            return [
                "Chỉnh tựa lưng và đệm cổ chân của \(equipLower) sao cho đầu gối trùng trục xoay và đệm nằm ngay trên cổ chân.",
                "Nắm chắc tay cầm hai bên và cố định hông sát mặt ghế suốt hiệp tập.",
                "Duỗi thẳng gối mượt mà và siết chặt cơ đùi trước một nhịp ở đỉnh động tác.",
                "Hạ tạ xuống chậm rãi có kiểm soát, không để chồng tạ va đập giữa các lần lặp.",
            ]
        }

        if matches(#"\b(back\s*extension|hyperextension|gap\s*lung)\b"#) {
            return [
                "Chỉnh đệm \(equipLower) ngay dưới nếp gấp hông để khung chậu gập duỗi tự do với cột sống thẳng tự nhiên.",
                "Gồng chặt cơ bụng, hơi thu cằm và giữ lưng trên phẳng khi gập người về trước.",
                "Hạ thân người cho đến khi cảm nhận độ căng kiểm soát ở đùi sau và mông mà không cong lưng dưới.",
                "Siết mông và cơ dựng lưng để nâng thân người về đường thẳng, tránh ưỡn lưng quá mức.",
            ]
        }

        if matches(#"\b(hip\s*thrust|glute\s*bridge|day\s*hong|nang\s*hong)\b"#) {
            return [
                "Tựa vững phần lưng trên và đặt mức tạ \(equipLower) êm ái ngang nếp gấp hông.",
                "Đặt hai bàn chân phẳng rộng bằng vai sao cho cẳng chân vuông góc mặt sàn khi đẩy hông lên hết cỡ.",
                "Đạp lực qua gót chân, giữ xương sườn thu gọn và siết chặt cơ mông ở điểm cao nhất.",
                "Hạ hông xuống chậm rãi có kiểm soát, không để lưng dưới bị võng.",
            ]
        }

        if matches(#"\b(deadlift|rdl|romanian)\b"#) {
            let isRdl = matches(#"\b(rdl|romanian)\b"#)
            return isRdl ? [
                "Đứng thẳng cầm \(equipLower) ngang hông với đầu gối hơi chùng cố định và cơ xô gồng chặt.",
                "Đẩy hông thẳng ra sau trong khi giữ tạ trượt sát theo đùi trước và ống đồng.",
                "Dừng hạ tạ khi hông hết biên độ lùi sau và cảm nhận căng sâu đùi sau với lưng giữ phẳng.",
                "Đẩy hông về trước mượt mà bằng cách siết chặt mông và đùi sau để đứng thẳng hoàn toàn.",
            ] : [
                "Đứng cân bằng giữa bàn chân, gập hông nắm chặt \(equipLower) với cột sống thẳng tự nhiên.",
                "Kéo căng thanh tạ trước khi nhấc, hạ vai kích hoạt cơ xô và gồng chặt Core.",
                "Đạp sàn bằng lực chân trong khi giữ tạ sát trọng tâm cơ thể.",
                "Khóa khớp hông và gối cùng lúc ở đỉnh mà không ngả lưng ra sau, rồi gập hông hạ tạ có kiểm soát.",
            ]
        }

        if matches(#"\b(squat|lunge|leg\s*press|step[\s-]?up|hack|dap\s*dui|nhun\s*chan)\b"#) {
            return [
                "Thiết lập thế đứng vững vàng với \(equipLower), gồng chặt cơ bụng và giữ ngực mở tự nhiên.",
                "Bắt đầu hạ người mượt mà bằng cách gập hông và gối đồng thời, hướng đầu gối theo mũi chân.",
                "Hạ xuống độ sâu phù hợp có kiểm soát, giữ gót chân bám sàn và lưng dưới thẳng tự nhiên.",
                "Đạp đều qua giữa bàn chân và gót chân để trở về vị trí ban đầu.",
            ]
        }

        if matches(#"\b(crunch|plank|leg\s*raise|sit[\s-]?up|ab\s*wheel|twist|gap\s*bung|nang\s*chan|bung)\b"#) {
            if matches(#"\bplank\b"#) {
                return [
                    "Giữ thân người thành một đường thẳng cứng cáp từ đầu đến gót chân với khuỷu tay đặt ngay dưới vai.",
                    "Hơi cuộn xương chậu ra sau, siết chặt mông và gồng cứng cơ bụng.",
                    "Giữ cổ thẳng hàng với cột sống, không để hông võng xuống hoặc nhô cao.",
                    "Hít thở đều đặn trong khi duy trì lực gồng toàn thân.",
                ]
            }
            return [
                "Cố định tư thế với \(equipLower), ổn định khung chậu và lưng dưới trước khi bắt đầu.",
                "Thở ra và cuộn lồng ngực về phía hông — hoặc nâng chân bằng lực cơ bụng — tránh dùng đà vung.",
                "Dừng nhẹ ở điểm co cơ bụng tối đa để tăng độ siết.",
                "Trở về vị trí duỗi ban đầu chậm rãi mà vẫn giữ cơ bụng căng nhẹ.",
            ]
        }

        if matches(#"\b(pulldown|pull[\s-]?up|chin[\s-]?up|keo\s*xo|keo\s*xa|hit\s*xa)\b"#) {
            return [
                "Nắm chắc \(equipLower) rộng bằng hoặc hơn vai một chút và duỗi thẳng tay ở vị trí chuẩn bị.",
                "Gồng cơ bụng và kéo hai bả vai xuống xa tai trước khi gập khuỷu tay.",
                "Kéo khuỷu tay hướng xuống hông để đưa thanh đòn về ngực trên hoặc cằm vượt qua xà.",
                "Thả tạ hoặc hạ người chậm rãi về vị trí duỗi hết cơ xô, không giật lấy đà.",
            ]
        }

        if matches(#"\b(row|keo\s*lung|cheo\s*ta)\b"#) {
            return [
                "Giữ thân người ổn định với cột sống thẳng tự nhiên, tay nắm chắc \(equipLower) và gồng Core.",
                "Bắt đầu nhịp kéo bằng cách ép hai bả vai lại trước khi kéo khuỷu tay thẳng ra sau.",
                "Kéo mượt mà về phía sườn dưới hoặc bụng trên, không vặn xoắn hay giật thân người.",
                "Dừng nhẹ để siết cơ lưng, sau đó duỗi tay từ từ về vị trí căng kiểm soát.",
            ]
        }

        if matches(#"\b(fly|flye|crossover|pec\s*deck|ep\s*nguc|banh\s*nguc)\b"#) {
            let isRear = matches(#"\b(rear|reverse|vai\s*sau)\b"#)
            return isRear ? [
                "Cố định thân người ổn định và nắm tay cầm \(equipLower) với lòng bàn tay hướng vào nhau, khuỷu tay hơi gập nhẹ.",
                "Giữ vai thả lỏng tự nhiên, tránh nhún vai lên gần tai.",
                "Dang hai tay theo vòng cung rộng sang hai bên cho đến khi cánh tay trên ngang hàng thân người.",
                "Siết nhẹ cơ vai sau ở điểm đỉnh, sau đó thu tay về chậm rãi có kiểm soát.",
            ] : [
                "Ép hai bả vai ra sau và xuống dưới, nắm \(equipLower) với độ gập nhẹ cố định ở khuỷu tay.",
                "Mở rộng hai tay theo vòng cung có kiểm soát đến khi cảm nhận độ căng dễ chịu ở cơ ngực.",
                "Tránh hạ khuỷu tay quá sâu ra sau thân người hoặc gập khuỷu biến thành động tác đẩy.",
                "Siết cơ ngực để khép hai tay về trước theo đúng đường vòng cung đó.",
            ]
        }

        if matches(#"\b(curl|cuon\s*tay|tay\s*truoc)\b"#) {
            return [
                "Đứng hoặc ngồi thẳng lưng cầm \(equipLower) với khuỷu tay ép sát ổn định bên sườn.",
                "Gồng cơ bụng và giữ cổ tay thẳng để phần cánh tay trên cố định.",
                "Cuộn tạ mượt mà lên đến điểm siết tối đa của cơ tay trước mà không đung đưa lưng.",
                "Hạ chậm rãi trong 2–3 giây về gần duỗi thẳng tay để duy trì độ căng liên tục.",
            ]
        }

        if matches(#"\b(pushdown|dip|tricep|skull\s*crusher|french\s*press|extension|tay\s*sau|xa\s*kep)\b"#) {
            return [
                "Cố định khớp vai và neo chắc cánh tay trên vào vị trí với thiết lập \(equipLower).",
                "Gồng Core và giữ khuỷu tay khép ổn định, tránh để khuỷu tay bè rộng ra ngoài.",
                "Duỗi thẳng khuỷu tay mượt mà và siết chặt cơ tay sau ở điểm khóa khớp.",
                "Kiểm soát nhịp thu về để kéo giãn hết cơ tay sau mà không xê dịch vị trí khuỷu tay.",
            ]
        }

        if matches(#"\b(raise|bay\s*vai|nang\s*vai)\b"#) {
            return [
                "Đứng hoặc ngồi thẳng cầm \(equipLower) với khuỷu tay hơi gập nhẹ và cơ bụng gồng chặt.",
                "Nâng tay mượt mà theo phương mục tiêu lên ngang vai, dẫn chuyển động bằng khuỷu tay.",
                "Giữ cầu vai thả lỏng và dừng nhẹ ở đỉnh mà không dùng đà lắc thân người.",
                "Hạ tạ xuống chậm rãi có kiểm soát để giữ áp lực liên tục lên cơ vai.",
            ]
        }

        if matches(#"\b(press|push[\s-]?up|day\s*nguc|day\s*vai|chong\s*day|hit\s*dat)\b"#) {
            let isOverhead = matches(#"\b(overhead|shoulder|military|arnold|vai)\b"#) || exercise.muscleGroup == .frontDelts
            return isOverhead ? [
                "Đưa \(equipLower) ngang vai với cổ tay thẳng hàng trên khuỷu tay, siết mông và gồng chặt cơ bụng.",
                "Thu xương sườn xuống để giữ lưng dưới thẳng tự nhiên suốt cả hiệp.",
                "Đẩy thẳng qua đầu mượt mà đến khi tay duỗi thẳng ổn định trên trọng tâm bàn chân.",
                "Hạ tạ chậm rãi về ngang vai trước khi bắt đầu lần lặp tiếp theo.",
            ] : [
                "Ép bả vai ra sau và xuống dưới để ổn định thân người với \(equipLower).",
                "Hạ tạ có kiểm soát về giữa ngực với khuỷu tay khép góc khoảng 45 độ so với thân.",
                "Dừng nhẹ ở điểm căng dưới cùng, không nảy tạ hay để vai cuộn về trước.",
                "Đẩy mạnh mượt mà về vị trí duỗi thẳng tay trong khi giữ thân người vững chắc.",
            ]
        }

        return [
            "Thiết lập bài \(ExerciseLocalization.localizedName(for: exercise, locale: Locale(identifier: "vi"))) với \(equipLower) ở tư thế vững vàng và gồng chặt Core trước khi bắt đầu.",
            "Thực hiện chuyển động chính cho nhóm cơ \(exercise.muscleGroup.localizedName(locale: Locale(identifier: "vi"))) qua biên độ mượt mà, có kiểm soát.",
            "Dừng nhẹ ở điểm co cơ tối đa trong khi giữ tư thế và trục cơ thể ổn định.",
            "Hạ tạ chậm rãi về vị trí ban đầu, không dùng đà giật.",
        ]
    }

    // MARK: - Curated Vietnamese Guides (All 112 Built-in Exercises)

    public static let curatedGuidesVI: [String: [String]] = [
        // CHEST
        "bench-press-barbell": [
            "Nằm phẳng với mắt ngay dưới thanh đòn, bàn chân đặt chắc trên sàn và ép hai bả vai ra sau xuống dưới.",
            "Nắm thanh đòn rộng hơn vai một chút, nhấc khỏi giá và hạ tạ có kiểm soát về giữa ngực.",
            "Giữ khuỷu tay khép góc khoảng 45 độ thay vì mở ngang 90 độ để bảo vệ khớp vai.",
            "Đạp chân xuống sàn và đẩy thanh đòn thẳng lên khóa khớp mà không nhấc mông khỏi ghế.",
        ],
        "bench-press-dumbbell": [
            "Ngồi trên ghế phẳng đặt hai quả tạ đơn lên đùi, sau đó hất nhẹ lên khi ngả lưng xuống.",
            "Thu bả vai về sau và hạ tạ xuống ngang ngực với cẳng tay giữ thẳng đứng.",
            "Giữ góc khuỷu tay khoảng 45 độ so với thân người ở điểm căng dưới cùng.",
            "Đẩy tạ lên mượt mà và hơi khép vào trong cho đến khi hai tay duỗi thẳng.",
        ],
        "incline-bench-press-barbell": [
            "Chỉnh ghế nghiêng 30–45 độ và ép chặt lưng trên cùng bả vai vào đệm ghế.",
            "Nhấc thanh đòn qua vùng ngực trên với cổ tay xếp thẳng ngay trên khuỷu tay.",
            "Hạ thanh đòn có kiểm soát chạm nhẹ vùng ngực trên ngay dưới xương đòn.",
            "Đẩy mượt mà lên theo đúng quỹ đạo đó, không để vai cuộn về trước.",
        ],
        "incline-db-press": [
            "Chỉnh ghế nghiêng 30–45 độ, thu bả vai và giữ hai quả tạ đơn phía trên ngực trên.",
            "Hạ tạ chậm rãi cho đến khi cánh tay trên song song hoặc hơi thấp hơn thân người.",
            "Duy trì góc khuỷu tay 45 độ và giữ thẳng cổ tay trong suốt nhịp hạ.",
            "Đẩy hai quả tạ lên mượt mà mà không đập tạ vào nhau ở đỉnh.",
        ],
        "chest-fly-dumbbell": [
            "Nằm trên ghế phẳng giữ hai quả tạ đơn ngay trên ngực với lòng bàn tay hướng vào nhau.",
            "Giữ độ gập nhẹ cố định ở khuỷu tay khi mở rộng hai tay sang ngang theo vòng cung.",
            "Hạ tạ đến khi cảm nhận độ căng sâu across cơ ngực, tránh hạ khuỷu tay quá thấp.",
            "Siết cơ ngực để khép hai quả tạ trở lại theo đúng đường vòng cung đó.",
        ],
        "chest-fly-cable": [
            "Chỉnh hai ròng rọc ngang tầm ngực, nắm tay cầm và bước lên một bước theo tư thế chân trước chân sau.",
            "Giữ ngực mở, vai hạ thấp và khuỷu tay hơi gập nhẹ cố định.",
            "Đưa hai tay khép lại trước xương ức theo chuyển động ôm rộng.",
            "Dừng và siết chặt cơ ngực ở điểm đỉnh, rồi thả cáp về vị trí căng có kiểm soát.",
        ],
        "cable-crossover": [
            "Đặt ròng rọc cao hơn vai, nắm hai tay cầm và bước tới trước với thân người hơi ngả nhẹ.",
            "Gồng chặt cơ bụng và giữ khuỷu tay hơi gập nhẹ suốt cả hiệp.",
            "Kéo hai tay vòng xuống và chéo nhẹ trước vùng ngực dưới.",
            "Kiểm soát nhịp đưa tay lên lại cho đến khi cảm nhận ngực căng đều.",
        ],
        "chest-press-machine": [
            "Chỉnh ghế sao cho tay cầm ngang giữa ngực và ép chặt hai bả vai vào tựa lưng.",
            "Nắm chắc tay cầm với cổ tay thẳng và bàn chân đặt phẳng trên sàn.",
            "Đẩy tới trước mượt mà đến khi tay gần duỗi thẳng mà không nhô vai ra trước.",
            "Thu tay cầm về chậm rãi đến sát điểm nghỉ của chồng tạ rồi đẩy tiếp.",
        ],
        "incline-chest-press-machine": [
            "Chỉnh độ cao ghế để tay cầm ngang ngực trên và đặt bàn chân phẳng trên sàn.",
            "Ép hai bả vai ra sau xuống dưới vào tựa lưng và nắm tay cầm thẳng cổ tay.",
            "Đẩy tay cầm mượt mà tới trước và lên trên đến khi gần khóa khớp, tránh cuộn vai.",
            "Hạ tay cầm có kiểm soát về ngang ngực trên, giữ tạ luôn căng trước khi chồng tạ chạm nghỉ.",
        ],
        "chest-fly-machine": [
            "Chỉnh ghế để tay cầm ngang giữa ngực và giữ lưng trên ép sát vào đệm tựa.",
            "Nắm tay cầm với khuỷu tay hơi gập cố định và vai hạ thấp xa tai.",
            "Khép hai tay cầm theo vòng cung rộng đến khi gặp nhau trước xương ức, siết chặt ngực.",
            "Mở tay chậm rãi có kiểm soát về vị trí căng ngực, không để vai đổ về trước.",
        ],
        "pec-deck": [
            "Chỉnh độ cao ghế sao cho cẳng tay hoặc tay cầm ngang với giữa ngực và ép lưng trên vào đệm tựa.",
            "Ép hai bả vai ra sau và xuống dưới trước khi nắm tay cầm hoặc đặt cẳng tay lên đệm.",
            "Siết cơ ngực để khép hai tay về trước xương ức và giữ điểm siết trong một nhịp.",
            "Mở tay ra chậm rãi có kiểm soát cho đến khi thấy ngực căng thoải mái mà không để vai đổ về trước.",
        ],
        "push-up": [
            "Đặt hai tay rộng hơn vai một chút và giữ thân người thẳng hàng từ đầu đến gót chân.",
            "Gồng chặt cơ bụng và mông để hông không bị võng xuống hoặc nhô cao.",
            "Hạ ngực gần chạm sàn với khuỷu tay khép góc khoảng 45 độ.",
            "Đẩy mạnh qua lòng bàn tay để trở về tư thế duỗi thẳng tay hoàn toàn.",
        ],

        // BACK
        "barbell-row": [
            "Gập hông với lưng giữ phẳng cho đến khi thân người tạo góc khoảng 30–45 độ so với mặt sàn.",
            "Nắm thanh đòn rộng hơn vai một chút và gồng chặt Core trước khi kéo.",
            "Kéo khuỷu tay ra sau để đưa thanh đòn chạm vào vùng sườn dưới hoặc bụng trên.",
            "Hạ thanh đòn có kiểm soát về duỗi thẳng tay, không giật thân người.",
        ],
        "dumbbell-row": [
            "Chống một tay và một gối lên ghế (hoặc tay lên giá tạ) với lưng phẳng song song mặt sàn.",
            "Để quả tạ đơn buông thẳng xuống ở vị trí duỗi hết tay để kéo giãn cơ xô.",
            "Kéo tạ hướng về phía hông bằng cách đưa khuỷu tay thẳng ra sau sát thân người.",
            "Hạ tạ chậm rãi về điểm căng tối đa mà không xoay vặn cột sống.",
        ],
        "seated-row-cable": [
            "Ngồi thẳng lưng với đầu gối hơi chùng, ngực mở và vai hạ thấp xa tai.",
            "Bắt đầu nhịp kéo bằng cách ép nhẹ hai bả vai lại với nhau trước.",
            "Kéo tay cầm mượt mà về vùng bụng dưới trong khi giữ thân người thẳng đứng.",
            "Duỗi tay chậm rãi về trước để kéo giãn lưng giữa mà không gù lưng.",
        ],
        "single-arm-iso-row": [
            "Chỉnh đệm ngực sao cho tay tập với tới tay cầm thoải mái và ép sát thân người vào đệm.",
            "Nắm tay cầm bằng một tay, hạ bả vai xuống và đặt tay còn lại bám chắc vào khung máy.",
            "Kéo khuỷu tay thẳng ra sau sát hông đến khi tay ngang sườn dưới, siết chặt cơ xô.",
            "Duỗi tay chậm rãi về trước đến khi xô căng hết cỡ mà không xoay người rời khỏi đệm.",
        ],
        "chest-supported-row": [
            "Chỉnh ghế và đệm ngực sao cho ngực trên tì chắc vào đệm khi hai tay duỗi hết cỡ tới tay cầm.",
            "Nắm tay cầm, hạ bả vai xuống và giữ ngực áp sát đệm suốt cả hiệp tập.",
            "Kéo khuỷu tay ra sau mượt mà về phía sườn và siết chặt cơ lưng giữa ở điểm đỉnh.",
            "Hạ tạ xuống chậm rãi có kiểm soát về vị trí duỗi thẳng tay hoàn toàn.",
        ],
        "t-bar-row": [
            "Đứng trên bệ T-bar hoặc thanh đòn landmine rộng bằng vai, gập hông ra sau với lưng phẳng góc khoảng 45 độ.",
            "Nắm tay cầm với tay thẳng, hạ bả vai kích hoạt cơ xô và gồng chặt Core.",
            "Kéo tạ mượt mà về phía bụng trên trong khi giữ ngực mở và lưng dưới thẳng tự nhiên.",
            "Hạ tạ có kiểm soát về duỗi thẳng tay mà không giật thân người đứng dậy.",
        ],
        "lat-pulldown": [
            "Khóa chắc đùi dưới đệm cố định và nắm thanh đòn rộng hơn vai một chút.",
            "Hơi ngả người nhẹ ra sau, nâng ngực và kéo bả vai xuống trước khi gập khuỷu tay.",
            "Kéo khuỷu tay hướng xuống hai bên sườn để đưa thanh đòn về vùng ngực trên.",
            "Kiểm soát thanh đòn đi lên mượt mà về vị trí duỗi thẳng tay qua đầu.",
        ],
        "straight-arm-pulldown": [
            "Gắn thanh thẳng hoặc dây thừng vào ròng rọc cao, lùi lại và hơi gập hông với lưng giữ phẳng.",
            "Giữ độ gập nhẹ cố định ở khuỷu tay và hạ vai để kích hoạt cơ xô.",
            "Quét thanh đòn xuống theo vòng cung mượt mà về phía đùi với hai tay gần như thẳng.",
            "Kiểm soát thanh đòn đi lên chậm rãi qua đầu cho đến khi cảm nhận cơ xô kéo giãn sâu.",
        ],
        "pull-up-bodyweight": [
            "Treo người trên xà với tay nắm sấp rộng hơn vai một chút và giữ khớp vai chủ động.",
            "Gồng chặt cơ bụng và khép hai chân để tránh đung đưa người.",
            "Kéo ngực hướng lên xà bằng cách dìm khuỷu tay xuống và ra sau cho đến khi cằm vượt xà.",
            "Hạ người xuống có kiểm soát hoàn toàn về tư thế treo thẳng tay.",
        ],
        "pull-up": [
            "Đeo chắc đai tạ hoặc kẹp tạ đơn, sau đó nắm xà tay sấp rộng hơn vai.",
            "Kích hoạt cơ xô bằng cách kéo bả vai xuống trước khi bắt đầu kéo người lên.",
            "Kéo khuỷu tay xuống mượt mà đến khi cằm vượt qua xà mà không đá chân lấy đà.",
            "Hạ người chậm rãi về vị trí treo thẳng tay để duy trì độ căng trên cơ xô.",
        ],
        "pull-up-assisted": [
            "Chọn mức tạ trợ lực phù hợp, quỳ hoặc đứng vững trên bệ đỡ và nắm xà tay sấp.",
            "Giữ ngực cao và kéo hai bả vai xuống xa tai.",
            "Dìm khuỷu tay xuống cho đến khi cằm vượt qua thanh xà gọn gàng.",
            "Hạ người có kiểm soát xuống hết biên độ duỗi tay trước khi bắt đầu lần lặp mới.",
        ],
        "chin-up-bodyweight": [
            "Nắm xà với lòng bàn tay hướng về phía bạn rộng bằng vai và treo người chủ động.",
            "Gồng chặt cơ bụng và giữ xương sườn thu gọn suốt chuyển động.",
            "Kéo mượt mà cho đến khi cằm vượt xà, tập trung kéo khuỷu tay hướng xuống.",
            "Hạ người xuống chậm rãi về tư thế duỗi thẳng tay.",
        ],
        "chin-up-weighted": [
            "Gắn tạ chắc chắn và nắm thanh xà với tay ngửa rộng bằng vai.",
            "Bắt đầu từ tư thế treo có kiểm soát với vai ghì xuống và Core gồng chặt.",
            "Kéo ngực trên hướng về phía xà cho đến khi cằm vượt xà hoàn toàn.",
            "Kiểm soát nhịp hạ xuống hết mức về tư thế tay thẳng.",
        ],
        "face-pull": [
            "Đặt dây thừng ở ròng rọc ngang ngực trên hoặc tầm mắt và bước lùi vào tư thế vững.",
            "Nắm hai đầu dây với ngón cái hướng về phía mặt và gồng chặt cơ bụng.",
            "Kéo phần giữa dây về phía trán đồng thời tách hai đầu dây ra và xoay ngoài khớp vai.",
            "Siết cơ vai sau và lưng trên một nhịp, sau đó trả dây về mượt mà.",
        ],
        "pullover-dumbbell": [
            "Nằm ngang hoặc dọc trên ghế phẳng, giữ một quả tạ đơn bằng cả hai tay phía trên ngực.",
            "Giữ khuỷu tay hơi gập cố định và gồng bụng để xương sườn không bị nhô lên.",
            "Hạ tạ chậm rãi ra sau đầu cho đến khi cảm nhận độ căng sâu ở cơ xô.",
            "Kéo tạ trở lại phía trên ngực bằng lực từ cơ xô và phần thân trên.",
        ],
        "back-extension-weighted": [
            "Chỉnh đệm ngay dưới nếp gấp hông để khung chậu có thể gập duỗi tự do.",
            "Ôm chắc bánh tạ hoặc tạ đơn trước ngực và giữ cột sống thẳng tự nhiên.",
            "Gập hông về trước có kiểm soát cho đến khi thân người tạo góc khoảng 60–90 độ.",
            "Siết mông và lưng dưới để nâng người về đường thẳng, tránh ưỡn quá mức.",
        ],

        // SHOULDERS
        "overhead-press": [
            "Nhấc thanh đòn từ giá ở ngang xương đòn với hai tay rộng hơn vai một chút và cổ tay thẳng.",
            "Gồng chặt cơ bụng và mông để lưng dưới giữ thẳng tự nhiên.",
            "Đẩy thanh đòn thẳng lên trên, hơi ngả đầu ra sau rồi đưa đầu qua khi tạ vượt đỉnh.",
            "Hạ thanh đòn có kiểm soát trở lại ngang ngực trên.",
        ],
        "overhead-press-dumbbell": [
            "Đứng thẳng giữ hai quả tạ đơn ngang vai với lòng bàn tay hướng trước và Core gồng chặt.",
            "Đẩy cả hai quả tạ lên qua đầu mượt mà đến khi bắp tay nằm gần tai.",
            "Tránh ưỡn sườn hoặc ngả lưng ra sau khi khóa khớp ở đỉnh.",
            "Hạ tạ xuống chậm rãi về ngang vai.",
        ],
        "military-press-barbell": [
            "Khép hai gót chân hoặc đứng hẹp bằng hông, khóa gối, siết chặt mông và cơ bụng.",
            "Nắm thanh đòn ngay ngoài vai với khuỷu tay hơi đưa ra trước thanh đòn.",
            "Đẩy thẳng qua đầu hoàn toàn bằng sức vai tay (không nhún chân) đến khi tay thẳng.",
            "Kiểm soát nhịp hạ tạ về vai trước rồi bắt đầu lần lặp tiếp theo.",
        ],
        "seated-shoulder-press-dumbbell": [
            "Ngồi tựa vào ghế dựng thẳng, lưng dưới ép sát đệm và bàn chân đặt chắc trên sàn.",
            "Bắt đầu với tạ đơn ngang tầm tai và khuỷu tay hơi hướng về trước thân người.",
            "Đẩy tạ lên qua đầu theo vòng cung mượt mà cho đến khi tay duỗi thẳng.",
            "Hạ tạ có kiểm soát về ngang tai mà không nảy tạ.",
        ],
        "arnold-press": [
            "Ngồi thẳng hoặc đứng giữ tạ đơn trước ngực trên, lòng bàn tay hướng vào mặt và khuỷu tay khép trước.",
            "Gồng cơ bụng và đẩy tạ lên qua đầu đồng thời xoay mượt mà lòng bàn tay hướng ra ngoài.",
            "Kết thúc với lòng bàn tay hướng trước và tay duỗi thẳng qua đầu, không ưỡn lưng dưới.",
            "Hạ tạ có kiểm soát đồng thời xoay lòng bàn tay trở lại hướng ngực về vị trí ban đầu.",
        ],
        "lateral-raise": [
            "Đứng thẳng giữ hai quả tạ đơn bên hông với khuỷu tay hơi gập nhẹ.",
            "Nâng tay sang hai bên theo mặt phẳng xương bả vai (hơi chếch trước thân) lên ngang vai.",
            "Dẫn chuyển động bằng khuỷu tay và giữ cầu vai thả lỏng, không nhún vai.",
            "Hạ tạ chậm rãi trong 2–3 giây để giữ áp lực liên tục.",
        ],
        "lateral-raise-cable": [
            "Đặt ròng rọc ở nấc thấp nhất, đứng nghiêng và nắm tay cầm bằng tay phía ngoài.",
            "Giữ khuỷu tay hơi gập nhẹ và gồng thân người để không nghiêng quá mức.",
            "Vung tay sang ngang lên cho đến khi bàn tay đạt ngang tầm vai.",
            "Kiểm soát cáp đi xuống mà không để chồng tạ chạm đáy.",
        ],
        "lateral-raise-machine": [
            "Chỉnh ghế sao cho khớp vai thẳng hàng trực tiếp với trục xoay của máy.",
            "Đặt cẳng tay chắc chắn vào đệm và giữ ngực thẳng đứng.",
            "Đẩy khuỷu tay ra ngoài và lên trên cho đến khi cánh tay trên song song mặt sàn.",
            "Hạ đệm tay xuống chậm rãi về vị trí bắt đầu.",
        ],
        "rear-delt-fly-dumbbell": [
            "Gập hông về trước với lưng phẳng cho đến khi thân người gần song song mặt sàn.",
            "Giữ tạ đơn dưới ngực với lòng bàn tay hướng vào nhau và khuỷu tay hơi gập.",
            "Dang hai tay rộng sang hai bên cho đến khi cánh tay trên ngang hàng thân người.",
            "Dừng nhẹ để siết cơ vai sau, rồi hạ xuống có kiểm soát.",
        ],
        "reverse-pec-deck": [
            "Ngồi úp mặt vào đệm máy Pec Deck với ghế chỉnh sao cho tay cầm ngang đúng tầm vai.",
            "Nắm tay cầm với lòng bàn tay hướng vào trong hoặc xuống dưới, vai thả lỏng và khuỷu tay hơi gập nhẹ.",
            "Dang hai tay ra sau theo vòng cung ngang rộng đến khi cánh tay trên thẳng hàng thân người.",
            "Dừng một nhịp để siết cơ vai sau, sau đó trả tay cầm về chậm rãi mà không để chồng tạ chạm đáy.",
        ],
        "shrugs-dumbbell": [
            "Đứng thẳng cầm hai quả tạ đơn bên hông với tay thẳng, ngực mở và cơ bụng gồng chặt.",
            "Nhún thẳng hai vai lên hướng về phía tai (và hơi ra sau) mà không xoay tròn khớp vai.",
            "Giữ điểm siết cầu vai cao nhất trong trọn vẹn 1 giây.",
            "Hạ tạ xuống chậm rãi có kiểm soát để bả vai giãn hết biên độ.",
        ],

        // ARMS
        "bicep-curl-barbell": [
            "Đứng thẳng cầm thanh đòn với tay ngửa rộng bằng vai và khuỷu tay ép sát sườn.",
            "Gồng chặt cơ bụng và mông để thân người hoàn toàn đứng yên.",
            "Cuộn thanh đòn lên mượt mà cho đến khi cẳng tay dựng gần thẳng đứng.",
            "Hạ thanh đòn chậm rãi về vị trí duỗi thẳng khuỷu tay.",
        ],
        "bicep-curl-dumbbell": [
            "Đứng hoặc ngồi giữ tạ đơn hai bên với lòng bàn tay hướng vào trong hoặc ra trước.",
            "Giữ phần cánh tay trên cố định sát bên sườn.",
            "Cuộn tạ lên đồng thời xoay ngửa cổ tay và siết chặt cơ tay trước ở đỉnh.",
            "Hạ tạ xuống chậm rãi hết biên độ, không vung người lấy đà.",
        ],
        "bicep-curl-cable": [
            "Gắn thanh thẳng hoặc thanh EZ vào ròng rọc thấp và đứng thẳng, khuỷu tay ép sát sườn.",
            "Giữ vai ra sau và giữ thẳng cổ tay trong suốt động tác.",
            "Cuộn tay cầm lên mượt mà chống lại lực căng liên tục của dây cáp.",
            "Kiểm soát nhịp thả về vị trí duỗi thẳng tay.",
        ],
        "incline-curl-dumbbell": [
            "Chỉnh ghế nghiêng 45–60 độ và tựa chặt lưng cùng đầu vào đệm ghế.",
            "Để hai tay buông thẳng xuống phía sau thân người để kéo giãn sâu đầu dài cơ tay trước.",
            "Cuộn tạ lên trong khi giữ khuỷu tay hướng xuống và hơi ra sau.",
            "Hạ chậm rãi về điểm duỗi căng hoàn toàn ở đáy mỗi lần lặp.",
        ],
        "hammer-curl-cable": [
            "Gắn dây thừng vào ròng rọc thấp và nắm hai đầu dây với lòng bàn tay hướng vào nhau.",
            "Ép khuỷu tay sát sườn và đứng thẳng với Core gồng chặt.",
            "Cuộn ngón cái hướng lên phía vai mà không để khuỷu tay trôi ra trước.",
            "Hạ dây thừng có kiểm soát cho đến khi hai tay duỗi thẳng hoàn toàn.",
        ],
        "ez-bar-curl": [
            "Nắm vào phần cong trong hoặc ngoài của thanh EZ sao cho cổ tay thoải mái tự nhiên.",
            "Giữ khuỷu tay khép sát sườn và vai thả lỏng.",
            "Cuộn thanh đòn mượt mà lên ngang tầm vai mà không ngả lưng ra sau.",
            "Hạ thanh đòn chậm rãi về điểm duỗi căng ở dưới cùng.",
        ],
        "bicep-curl-machine": [
            "Chỉnh ghế sao cho mặt sau cánh tay trên tựa phẳng vào đệm và khuỷu tay trùng trục xoay của máy.",
            "Nắm tay cầm kiểu tay ngửa, giữ vai thả lỏng và ghì xuống.",
            "Cuộn tay cầm lên mượt mà về phía vai, siết chặt cơ tay trước ở điểm đỉnh.",
            "Hạ tạ xuống chậm rãi về gần duỗi thẳng tay, tránh để chồng tạ va đập.",
        ],
        "incline-hammer-curl-dumbbell": [
            "Chỉnh ghế nghiêng 45–60 độ, tựa chặt lưng và đầu vào đệm với hai tay cầm tạ buông thẳng xuống.",
            "Giữ tạ với lòng bàn tay hướng vào nhau và khuỷu tay hướng xuống, hơi ra sau.",
            "Cuộn tạ lên mượt mà, không để khuỷu tay trôi về trước hay đung đưa thân người.",
            "Hạ tạ chậm rãi hết biên độ về điểm căng tối đa ở đáy mỗi lần lặp.",
        ],
        "preacher-curl": [
            "Chỉnh ghế tập tay trước sao cho nách tựa thoải mái qua mép trên đệm và mặt sau cánh tay áp phẳng vào đệm.",
            "Nắm thanh EZ bằng tay ngửa và ép sát thân người vào đệm tựa.",
            "Cuộn thanh đòn mượt mà lên phía vai mà không nhấc khuỷu tay rời khỏi đệm.",
            "Hạ chậm rãi trong 2–3 giây về gần duỗi thẳng tay, tránh khóa cứng khuỷu tay.",
        ],
        "concentration-curl": [
            "Ngồi trên ghế với hai chân mở rộng và tì chắc mặt sau cánh tay trên vào mặt trong đùi cùng bên.",
            "Để tạ đơn buông thẳng xuống với lòng bàn tay hướng về trước.",
            "Cuộn tạ mượt mà hướng lên vai trong khi giữ cánh tay trên ép chặt cố định vào đùi.",
            "Siết chặt cơ tay trước ở đỉnh, sau đó hạ xuống chậm rãi có kiểm soát.",
        ],
        "hammer-curl-dumbbell": [
            "Đứng hoặc ngồi thẳng lưng giữ hai quả tạ đơn bên hông với lòng bàn tay hướng vào nhau.",
            "Ép khuỷu tay sát bên sườn và gồng Core để thân người giữ yên.",
            "Cuộn tạ mượt mà lên hướng về vai mà không xoay cổ tay.",
            "Hạ tạ xuống chậm rãi về tư thế duỗi thẳng tay.",
        ],
        "dip-bodyweight": [
            "Chống thẳng hai tay trên xà kép và ghì vai xuống xa tai.",
            "Giữ thân người thẳng đứng để tập trung vào tay sau hoặc hơi nghiêng trước để vào ngực dưới.",
            "Hạ người mượt mà cho đến khi cánh tay trên song song với mặt sàn.",
            "Đạp mạnh qua lòng bàn tay để đẩy người về vị trí khóa khớp khuỷu tay.",
        ],
        "dip-weighted": [
            "Đeo chắc đai tạ và khóa khớp tay vững vàng ở đỉnh xà kép.",
            "Hạ bả vai xuống và gồng Core để giữ khối tạ ổn định.",
            "Hạ người có kiểm soát cho đến khi khuỷu tay gập khoảng 90 độ.",
            "Đẩy thẳng người lên khóa khớp mà không nhún vai.",
        ],
        "close-grip-bench-press": [
            "Nằm phẳng trên ghế và nắm thanh đòn rộng xấp xỉ bằng vai với cổ tay thẳng hàng trên cẳng tay.",
            "Nhấc tạ khỏi giá và giữ khuỷu tay khép sát sườn góc khoảng 30 độ khi hạ xuống.",
            "Chạm nhẹ thanh đòn vào ngực dưới hoặc xương ức dưới sự kiểm soát hoàn toàn.",
            "Đẩy tạ lên mượt mà về khóa khớp bằng cách duỗi mạnh cơ tay sau.",
        ],
        "tricep-pushdown": [
            "Gắn thanh thẳng hoặc dây thừng vào ròng rọc cao và ép chặt khuỷu tay sát sườn.",
            "Hơi gập hông nhẹ về trước và gồng chặt cơ bụng.",
            "Duỗi cẳng tay thẳng xuống cho đến khi khuỷu tay khóa khớp gọn gàng.",
            "Thu tay cầm lên chậm rãi cho đến khi cẳng tay vượt qua mức song song một chút.",
        ],
        "v-handle-tricep-pushdown-cable": [
            "Nắm thanh chữ V trên ròng rọc cao, giữ thẳng cổ tay và khuỷu tay ép sát sườn.",
            "Giữ ngực cao và vai hạ thấp trong suốt hiệp tập.",
            "Nhấn thanh chữ V thẳng xuống cho đến khi hai tay duỗi thẳng hoàn toàn.",
            "Kiểm soát nhịp trả lên về góc khuỷu tay khoảng 90 độ.",
        ],
        "overhead-tricep-extension-cable": [
            "Đặt dây thừng ở ròng rọc thấp hoặc trung bình, quay lưng lại và bước tới trước với khuỷu tay gập qua đầu.",
            "Giữ cánh tay trên chếch lên sát bên đầu và gồng chặt cơ bụng.",
            "Duỗi khuỷu tay mượt mà về trước và lên trên cho đến khi tay thẳng.",
            "Hạ dây ra sau đầu có kiểm soát để kéo giãn sâu cơ tay sau.",
        ],
        "tricep-extension-dumbbell": [
            "Giữ một quả tạ đơn qua đầu bằng hai tay (hoặc một tay) và hướng khuỷu tay thẳng lên.",
            "Gồng chặt cơ bụng để lưng dưới không bị võng.",
            "Hạ tạ ra sau đầu bằng cách chỉ gập khớp khuỷu tay.",
            "Duỗi tay mượt mà trở lại khóa khớp qua đầu.",
        ],
        "incline-tricep-extension-dumbbell": [
            "Nằm ngửa trên ghế nghiêng 30–45 độ, giữ hai quả tạ đơn với tay duỗi thẳng qua đầu.",
            "Chếch nhẹ cánh tay trên ra sau phương thẳng đứng để giữ lực căng liên tục.",
            "Gập khuỷu tay để hạ tạ xuống hai bên đầu.",
            "Duỗi cẳng tay lên khóa khớp mà không di chuyển cánh tay trên.",
        ],
        "tricep-kickback-dumbbell": [
            "Gập hông về trước với lưng phẳng (hoặc chống một tay lên ghế) và nâng cánh tay trên song song thân người.",
            "Giữ cánh tay trên ép chặt cố định sát bên sườn trong suốt cả hiệp.",
            "Duỗi thẳng cẳng tay ra sau hết cỡ và siết chặt cơ tay sau ở đỉnh.",
            "Hạ tạ chậm rãi về góc khuỷu tay 90 độ mà không đung đưa.",
        ],
        "skull-crusher-barbell": [
            "Nằm phẳng trên ghế giữ thanh đòn hoặc thanh EZ phía trên ngực trên với tay nắm rộng bằng vai.",
            "Chếch nhẹ cánh tay trên về phía đầu và giữ cố định vị trí đó.",
            "Gập khuỷu tay để hạ thanh đòn mượt mà về gần trán hoặc ngay phía sau đỉnh đầu.",
            "Duỗi mạnh khuỷu tay trở lại vị trí khóa khớp ban đầu.",
        ],
        "french-press": [
            "Ngồi thẳng hoặc nằm trên ghế hơi dốc, giữ thanh EZ qua đầu với lòng bàn tay hướng trước.",
            "Giữ khuỷu tay khép gọn vào trong thay vì bè rộng và gồng Core.",
            "Hạ thanh đòn ra sau đầu cho đến khi cẳng tay vượt qua mức song song.",
            "Dùng lực cơ tay sau duỗi khuỷu tay trở lại đỉnh.",
        ],

        // LEGS
        "back-squat-barbell": [
            "Đặt thanh đòn ngang lưng trên, nhấc khỏi giá và đứng rộng bằng vai cân bằng.",
            "Hít sâu gồng chặt bụng và bắt đầu hạ người bằng cách gập hông cùng gối đồng thời.",
            "Hạ xuống có kiểm soát đến khi nếp gấp hông ít nhất ngang gối, đầu gối hướng theo mũi chân.",
            "Đạp đều qua giữa bàn chân để đứng thẳng lên khóa khớp vững vàng.",
        ],
        "high-bar-squat-barbell": [
            "Đặt thanh đòn cao trên phần cầu vai và kéo khuỷu tay xuống dưới thanh đòn.",
            "Gồng Core và giữ thân người thẳng đứng nhất có thể khi hạ xuống.",
            "Ngồi thẳng xuống giữa hai gót chân hết độ sâu với đầu gối hướng về trước theo mũi chân.",
            "Đạp mạnh qua giữa bàn chân và đùi trước để đứng dậy, tránh đổ người về trước.",
        ],
        "goblet-squat": [
            "Ôm một quả tạ đơn theo chiều dọc sát ngực trên với khuỷu tay khép bên dưới.",
            "Đứng rộng hơn vai một chút với mũi chân hơi xoay nhẹ ra ngoài.",
            "Squat sâu xuống giữa hai gối trong khi giữ ngực thẳng và gót chân bám sàn.",
            "Đạp qua hai bàn chân để đứng dậy và siết mông ở đỉnh.",
        ],
        "bulgarian-split-squat": [
            "Đặt mu bàn chân sau lên ghế phía sau và bước chân trước đủ xa để giữ thăng bằng.",
            "Gồng bụng với thân người hơi đổ nhẹ về trước và cầm tạ đơn hai bên.",
            "Hạ gối sau hướng xuống sàn trong khi giữ gối trước thẳng hàng trên mũi chân.",
            "Đạp mạnh qua giữa bàn chân và gót chân trước để trở về vị trí ban đầu.",
        ],
        "leg-press": [
            "Đặt hai bàn chân rộng bằng vai trên bàn đạp và giữ lưng dưới áp phẳng vào đệm.",
            "Mở chốt an toàn và gồng cơ bụng trước khi gập gối.",
            "Hạ bàn đạp mượt mà đến khi đầu gối đạt ít nhất 90 độ mà không cuộn hông lên.",
            "Đạp mạnh qua cả bàn chân về gần khóa khớp gối (không khóa cứng gối).",
        ],
        "leg-press-45-degrees": [
            "Đặt hai bàn chân ở giữa bàn đạp rộng bằng vai với mũi chân hơi xoay nhẹ ra ngoài.",
            "Nắm chặt tay cầm hai bên để cố định hông và lưng dưới sát vào ghế.",
            "Hạ xe tạ có kiểm soát cho đến khi đùi gần chạm thân người mà không cong lưng dưới.",
            "Đạp đều qua gót chân và giữa bàn chân trở về vị trí ban đầu.",
        ],
        "hack-squat-machine": [
            "Ép phẳng lưng trên và hông vào đệm tựa, đặt hai bàn chân rộng bằng vai trên bệ đạp.",
            "Mở chốt an toàn, gồng chặt cơ bụng và giữ gót chân bám chặt xuống bệ.",
            "Hạ người mượt mà vào tư thế gập gối sâu cho đến khi đùi sau gần chạm bắp chân mà không nhấc lưng dưới.",
            "Đạp đều qua giữa bàn chân trở về gần khóa khớp gối.",
        ],
        "leg-extension": [
            "Căn chỉnh khớp gối thẳng hàng với trục xoay của máy và đặt đệm ngay trên mũi giày.",
            "Nắm chặt tay cầm hai bên và giữ hông ép sát mặt ghế.",
            "Duỗi gối mượt mà cho đến khi chân thẳng và siết chặt cơ đùi trước ở đỉnh.",
            "Hạ tạ xuống chậm rãi, không để chồng tạ va đập.",
        ],
        "single-leg-leg-extension": [
            "Căn chỉnh đầu gối chân tập trùng với trục xoay máy và ép lưng vào tựa ghế.",
            "Duỗi thẳng một chân mượt mà đến khóa khớp và giữ siết đùi trước một nhịp.",
            "Hạ đệm xuống chậm rãi có kiểm soát về góc ban đầu.",
            "Hoàn thành đủ số lần một bên rồi đổi sang chân còn lại.",
        ],
        "walking-lunge-dumbbell": [
            "Đứng thẳng cầm tạ đơn hai bên và bước một bước vừa phải về trước có kiểm soát.",
            "Hạ gối sau mượt mà xuống gần sàn với cẳng chân trước gần như thẳng đứng.",
            "Đạp qua gót chân và giữa bàn chân trước để bước thẳng vào sải chân tiếp theo.",
            "Giữ thân người thẳng đứng và cơ bụng gồng chặt suốt từng bước.",
        ],
        "step-up-dumbbell": [
            "Đứng đối diện bục hoặc ghế chắc chắn (ngang tầm gối hoặc thấp hơn một chút), hai tay cầm tạ đơn bên hông.",
            "Đặt trọn một bàn chân vững vàng lên bục và hơi nghiêng thân người về trước trên bàn chân trụ.",
            "Đạp mạnh qua gót chân và giữa bàn chân trên bục mà không bật đẩy bằng mũi chân sau.",
            "Hạ người xuống chậm rãi có kiểm soát và hoàn thành đủ số lần trước khi đổi bên.",
        ],
        "reverse-lunge-dumbbell": [
            "Đứng thẳng cầm tạ đơn hai bên với hai chân rộng bằng hông và cơ bụng gồng chặt.",
            "Bước lùi một chân ra sau mượt mà và hạ gối sau xuống gần sàn trong khi giữ cẳng chân trước gần thẳng đứng.",
            "Hơi đổ người về trước nhẹ để vào mông nhiều hơn hoặc giữ lưng thẳng để nhấn mạnh đùi trước.",
            "Đạp qua giữa bàn chân và gót chân trước để trở về tư thế đứng thẳng.",
        ],
        "deadlift-barbell": [
            "Đứng với giữa bàn chân dưới thanh đòn, gập hông nắm tạ ngay ngoài đầu gối và giữ lưng phẳng.",
            "Kéo căng thanh đòn trước khi nhấc, hạ vai kích hoạt cơ xô và gồng chặt Core.",
            "Đạp sàn bằng lực chân trong khi giữ thanh đòn trượt sát ống đồng và đùi.",
            "Khóa khớp hông và gối cùng lúc ở đỉnh, rồi gập hông hạ tạ xuống có kiểm soát.",
        ],
        "romanian-deadlift": [
            "Đứng thẳng cầm thanh đòn ngang hông với đầu gối hơi chùng và cơ xô gồng chặt.",
            "Đẩy hông thẳng ra sau trong khi giữ thanh đòn lướt sát đùi và ống đồng.",
            "Dừng khi hông hết biên độ lùi sau và cảm nhận căng sâu cơ đùi sau với lưng giữ phẳng.",
            "Đẩy hông về trước để đứng thẳng và siết chặt mông ở điểm khóa khớp.",
        ],
        "romanian-deadlift-dumbbell": [
            "Cầm hai quả tạ đơn trước đùi với đầu gối hơi gập nhẹ và vai kéo ra sau.",
            "Gập hông bằng cách đẩy mông ra sau trong khi giữ tạ sát hai chân.",
            "Hạ tạ cho đến khi cảm thấy đùi sau căng tối đa mà không cong lưng dưới.",
            "Đẩy hông về trước mượt mà để đứng thẳng hoàn toàn.",
        ],
        "hamstring-curl": [
            "Căn chỉnh khớp gối với trục xoay máy và đặt đệm êm ngay phía trên gót chân.",
            "Giữ hông và thân trên ép sát vào đệm trong suốt chuyển động.",
            "Cuộn gót chân về phía mông mượt mà mà không nhấc khung chậu lên.",
            "Hạ tạ chậm rãi về gần duỗi thẳng gối.",
        ],
        "leg-curl": [
            "Đặt trục xoay máy thẳng hàng với đầu gối và khóa đệm đùi hoặc hông chắc chắn.",
            "Hơi gập cổ chân và cuộn đệm qua hết biên độ chuyển động.",
            "Dừng nhẹ ở điểm co cơ đùi sau tối đa.",
            "Kiểm soát nhịp trả về mượt mà để giữ lực căng liên tục lên đùi sau.",
        ],
        "seated-leg-curl": [
            "Chỉnh tựa lưng và căn đầu gối thẳng hàng với trục xoay máy, sau đó khóa đệm đùi vừa khít phía trên đùi.",
            "Bắt đầu với hai chân duỗi thẳng về trước để cảm nhận độ căng sâu của cơ đùi sau.",
            "Kéo gót chân mượt mà xuống dưới mặt ghế qua hết biên độ chuyển động.",
            "Trả về chậm rãi có kiểm soát đến điểm giãn ban đầu mà không để chồng tạ nghỉ.",
        ],
        "single-leg-lying-leg-curl": [
            "Nằm sấp với đầu gối trùng trục xoay máy và hông ép sát xuống ghế.",
            "Cuộn một gót chân mượt mà về phía mông trong khi giữ khung chậu phẳng.",
            "Dừng ở điểm siết trên cùng, sau đó hạ xuống chậm rãi trong 2–3 giây.",
            "Hoàn thành đủ số lần một chân trước khi đổi bên.",
        ],
        "kettlebell-swing": [
            "Đứng rộng hơn vai một chút với quả tạ chuông đặt trước mặt khoảng một bàn chân.",
            "Vung tạ ra sau cao giữa hai đùi với lưng phẳng và gối hơi gập.",
            "Đánh hông về trước dứt khoát để đưa tạ chuông bay lên ngang ngực với tay giữ thẳng.",
            "Để tạ rơi tự nhiên trở lại vào nhịp gập hông và hấp thụ xung lực mượt mà.",
        ],
        "hip-abduction-machine": [
            "Ngồi thẳng lưng (hoặc hơi ngả nhẹ về trước để tăng kích thích mông trên) với mặt ngoài đầu gối tựa vào đệm.",
            "Gồng cơ bụng và giữ khung chậu cố định sát vào ghế.",
            "Đẩy hai đầu gối mở rộng sang hai bên mượt mà hết mức khớp hông cho phép.",
            "Giữ điểm siết mông ngoài một nhịp, sau đó thu về chậm rãi có kiểm soát.",
        ],
        "hip-adduction-machine": [
            "Ngồi tựa chắc vào lưng ghế với đệm trong đặt gọn vào mặt trong đầu gối hoặc đùi.",
            "Bắt đầu từ độ mở căng thoải mái có kiểm soát, không ép giãn khớp hông quá mức.",
            "Siết đùi trong khép hai chân lại mượt mà cho đến khi hai đệm chạm nhau phía trước.",
            "Mở chân ra chậm rãi có kiểm soát trở về vị trí giãn ban đầu.",
        ],
        "standing-calf-raise": [
            "Đặt mũi bàn chân lên mép bệ đứng với hai vai tì chắc dưới đệm vai.",
            "Hạ gót chân chậm rãi xuống hết cỡ để kéo giãn cổ chân và dừng 1 giây ở đáy.",
            "Nhón thẳng lên các ngón chân cái cao nhất có thể và siết chặt bắp chân.",
            "Hạ xuống có kiểm soát, không nhún nảy ở điểm dưới cùng.",
        ],
        "seated-calf-raise": [
            "Ngồi đặt phần mũi bàn chân lên bệ đạp và khóa đệm gối vừa khít phía trên đùi dưới.",
            "Hạ gót chân xuống sâu hết cỡ để kéo giãn cổ chân và dừng 1 giây nhằm triệt tiêu đà nảy.",
            "Nhấn mạnh qua mũi bàn chân và siết chặt bắp chân ở điểm cao nhất.",
            "Hạ xuống mượt mà trong 2–3 giây để giữ căng tối đa nhóm cơ dép (soleus).",
        ],

        // GLUTES
        "hip-thrust-barbell": [
            "Tựa lưng trên (ngay dưới xương bả vai) lên ghế với thanh đòn có đệm lót ngang nếp gấp hông.",
            "Đặt bàn chân phẳng sao cho cẳng chân thẳng đứng khi hông lên hết biên độ.",
            "Đạp qua gót chân, hơi thu cằm và siết chặt cơ mông ở điểm cao nhất.",
            "Hạ hông xuống mượt mà có kiểm soát, không ưỡn võng lưng dưới.",
        ],
        "hip-thrust-machine": [
            "Chỉnh đệm lưng ngay dưới xương bả vai và cài dây đai vừa khít ngang hông.",
            "Đặt bàn chân phẳng trên bệ với cẳng chân thẳng đứng ở đỉnh động tác.",
            "Đạp qua gót chân để duỗi hông hoàn toàn và giữ siết mông một nhịp.",
            "Kiểm soát tạ hạ xuống đáy mà vẫn giữ khung chậu ổn định.",
        ],
        "cable-glute-kickback": [
            "Đeo vòng cổ chân vào ròng rọc thấp, đứng quay mặt vào máy và chống hai tay lên khung với thân hơi nghiêng nhẹ.",
            "Giữ gối chân trụ hơi mềm, gồng chặt bụng và giữ thẳng lưng dưới tự nhiên.",
            "Đá chân có dây cáp mượt mà ra sau và hơi chếch ra ngoài bằng lực siết mông — tránh võng lưng.",
            "Dừng nhẹ ở điểm duỗi tối đa, sau đó thu chân về chậm rãi có kiểm soát.",
        ],
        "glute-bridge-barbell": [
            "Nằm phẳng trên sàn với gối gập, hai bàn chân đặt rộng bằng vai và thanh đòn có đệm ngang nếp gấp hông.",
            "Gồng chặt bụng và thu xương sườn xuống để lưng dưới luôn thẳng tự nhiên.",
            "Đạp lực qua gót chân để nâng hông lên thành đường thẳng từ vai đến gối, siết chặt cơ mông.",
            "Hạ hông xuống sàn mượt mà có kiểm soát.",
        ],
        "glute-bridge-dumbbell": [
            "Nằm ngửa trên sàn với gối gập, bàn chân phẳng và giữ một quả tạ đơn chắc chắn ngang nếp gấp hông.",
            "Hơi cuộn xương chậu và gồng chặt Core trước khi đẩy lên.",
            "Đạp qua gót chân để nâng hông lên cao và siết chặt cơ mông ở điểm đỉnh.",
            "Hạ xuống mượt mà có kiểm soát mà vẫn giữ lực gồng cơ bụng.",
        ],
        "sumo-deadlift-barbell": [
            "Đứng chân rộng với mũi chân xoay ra 30–45 độ và nắm thanh đòn bên trong hai đầu gối với tay thẳng.",
            "Đẩy đầu gối mở hướng theo mũi chân, hạ hông vào thế và nâng ngực với cột sống phẳng.",
            "Đạp tách sàn sang hai bên bằng lực bàn chân trong khi giữ thanh đòn sát cơ thể.",
            "Khóa khớp hông và siết mông mượt mà ở đỉnh, rồi gập hông hạ tạ có kiểm soát.",
        ],
        "cable-pull-through": [
            "Gắn dây thừng vào ròng rọc thấp, quay lưng lại với máy và đứng chân rộng bằng vai kẹp dây giữa hai chân.",
            "Đẩy hông thẳng ra sau với đầu gối hơi chùng và lưng phẳng cho đến khi căng sâu đùi sau và mông.",
            "Giữ hai tay thẳng giữa hai chân như hai móc treo thụ động.",
            "Đánh hông về trước dứt khoát bằng cách siết chặt cơ mông ở đỉnh mà không ưỡn võng lưng dưới.",
        ],

        // CORE
        "plank": [
            "Đặt hai cẳng tay xuống sàn với khuỷu tay ngay dưới vai và hai chân duỗi thẳng.",
            "Hơi cuộn xương chậu, siết mông và gồng cứng cơ bụng.",
            "Giữ đầu thẳng tự nhiên và thân người thành một đường thẳng, không để hông võng hay nhô cao.",
            "Hít thở đều đặn qua lồng ngực trong khi giữ lực gồng toàn thân.",
        ],
        "hanging-leg-raise": [
            "Treo người trên xà đơn với khớp vai chủ động và hai chân duỗi thẳng khép sát.",
            "Bắt đầu bằng cách cuộn xương chậu lên hướng về xương sườn thay vì chỉ vung chân.",
            "Nâng chân lên ngang hông hoặc cao hơn một cách mượt mà có kiểm soát.",
            "Hạ xuống chậm rãi về vị trí ban đầu, tránh đung đưa người.",
        ],
        "sit-up": [
            "Nằm ngửa gập gối, bàn chân cố định hoặc đặt phẳng và tay đặt nhẹ sau đầu hoặc trước ngực.",
            "Thở ra và cuộn cột sống lên mượt mà từng đốt sống một.",
            "Ngồi thẳng ở đỉnh động tác mà không giật cổ.",
            "Hạ thân người xuống sàn có kiểm soát.",
        ],
        "reverse-abs-crunch": [
            "Nằm ngửa trên sàn với tay xuôi theo thân và đầu gối gập 90 độ.",
            "Ép lưng dưới xuống sàn và cuộn gối cùng hông hướng lên phía ngực.",
            "Dừng nhẹ khi xương cụt nhấc khỏi sàn và siết chặt cơ bụng dưới.",
            "Hạ hông và chân xuống chậm rãi mà không để lưng dưới bị võng.",
        ],
        "cable-crunch": [
            "Quỳ gối quay mặt về phía ròng rọc cao, giữ hai đầu dây thừng cạnh thái dương hoặc ngực trên.",
            "Giữ hông cố định ngay trên đầu gối và gồng chặt cơ bụng.",
            "Thở ra và cuộn lồng ngực xuống hướng về hông cho đến khi khuỷu tay gần chạm đùi.",
            "Trở lại tư thế thẳng lưng ban đầu chậm rãi trong khi vẫn giữ cơ bụng căng.",
        ],
        "ab-wheel-rollout": [
            "Quỳ trên thảm, nắm tay cầm con lăn ngay dưới vai với xương chậu hơi cuộn vào.",
            "Gồng chặt cơ bụng và mông trước khi lăn về trước để lưng dưới không bao giờ bị võng.",
            "Lăn người thẳng về trước mượt mà đến giới hạn vẫn giữ được cột sống thẳng vững vàng.",
            "Kéo người trở lại tư thế quỳ ban đầu bằng cách siết mạnh cơ bụng và cơ xô.",
        ],
        "pallof-press": [
            "Đặt tay cầm dây cáp ngang tầm ngực, đứng nghiêng vuông góc với máy và giữ tay cầm trước xương ức bằng hai tay.",
            "Bước sang ngang tạo lực căng, hơi chùng gối và gồng chặt bụng mông hướng thẳng về trước.",
            "Đẩy thẳng tay cầm ra trước ngực mà không để thân người bị xoay về phía ròng rọc.",
            "Giữ 1–2 giây với tay duỗi thẳng, sau đó thu tay về có kiểm soát.",
        ],
        "russian-twist": [
            "Ngồi trên sàn gập gối, ngả thân người ra sau khoảng 45 độ với lưng phẳng và gồng chặt cơ bụng.",
            "Giữ ngực mở (bàn chân chạm sàn hoặc nhấc nhẹ lên) để duy trì lực căng Core.",
            "Xoay lồng ngực mượt mà từ bên này sang bên kia thay vì chỉ vung hai cánh tay.",
            "Hít thở nhịp nhàng và kiểm soát từng nhịp xoay, không để lưng dưới cong tròn.",
        ],
        "side-plank": [
            "Nằm nghiêng một bên với cẳng tay đặt phẳng trên sàn và khuỷu tay thẳng hàng ngay dưới vai.",
            "Xếp chồng hoặc đặt so le hai bàn chân, nhấc hông khỏi sàn tạo đường thẳng từ đầu đến gót chân.",
            "Siết chặt cơ liên sườn và mông để giữ hông nâng cao mà không xoay đổ về trước hay sau.",
            "Hít thở đều trong lúc giữ tư thế, sau đó thực hiện đều cho bên còn lại.",
        ],
        "dead-bug": [
            "Nằm ngửa trên sàn với hai tay giơ thẳng lên trần và hai gối gập 90 độ ngay trên hông.",
            "Ép nhẹ lưng dưới chạm sàn và thở ra để kích hoạt Core sâu.",
            "Duỗi chậm một tay qua đầu cùng chân đối diện thẳng ra ngay sát mặt sàn mà không nhấc lưng dưới.",
            "Thu về giữa mượt mà và đổi bên luân phiên với sự kiểm soát hoàn toàn.",
        ],

        // CARDIO
        "outdoor-running": [
            "Bắt đầu với 3–5 phút đi bộ nhanh hoặc chạy nhẹ để làm nóng khớp và bắp chân.",
            "Giữ tư thế thẳng người với độ nghiêng nhẹ về trước từ cổ chân và vai thả lỏng.",
            "Tiếp đất nhẹ nhàng dưới trọng tâm cơ thể với nhịp bước đều và gọn.",
            "Kết thúc bằng vài phút đi bộ thả lỏng để nhịp tim hạ xuống từ từ.",
        ],
        "zone2-cycling": [
            "Chỉnh độ cao yên sao cho đầu gối giữ độ cong nhẹ ở điểm đạp thấp nhất.",
            "Duy trì nhịp đạp đều đặn khoảng 80–95 vòng/phút với thân trên thả lỏng.",
            "Giữ cường độ ở mức hiếu khí nhẹ nhàng, vẫn có thể hít thở đều hoặc nói chuyện ngắn.",
            "Đạp ở mức kháng lực nhẹ 3–5 phút cuối buổi để hạ nhiệt.",
        ],
        "walk": [
            "Đứng thẳng với đầu ngẩng tự nhiên, vai thả lỏng và cơ bụng gồng nhẹ.",
            "Bước tới mượt mà, lăn từ gót chân đến mũi chân với sải bước nhanh tự nhiên.",
            "Đánh tay tự nhiên hai bên với khuỷu tay gập khoảng 90 độ để giữ nhịp.",
            "Duy trì hơi thở đều và tốc độ ổn định trong suốt quãng đường hoặc thời gian mục tiêu.",
        ],
        "jumping-jack": [
            "Đứng thẳng hai chân khép, gối hơi mềm và hai tay buông dọc theo thân.",
            "Bật nhảy tách hai chân rộng hơn vai đồng thời vung hai tay lên cao qua đầu.",
            "Tiếp đất nhẹ nhàng bằng mũi bàn chân với gối hơi chùng để giảm chấn động.",
            "Nhảy khép chân và hạ tay về tư thế ban đầu ngay lập tức theo nhịp liên tục mượt mà.",
        ],
        "incline-treadmill-walk": [
            "Chỉnh độ dốc máy chạy từ 6% đến 12% và chọn tốc độ đi bộ nhanh vừa phải mà không vịn chặt vào tay nắm.",
            "Giữ thân người thẳng tự nhiên với độ nghiêng nhẹ từ cổ chân và đạp mượt qua cơ mông cùng bắp chân.",
            "Duy trì nhịp thở mũi hoặc cường độ Zone 2 ổn định suốt buổi tập.",
            "Hạ độ dốc về phẳng trong 2–3 phút cuối để hạ nhiệt.",
        ],
        "stair-climber": [
            "Bước lên máy với tư thế thẳng người, chỉ đặt nhẹ đầu ngón tay lên tay vịn để giữ thăng bằng — tránh tì đè cả cẳng tay.",
            "Đặt trọn bàn chân lên từng bậc và đạp qua gót chân cùng giữa bàn chân để kích hoạt mông và đùi trước.",
            "Duy trì nhịp bước đều đặn phù hợp với vùng nhịp tim mục tiêu.",
            "Giảm tốc độ bậc thang trong 2–3 phút cuối để hạ nhiệt an toàn.",
        ],
        "rowing-machine": [
            "Cài dây bàn chân vừa khít và nắm tay cầm nhẹ nhàng với vai thả lỏng, lưng giữ phẳng.",
            "Bắt đầu mỗi nhịp kéo bằng cách đạp mạnh qua hai chân, sau đó ngả nhẹ lưng và kéo tay cầm về sườn dưới.",
            "Thu về mượt mà theo thứ tự ngược lại: duỗi tay về trước, gập thân theo hông, rồi co gối về vị trí chuẩn bị.",
            "Duy trì nhịp kéo ổn định (22–28 nhịp/phút) với hơi thở mạnh mẽ nhịp nhàng.",
        ],
        "elliptical": [
            "Bước chắc chắn lên bàn đạp, đứng thẳng lưng với cơ bụng gồng nhẹ và vai thả lỏng.",
            "Đạp đều qua cả bàn chân đồng thời đẩy và kéo hai tay cầm di động theo nhịp đồng bộ.",
            "Tránh nhón nảy trên mũi chân hoặc khom người tì vào bảng điều khiển.",
            "Giảm mức kháng lực trong 2–3 phút cuối để đưa nhịp tim xuống từ từ.",
        ],
        "jump-rope": [
            "Giữ tay cầm nhẹ ngang tầm hông với khuỷu tay khép gần sườn và đầu gối hơi chùng mềm.",
            "Quay dây chủ yếu bằng cổ tay — không dùng cả khớp vai — theo vòng quay gọn và đều.",
            "Bật nhảy vừa đủ cao (2–5 cm) để dây lướt qua và tiếp đất êm ái trên mũi bàn chân.",
            "Gồng nhẹ Core và hít thở nhịp nhàng theo từng hiệp thời gian hoặc số lần nhảy.",
        ],
        "burpees": [
            "Bắt đầu đứng thẳng, hạ người đặt hai tay rộng bằng vai xuống sàn rồi bật hoặc bước chân ra sau vào tư thế plank.",
            "Gồng chặt Core giữ hông ngang bằng — có thể hạ ngực chạm sàn chống đẩy để tăng thử thách.",
            "Thu bật hai chân về ngay ngoài hai tay vào tư thế squat chuẩn bị.",
            "Bật nhảy thẳng lên có kiểm soát (hoặc đứng thẳng dậy) và tiếp đất êm với gối hơi chùng.",
        ],
        "arm-circles": [
            "Đứng thẳng hai chân rộng bằng hông, dang thẳng hai tay sang ngang ngang vai.",
            "Xoay hai tay thành vòng tròn nhỏ đến vừa về phía trước một cách êm ái, không nhún vai lên tai.",
            "Đổi chiều xoay ngược lại với số lần hoặc thời gian tương đương, kết thúc bằng vài vòng xoay vai ra sau.",
        ],
        "band-pull-apart": [
            "Cầm dây kháng lực nhẹ trước ngực, hai tay duỗi thẳng rộng bằng vai và lòng bàn tay hướng xuống.",
            "Ép chặt hai bả vai vào nhau để kéo giãn dây sang hai bên cho tới khi dây chạm nhẹ giữa ngực.",
            "Kiểm soát khi đưa tay về vị trí ban đầu, tránh khom vai về trước hoặc ưỡn lưng dưới.",
        ],
        "band-shoulder-dislocates": [
            "Cầm dây kháng lực nhẹ thật rộng phía trước đùi, giữ khuỷu tay thẳng và thả lỏng cổ.",
            "Giữ chặt Core và từ từ đưa dây qua đầu ra sau trong biên độ thoải mái, không đau khớp vai.",
            "Đưa dây mượt mà trở lại phía trước; chỉ thu hẹp tay dần khi độ linh hoạt vai cải thiện.",
        ],
        "wall-slides": [
            "Đứng gót chân cách tường một chút, áp nhẹ lưng dưới, lưng trên và đầu sát vào tường.",
            "Nâng khuỷu tay và cổ tay áp tường thành hình chữ W mà không ưỡn khung sườn.",
            "Từ từ trượt tay thẳng lên thành chữ Y, dừng nhẹ 1 giây rồi hạ xuống có kiểm soát.",
        ],
        "scapular-push-up": [
            "Vào tư thế plank cao, cổ tay ngay dưới vai, khuỷu tay giữ thẳng hoàn toàn và gồng chặt mông, bụng.",
            "Hạ nhẹ ngực xuống gần sàn bằng cách khép hai bả vai lại với nhau mà không gập khuỷu tay.",
            "Đẩy mạnh mặt sàn để tách hai bả vai ra và hơi gù nhẹ lưng trên, lặp lại đều nhịp.",
        ],
        "cat-cow": [
            "Chống hai tay dưới vai và hai gối dưới hông ở tư thế cột sống thẳng tự nhiên.",
            "Hít vào, võng nhẹ lưng dưới, mở ngực hướng về trước và nâng nhẹ cằm (tư thế Bò).",
            "Thở ra, cuộn xương chậu, cong tròn lưng trên hướng lên trần và thả lỏng cổ (tư thế Mèo).",
        ],
        "thoracic-open-book": [
            "Nằm nghiêng với hông và gối gập 90 độ, hai tay chồng lên nhau duỗi thẳng trước ngực.",
            "Giữ đầu gối trên ép xuống sàn hoặc con lăn, từ từ mở tay trên qua thân sang phía đối diện.",
            "Đưa mắt nhìn theo bàn tay, thở ra giãn nhẹ lưng giữa rồi trở về chậm và đổi bên.",
        ],
        "worlds-greatest-stretch": [
            "Bước dài chân trước vào tư thế lunge, đặt hai tay sát bên trong bàn chân trước và duỗi thẳng chân sau.",
            "Hạ nhẹ khuỷu tay bên trong xuống gần mắt cá chân trước để mở sâu khớp hông.",
            "Xoay ngực mở về phía gối trước và vươn tay lên cao, sau đó đổi bên mượt mà.",
        ],
        "leg-swings": [
            "Đứng cạnh tường hoặc khung tạ để giữ thăng bằng, dồn trọng tâm vững lên chân trụ hơi chùng gối.",
            "Gồng nhẹ bụng và đá lăng chân còn lại tới trước - ra sau theo nhịp con lắc có kiểm soát.",
            "Có thể đá lăng ngang sang hai bên để mở khớp hông rồi đổi đều sang chân còn lại.",
        ],
        "ninety-ninety-hip-switches": [
            "Ngồi thẳng lưng với hai gối gập 90 độ — một cẳng chân phía trước và chân kia mở ngang sang bên.",
            "Giữ ngực mở (có thể chống nhẹ ngón tay sau lưng nếu cần), từ từ đảo hai đầu gối chuyển sang bên 90/90 đối diện.",
            "Di chuyển có kiểm soát quanh khớp hông, không ép đau và dừng nhẹ 1 giây ở mỗi bên.",
        ],
        "bodyweight-squat-to-stand": [
            "Đứng rộng hơn hông một chút, gập người xuống nắm lấy mũi chân hoặc cổ chân với hai tay thẳng.",
            "Hạ hông xuống sâu giữa hai gối thành tư thế squat đồng thời nâng ngực thẳng và giữ gót chân bám sàn.",
            "Vẫn giữ tay ở mũi chân, đẩy hông lên cao để kéo giãn nhẹ đùi sau rồi lặp lại mượt mà.",
        ],
        "inchworm-walkout": [
            "Đứng thẳng, gập hông với gối hơi chùng rồi đặt hai lòng bàn tay phẳng xuống sàn trước mũi chân.",
            "Dùng tay bò dần về phía trước tới khi vào tư thế plank cao thẳng người và siết chắc Core.",
            "Dừng 1 giây rồi bò tay lùi về phía chân và đứng thẳng dậy.",
        ],
        "glute-bridge-activation": [
            "Nằm ngửa trên thảm, gập gối với bàn chân đặt rộng bằng hông và hai tay thả lỏng dọc thân.",
            "Đạp mạnh gót chân và siết cơ mông nâng hông lên cho tới khi gối - hông - vai tạo thành đường thẳng.",
            "Giữ 2 giây trên đỉnh mà không võng lưng dưới, sau đó hạ xuống chậm và lặp lại.",
        ],
        "doorway-chest-stretch": [
            "Đứng giữa khung cửa, đặt hai cẳng tay hoặc bàn tay lên khung với khuỷu tay ngang vai.",
            "Bước nhẹ một chân lên trước và ngả ngực tới cho tới khi cảm nhận lực căng dễ chịu ở cơ ngực.",
            "Gồng nhẹ Core, hạ vai tránh rụt cổ và hít thở chậm đều trong suốt thời gian giữ.",
        ],
        "cross-body-shoulder-stretch": [
            "Đưa một tay thẳng ngang qua trước ngực ở độ cao ngang vai.",
            "Dùng cẳng tay còn lại đỡ phía trên hoặc dưới khuỷu tay rồi kéo nhẹ tay sát vào ngực.",
            "Giữ vai bên đang giãn thả lỏng xuống dưới, thở đều rồi đổi bên.",
        ],
        "overhead-tricep-stretch": [
            "Giơ một tay qua đầu, gập khuỷu tay sao cho bàn tay thả xuống giữa hai bả vai.",
            "Dùng tay còn lại đặt lên khuỷu tay và ấn nhẹ xuống trong khi giữ khung sườn thu gọn.",
            "Giữ lưng thẳng, cổ thoải mái trong suốt thời gian giữ rồi đổi tay.",
        ],
        "bicep-wall-stretch": [
            "Đứng sát bên tường, đặt lòng bàn tay phẳng ra sau ngang vai với các ngón tay hướng ra sau hoặc chếch xuống.",
            "Giữ khuỷu tay thẳng và từ từ xoay ngực ra xa tường cho tới khi giãn nhẹ tay trước và mặt trước vai.",
            "Duy trì ở mức căng dễ chịu không nhói khớp vai trước rồi đổi bên.",
        ],
        "childs-pose-lat-stretch": [
            "Quỳ trên thảm, hai ngón chân cái chạm nhau và mở rộng hai gối thoải mái, ngồi lùi hông về gót chân.",
            "Vươn hai tay thật dài về phía trước trên sàn và từ từ thả ngực hạ thấp xuống thảm.",
            "Hít thở sâu vào khung sườn và cơ xô — có thể dịch hai tay sang trái và phải để giãn kỹ từng bên.",
        ],
        "thread-the-needle": [
            "Bắt đầu ở tư thế chống hai tay hai gối dưới vai và hông.",
            "Luồn một tay ngửa lòng bàn tay xuống dưới thân người cho tới khi vai và thái dương tựa nhẹ lên thảm.",
            "Thả lỏng cổ, hít thở sâu cảm nhận lưng trên và vai sau được kéo giãn rồi đổi bên.",
        ],
        "kneeling-hip-flexor-stretch": [
            "Quỳ một gối lên thảm (có thể lót đệm), chân trước đặt vuông góc với sàn ngay dưới gối.",
            "Cuộn nhẹ xương chậu ra sau và siết mông chân quỳ để khóa đúng nhóm cơ gập hông.",
            "Đẩy nhẹ hông về trước mà không ưỡn lưng dưới, giữ đều rồi đổi chân.",
        ],
        "standing-quad-stretch": [
            "Đứng thẳng gần tường hoặc khung tạ để giữ thăng bằng, nắm cổ chân kéo nhẹ gót chân về phía mông.",
            "Giữ hai gối gần sát nhau và cuộn nhẹ xương chậu để giãn sâu cơ đùi trước.",
            "Thả lỏng vai, giữ đều nhịp thở rồi đổi sang chân còn lại.",
        ],
        "seated-hamstring-stretch": [
            "Ngồi thẳng lưng trên sàn với hai chân duỗi thẳng phía trước, mũi chân hơi hướng về phía ống đồng.",
            "Gập người từ khớp hông giữ lưng thẳng cho tới khi cảm nhận lực giãn vừa phải dọc đùi sau.",
            "Tránh cong gù lưng dưới quá mức; thả lỏng vai và thở chậm đều.",
        ],
        "supine-figure-four-stretch": [
            "Nằm ngửa gập gối, bắt chéo một mắt cá chân lên đùi chân kia ngay phía trên đầu gối.",
            "Luồn tay nắm phía sau đùi chân trụ và kéo nhẹ hai chân về phía ngực trong khi giữ xương cụt bám thảm.",
            "Hít thở sâu giúp giải phóng căng cứng cơ mông và hông ngoài rồi đổi bên đều nhau.",
        ],
        "standing-calf-wall-stretch": [
            "Đứng đối diện tường, chống hai tay ngang ngực và bước thẳng một chân ra sau với gót chân ép chặt xuống sàn.",
            "Gập nhẹ gối trước và ngả người tới tường cho tới khi cảm nhận cơ bắp chân sau căng đều.",
            "Giữ nguyên tư thế không nhún giật rồi đổi chân.",
        ],
        "cobra-abs-stretch": [
            "Nằm sấp trên thảm, hai chân duỗi thẳng ra sau và hai lòng bàn tay đặt ngay dưới vai.",
            "Nhấn nhẹ tay nâng ngực lên cao trong khi vẫn giữ hông áp êm trên sàn.",
            "Thả lỏng nhẹ cơ mông, hạ vai xa tai và hít thở sâu để kéo giãn toàn bộ vùng bụng.",
        ],
    ]
}
