import Foundation

public struct ExerciseAISuggestion: Codable, Sendable, Equatable {
    public enum Source: String, Codable, Sendable, Equatable {
        case geminiAI
        case offlineSmartFill
    }

    public var kind: ExerciseKind
    public var primaryMuscle: MuscleGroup
    public var secondaryMuscles: [MuscleGroup]
    public var equipment: String
    public var isUnilateral: Bool
    public var instructions: [String]
    public var source: Source
    public var fallbackReason: String?

    public init(
        kind: ExerciseKind,
        primaryMuscle: MuscleGroup,
        secondaryMuscles: [MuscleGroup],
        equipment: String,
        isUnilateral: Bool,
        instructions: [String],
        source: Source,
        fallbackReason: String? = nil
    ) {
        self.kind = kind
        self.primaryMuscle = primaryMuscle
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.isUnilateral = isUnilateral
        self.instructions = instructions
        self.source = source
        self.fallbackReason = fallbackReason
    }
}

public enum ExerciseAIService {
    public struct ModelSpec: Sendable, Equatable {
        public let model: String
        public let thinkingLevel: String

        public init(model: String, thinkingLevel: String) {
            self.model = model
            self.thinkingLevel = thinkingLevel
        }
    }

    public enum AIError: LocalizedError, Equatable, Sendable {
        case invalidEndpoint
        case invalidHTTPResponse(Int, String? = nil)
        case emptyContent
        case invalidJSONPayload

        public var errorDescription: String? {
            switch self {
            case .invalidEndpoint:
                return "Invalid AI endpoint."
            case .invalidHTTPResponse(let code, let detail):
                if let detail, !detail.isEmpty {
                    return detail
                }
                return "AI service returned HTTP \(code)."
            case .emptyContent:
                return "AI service returned an empty response."
            case .invalidJSONPayload:
                return "Could not parse exercise details from AI response."
            }
        }
    }

    public static let primaryModels: [ModelSpec] = [
        ModelSpec(model: "gemini-3.5-flash-lite", thinkingLevel: "MINIMAL"),
        ModelSpec(model: "gemini-3.1-flash-lite", thinkingLevel: "MINIMAL"),
    ]

    public static let backupModels: [ModelSpec] = [
        ModelSpec(model: "gemini-3.6-flash", thinkingLevel: "MINIMAL"),
        ModelSpec(model: "gemini-3.8-flash", thinkingLevel: "LOW"),
    ]

    public static let hedgeDelaySeconds: TimeInterval = 3.5
    public static let requestTimeoutSeconds: TimeInterval = 35
    private static let cacheDefaultsKey = "fittrack_ai_exercise_cache_v1"

    private static var urlSession: URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = requestTimeoutSeconds
        config.timeoutIntervalForResource = requestTimeoutSeconds + 10
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }

    public static func clearCache() {
        UserDefaults.standard.removeObject(forKey: cacheDefaultsKey)
    }

    private static func cachedSuggestion(for exerciseName: String) -> ExerciseAISuggestion? {
        guard let data = UserDefaults.standard.data(forKey: cacheDefaultsKey),
              let cache = try? JSONDecoder().decode([String: ExerciseAISuggestion].self, from: data) else {
            return nil
        }
        return cache[exerciseName.lowercased()]
    }

    private static func saveCachedSuggestion(_ suggestion: ExerciseAISuggestion, for exerciseName: String) {
        var cache: [String: ExerciseAISuggestion] = [:]
        if let data = UserDefaults.standard.data(forKey: cacheDefaultsKey),
           let existing = try? JSONDecoder().decode([String: ExerciseAISuggestion].self, from: data) {
            cache = existing
        }
        cache[exerciseName.lowercased()] = suggestion
        if let encoded = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(encoded, forKey: cacheDefaultsKey)
        }
    }

    public static func friendlyErrorMessage(for error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return "No internet connection"
            case .timedOut:
                return "AI request timed out"
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return "AI server unreachable"
            default:
                return urlError.localizedDescription
            }
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed:
                return "No internet connection"
            case NSURLErrorTimedOut:
                return "AI request timed out"
            case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed:
                return "AI server unreachable"
            default:
                break
            }
        }
        return error.localizedDescription
    }

    public static func resolvedProxyURL() -> URL? {
        guard let path = Bundle.main.path(forResource: "AIConfig", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path),
              let rawURL = dict["AI_PROXY_URL"] as? String else {
            return nil
        }
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else {
            return nil
        }
        return url
    }

    public static func bundledAPIKey() -> String? {
        guard let path = Bundle.main.path(forResource: "AIConfig", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path),
              let key = dict["GEMINI_API_KEY"] as? String else {
            return nil
        }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("YOUR_GEMINI") else {
            return nil
        }
        return trimmed
    }

    // MARK: - Main Entry Point

    public static func suggest(for exerciseName: String) async -> ExerciseAISuggestion {
        let trimmed = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return offlineAnalyze(exerciseName: "Custom Exercise")
        }

        if let cached = cachedSuggestion(for: trimmed) {
            return cached
        }

        var lastError: Error?

        if let proxyURL = resolvedProxyURL() {
            do {
                let suggestion = try await fetchFromProxy(exerciseName: trimmed, url: proxyURL)
                saveCachedSuggestion(suggestion, for: trimmed)
                return suggestion
            } catch {
                lastError = error
            }
        }

        if let apiKey = bundledAPIKey() {
            do {
                let suggestion = try await raceGeminiModels(exerciseName: trimmed, apiKey: apiKey)
                saveCachedSuggestion(suggestion, for: trimmed)
                return suggestion
            } catch {
                lastError = error
            }
        }

        var fallback = offlineAnalyze(exerciseName: trimmed)
        if let lastError {
            fallback.fallbackReason = friendlyErrorMessage(for: lastError)
        }
        return fallback
    }

    // MARK: - Proxy Client

    public static func makeProxyRequest(exerciseName: String, url: URL) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = requestTimeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["exerciseName": exerciseName], options: [])
        return request
    }

    private static func fetchFromProxy(exerciseName: String, url: URL) async throws -> ExerciseAISuggestion {
        let request = try makeProxyRequest(exerciseName: exerciseName, url: url)
        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIError.invalidHTTPResponse(-1)
        }
        guard (200...299).contains(http.statusCode) else {
            let detail = extractAPIErrorMessage(from: data)
            throw AIError.invalidHTTPResponse(http.statusCode, detail)
        }

        guard let text = String(data: data, encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIError.emptyContent
        }

        return try parseGeminiResponseJSON(text)
    }

    // MARK: - Gemini 3 Staggered Parallel Race (simplefittrack parity)

    private enum RaceEvent: Sendable {
        case suggestion(ExerciseAISuggestion)
        case primaryFailed(String)
        case backupFailed(String)
        case hedgeTick
    }

    private static func raceGeminiModels(exerciseName: String, apiKey: String) async throws -> ExerciseAISuggestion {
        return try await withThrowingTaskGroup(of: RaceEvent.self) { group in
            for spec in primaryModels {
                group.addTask {
                    do {
                        let result = try await fetchSingleGeminiModel(
                            exerciseName: exerciseName,
                            spec: spec,
                            apiKey: apiKey
                        )
                        return .suggestion(result)
                    } catch {
                        return .primaryFailed(friendlyErrorMessage(for: error))
                    }
                }
            }

            group.addTask {
                try? await Task.sleep(for: .seconds(hedgeDelaySeconds))
                return .hedgeTick
            }

            var hedgeStarted = false
            var primaryFailures = 0
            var backupFailures = 0
            var lastErrorMessage: String?

            func launchBackups(_ taskGroup: inout ThrowingTaskGroup<RaceEvent, Error>) {
                for spec in backupModels {
                    taskGroup.addTask {
                        do {
                            let result = try await fetchSingleGeminiModel(
                                exerciseName: exerciseName,
                                spec: spec,
                                apiKey: apiKey
                            )
                            return .suggestion(result)
                        } catch {
                            return .backupFailed(friendlyErrorMessage(for: error))
                        }
                    }
                }
            }

            while let event = try await group.next() {
                switch event {
                case .suggestion(let suggestion):
                    group.cancelAll()
                    return suggestion
                case .primaryFailed(let msg):
                    primaryFailures += 1
                    lastErrorMessage = msg
                    if !hedgeStarted && primaryFailures >= primaryModels.count {
                        hedgeStarted = true
                        launchBackups(&group)
                    }
                case .hedgeTick:
                    if !hedgeStarted {
                        hedgeStarted = true
                        launchBackups(&group)
                    }
                case .backupFailed(let msg):
                    backupFailures += 1
                    lastErrorMessage = msg
                }

                if primaryFailures >= primaryModels.count && hedgeStarted && backupFailures >= backupModels.count {
                    group.cancelAll()
                    throw AIError.invalidHTTPResponse(-1, lastErrorMessage ?? "All AI models timed out.")
                }
            }

            throw AIError.invalidHTTPResponse(-1, lastErrorMessage ?? "All AI models timed out.")
        }
    }

    public static func makeGeminiRequest(
        exerciseName: String,
        spec: ModelSpec = primaryModels[0],
        apiKey: String
    ) throws -> URLRequest {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(spec.model):generateContent") else {
            throw AIError.invalidEndpoint
        }

        let validMuscles = MuscleGroup.allFilterGroups.map(\.rawValue)
        let promptText = """
        Return ONLY valid JSON for the exercise "\(exerciseName)" with these exact keys:
        - "muscleGroup": one string from [\(validMuscles.joined(separator: ", "))]
        - "secondaryMuscles": array of 0 to 3 strings from [\(validMuscles.joined(separator: ", "))] (do not repeat muscleGroup)
        - "kind": "cardio" for endurance/distance/time cardio, "reps" for pure bodyweight/calisthenics exercises (e.g., pull-ups, push-ups, dips, crunches), or "strength" for weighted exercises
        - "equipment": short equipment name (e.g. "Dumbbell", "Barbell", "Cable", "Machine", "Bodyweight")
        - "isUnilateral": boolean (true if performed one arm or one leg at a time, e.g., Single Arm Row, Bulgarian Split Squat, Concentration Curl; otherwise false)
        - "instructions": array of 4 concise step-by-step form instructions (without leading numbers like "1.").
        """

        let body: [String: Any] = [
            "contents": [
                [
                    "role": "user",
                    "parts": [
                        ["text": promptText]
                    ]
                ]
            ],
            "generationConfig": [
                "responseMimeType": "application/json",
                "thinkingConfig": [
                    "thinkingLevel": spec.thinkingLevel
                ]
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = requestTimeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        return request
    }

    private static func fetchSingleGeminiModel(
        exerciseName: String,
        spec: ModelSpec,
        apiKey: String
    ) async throws -> ExerciseAISuggestion {
        let request = try makeGeminiRequest(exerciseName: exerciseName, spec: spec, apiKey: apiKey)

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIError.invalidHTTPResponse(-1)
        }
        guard (200...299).contains(http.statusCode) else {
            let detail = extractAPIErrorMessage(from: data)
            throw AIError.invalidHTTPResponse(http.statusCode, detail)
        }

        guard let root = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
              let candidates = root["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.compactMap({ $0["text"] as? String }).first,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIError.emptyContent
        }

        return try parseGeminiResponseJSON(text)
    }

    private static func extractAPIErrorMessage(from data: Data) -> String? {
        guard let dict = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            return nil
        }
        if let err = dict["error"] as? [String: Any],
           let msg = err["message"] as? String,
           !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return msg.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let msg = dict["message"] as? String,
           !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return msg.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    // MARK: - Defensive JSON Parser (Unit-Tested)

    public static func parseGeminiResponseJSON(_ rawText: String) throws -> ExerciseAISuggestion {
        var cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: .newlines)
            let stripped = lines.drop(while: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") })
                .reversed()
                .drop(while: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") })
                .reversed()
            cleaned = stripped.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard let data = cleaned.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw AIError.invalidJSONPayload
        }

        let rawKind = (dict["kind"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "strength"
        let kind = ExerciseKind(rawValue: rawKind) ?? .strength

        let rawPrimary = (
            (dict["primaryMuscle"] as? String)
            ?? (dict["muscleGroup"] as? String)
        )?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Other"
        let primary = normalizeMuscle(rawPrimary) ?? (kind == .cardio ? .cardio : .other)

        let rawSecondary = dict["secondaryMuscles"] as? [String] ?? []
        var seen = Set<MuscleGroup>()
        let secondary: [MuscleGroup] = rawSecondary.compactMap { item in
            guard let m = normalizeMuscle(item), m != primary, m != .cardio else { return nil }
            guard seen.insert(m).inserted else { return nil }
            return m
        }

        let rawEquipment = (dict["equipment"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let equipment = rawEquipment.isEmpty ? (kind == .reps ? "Bodyweight" : "Barbell") : rawEquipment
        let isUnilateral = (dict["isUnilateral"] as? Bool) ?? false

        let rawInstructions = dict["instructions"] as? [String] ?? []
        let instructions = rawInstructions
            .map { stripLeadingStepPrefix($0) }
            .filter { !$0.isEmpty }

        guard !instructions.isEmpty else {
            throw AIError.invalidJSONPayload
        }

        return ExerciseAISuggestion(
            kind: kind,
            primaryMuscle: primary,
            secondaryMuscles: Array(secondary.prefix(4)),
            equipment: equipment,
            isUnilateral: isUnilateral,
            instructions: Array(instructions.prefix(6)),
            source: .geminiAI
        )
    }

    private static func normalizeMuscle(_ raw: String) -> MuscleGroup? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let exact = MuscleGroup(rawValue: trimmed) {
            return exact
        }
        if let caseInsensitive = MuscleGroup.allCases.first(where: { $0.rawValue.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return caseInsensitive
        }
        let migrated = MuscleGroup.migrated(from: trimmed)
        if migrated != .other || trimmed.caseInsensitiveCompare("Other") == .orderedSame {
            return migrated
        }
        return nil
    }

    private static func stripLeadingStepPrefix(_ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.replacingOccurrences(
            of: #"^(?:step\s*\d+[:.\-\)]\s*|\d+[:.\-\)]\s*)"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Smart Offline Fallback Analyzer (Unit-Tested)

    public static func offlineAnalyze(exerciseName: String) -> ExerciseAISuggestion {
        let n = exerciseName.lowercased()

        func matches(_ pattern: String) -> Bool {
            n.range(of: pattern, options: .regularExpression) != nil
        }

        // 1. Equipment detection
        let equipment: String = {
            if matches(#"\b(dumbbell|db)\b"#) { return "Dumbbell" }
            if matches(#"\b(barbell|bb|pendlay|landmine)\b"#) { return "Barbell" }
            if matches(#"\b(ez[\s-]?bar)\b"#) { return "EZ Bar" }
            if matches(#"\b(kettlebell|kb)\b"#) { return "Kettlebell" }
            if matches(#"\b(cable|pulley|rope|v-bar)\b"#) { return "Cable" }
            if matches(#"\bsmith\b"#) { return "Smith Machine" }
            if matches(#"\b(treadmill|elliptical|stairmaster|bike|cycling|erg|rower|rowing\s*machine)\b"#) { return "Cardio Machine" }
            if matches(#"\b(machine|pec\s*deck|hack|leg\s*press|smith)\b"#) { return "Machine" }
            if matches(#"\b(band|banded|resistance)\b"#) { return "Resistance Band" }
            if matches(#"\b(bodyweight|push[\s-]?up|pull[\s-]?up|chin[\s-]?up|plank|crunch|burpee|dip|pistol)\b"#) { return "Bodyweight" }
            return "Barbell"
        }()

        // 2. Kind detection
        let kind: ExerciseKind = {
            if matches(#"\b(run|running|jog|sprint|cycling|cycle|bike|treadmill|elliptical|stair|swim|rowing\s*machine|erg)\b"#) {
                return .cardio
            }
            if equipment == "Bodyweight" && !matches(#"\bweighted\b"#) {
                return .reps
            }
            return .strength
        }()

        // 3. Unilateral detection
        let isUnilateral = matches(#"\b(single[\s-]?arm|single[\s-]?leg|one[\s-]?arm|one[\s-]?leg|unilateral|bulgarian|split\s*squat|lunge|pistol|concentration|iso[\s-]?row|step[\s-]?up)\b"#)

        // 4. Muscle group inference
        let (primary, secondary): (MuscleGroup, [MuscleGroup]) = {
            if kind == .cardio {
                return (.cardio, [.quadriceps, .hamstrings, .calves])
            }
            if matches(#"\b(calf|calves)\b"#) {
                return (.calves, [])
            }
            if matches(#"\b(hip\s*thrust|glute\s*bridge|kickback)\b"#) {
                return (.glutes, [.hamstrings])
            }
            if matches(#"\b(rdl|romanian|leg\s*curl|hamstring|good\s*morning)\b"#) {
                return (.hamstrings, [.glutes, .lowerBack])
            }
            if matches(#"\bdeadlift\b"#) {
                return (.hamstrings, [.glutes, .lowerBack, .upperBack])
            }
            if matches(#"\b(squat|lunge|leg\s*press|leg\s*extension|split\s*squat|hack|step[\s-]?up)\b"#) {
                return (.quadriceps, [.glutes, .hamstrings])
            }
            if matches(#"\b(adductor|groin)\b"#) {
                return (.adductors, [.glutes])
            }
            if matches(#"\b(abductor|band\s*walk)\b"#) {
                return (.abductors, [.glutes])
            }
            if matches(#"\b(crunch|plank|sit[\s-]?up|leg\s*raise|knee\s*raise|ab\s*wheel|woodchop|woodchopper|russian\s*twist|hollow)\b"#) {
                return (.abs, [.lowerBack])
            }
            if matches(#"\b(back\s*extension|hyperextension)\b"#) {
                return (.lowerBack, [.glutes, .hamstrings])
            }
            if matches(#"\b(pulldown|pull[\s-]?up|chin[\s-]?up|pullover)\b"#) {
                return (.lats, [.biceps, .upperBack])
            }
            if matches(#"\b(pendlay|barbell\s*row|seated\s*row|t-bar|cable\s*row|chest[\s-]?supported)\b"#) {
                return (.upperBack, [.lats, .biceps, .rearDelts])
            }
            if matches(#"\brow\b"#) {
                return (.lats, [.upperBack, .biceps, .rearDelts])
            }
            if matches(#"\b(face\s*pull|rear\s*delt|reverse\s*fly)\b"#) {
                return (.rearDelts, [.upperBack])
            }
            if matches(#"\b(lateral\s*raise|upright\s*row)\b"#) {
                return (.middleDelts, [.upperBack, .frontDelts])
            }
            if matches(#"\b(overhead|shoulder\s*press|military|arnold|front\s*raise)\b"#) {
                return (.frontDelts, [.middleDelts, .triceps])
            }
            if matches(#"\b(shrug|neck)\b"#) {
                return (.upperBack, [.forearms])
            }
            if matches(#"\b(hammer\s*curl|wrist\s*curl|farmer)\b"#) {
                return (.forearms, [.biceps])
            }
            if matches(#"\b(curl|preacher|spider)\b"#) {
                return (.biceps, [.forearms])
            }
            if matches(#"\b(pushdown|tricep|skull\s*crusher|french\s*press|jm\s*press|kickback)\b"#) {
                return (.triceps, [.frontDelts])
            }
            if matches(#"\bdip\b"#) {
                return (.triceps, [.chest, .frontDelts])
            }
            if matches(#"\b(bench|chest|pec|fly|flye|crossover|push[\s-]?up)\b"#) {
                return (.chest, [.triceps, .frontDelts])
            }
            if matches(#"\b(clean|snatch|jerk)\b"#) {
                return (.olympic, [.quadriceps, .glutes, .upperBack])
            }
            if matches(#"\b(burpee|thruster|turkish|sled)\b"#) {
                return (.fullBody, [.quadriceps, .abs])
            }
            return (.other, [])
        }()

        let tempDef = ExerciseDefinition(
            id: "offline-preview",
            name: exerciseName,
            muscleGroup: primary,
            secondaryMuscles: secondary.isEmpty ? nil : secondary,
            equipment: equipment,
            kind: kind,
            isCustom: true,
            isUnilateral: isUnilateral ? true : nil,
            instructions: nil
        )
        let instructions = ExerciseGuides.instructions(for: tempDef)

        return ExerciseAISuggestion(
            kind: kind,
            primaryMuscle: primary,
            secondaryMuscles: secondary,
            equipment: equipment,
            isUnilateral: isUnilateral,
            instructions: instructions,
            source: .offlineSmartFill
        )
    }
}
