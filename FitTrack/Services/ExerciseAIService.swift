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
    public var stressTags: [BiomechanicalStress]?

    public init(
        kind: ExerciseKind,
        primaryMuscle: MuscleGroup,
        secondaryMuscles: [MuscleGroup],
        equipment: String,
        isUnilateral: Bool,
        instructions: [String],
        source: Source,
        fallbackReason: String? = nil,
        stressTags: [BiomechanicalStress]? = nil
    ) {
        self.kind = kind
        self.primaryMuscle = primaryMuscle
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.isUnilateral = isUnilateral
        self.instructions = instructions
        self.source = source
        self.fallbackReason = fallbackReason
        self.stressTags = stressTags
    }
}

public enum ExerciseAIService {
    public struct ModelSpec: Codable, Sendable, Equatable {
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
                return L10n.string("Invalid AI endpoint.")
            case .invalidHTTPResponse(let code, let detail):
                if let detail, !detail.isEmpty {
                    return detail
                }
                return L10n.format("AI service returned HTTP %lld.", code)
            case .emptyContent:
                return L10n.string("AI service returned an empty response.")
            case .invalidJSONPayload:
                return L10n.string("Could not parse exercise details from AI response.")
            }
        }
    }

    public static let defaultPrimaryModels: [ModelSpec] = [
        ModelSpec(model: "gemini-3.5-flash-lite", thinkingLevel: "MINIMAL"),
        ModelSpec(model: "gemini-3.1-flash-lite", thinkingLevel: "MINIMAL"),
    ]

    public static let defaultBackupModels: [ModelSpec] = [
        ModelSpec(model: "gemini-3.6-flash", thinkingLevel: "MINIMAL"),
        ModelSpec(model: "gemini-3.8-flash", thinkingLevel: "LOW"),
    ]

    public static var primaryModels: [ModelSpec] {
        guard let ota = ContentBundleStore.shared.aiCoachConfig?.primaryModels, !ota.isEmpty else {
            return defaultPrimaryModels
        }
        return ota
    }

    public static var backupModels: [ModelSpec] {
        guard let ota = ContentBundleStore.shared.aiCoachConfig?.backupModels, !ota.isEmpty else {
            return defaultBackupModels
        }
        return ota
    }

    public static var hedgeDelaySeconds: TimeInterval {
        ContentBundleStore.shared.aiCoachConfig?.hedgeDelaySeconds ?? 3.5
    }

    public static var requestTimeoutSeconds: TimeInterval {
        ContentBundleStore.shared.aiCoachConfig?.requestTimeoutSeconds ?? 35
    }

    public static var overallSuggestDeadlineSeconds: TimeInterval {
        ContentBundleStore.shared.aiCoachConfig?.overallSuggestDeadlineSeconds ?? 25
    }

    private actor CacheStore {
        private let key = "fittrack_ai_exercise_cache_v4"
        private let legacyKeys = ["fittrack_ai_exercise_cache_v3", "fittrack_ai_exercise_cache_v2"]
        private let maxEntries = 100

        func clear() {
            UserDefaults.standard.removeObject(forKey: key)
            for old in legacyKeys {
                UserDefaults.standard.removeObject(forKey: old)
            }
        }

        func get(_ cacheKey: String) -> ExerciseAISuggestion? {
            guard let data = UserDefaults.standard.data(forKey: key),
                  let cache = try? JSONDecoder().decode([String: ExerciseAISuggestion].self, from: data) else {
                return nil
            }
            return cache[cacheKey]
        }

        func set(_ suggestion: ExerciseAISuggestion, for cacheKey: String) {
            for old in legacyKeys {
                UserDefaults.standard.removeObject(forKey: old)
            }
            var cache: [String: ExerciseAISuggestion] = [:]
            if let data = UserDefaults.standard.data(forKey: key),
               let existing = try? JSONDecoder().decode([String: ExerciseAISuggestion].self, from: data) {
                cache = existing
            }
            if cache.count >= maxEntries && cache[cacheKey] == nil {
                cache.removeAll()
            }
            cache[cacheKey] = suggestion
            if let encoded = try? JSONEncoder().encode(cache) {
                UserDefaults.standard.set(encoded, forKey: key)
            }
        }
    }

    private static let cacheStore = CacheStore()

    private static let urlSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = requestTimeoutSeconds
        config.timeoutIntervalForResource = requestTimeoutSeconds + 10
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    private static func isCancellationError(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled
    }

    public static func clearCache() {
        Task { await cacheStore.clear() }
    }

    private static func cacheKey(for exerciseName: String, languageCode: String) -> String {
        "\(languageCode)|\(exerciseName.lowercased())"
    }

    public static func friendlyErrorMessage(for error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return L10n.string("No internet connection")
            case .timedOut:
                return L10n.string("AI request timed out")
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return L10n.string("AI server unreachable")
            default:
                return urlError.localizedDescription
            }
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed:
                return L10n.string("No internet connection")
            case NSURLErrorTimedOut:
                return L10n.string("AI request timed out")
            case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed:
                return L10n.string("AI server unreachable")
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

    public static func suggest(
        for exerciseName: String,
        languageCode: String = AppLocalization.effectiveLanguageCode(),
        onDiagnostic: (@Sendable (String) -> Void)? = nil
    ) async -> ExerciseAISuggestion {
        let trimmed = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return offlineAnalyze(exerciseName: L10n.string("Custom Exercise"), languageCode: languageCode)
        }

        let key = cacheKey(for: trimmed, languageCode: languageCode)
        if let cached = await cacheStore.get(key) {
            if !(cached.primaryMuscle == .other && !cached.secondaryMuscles.isEmpty) {
                return cached
            }
        }

        let startClock = ContinuousClock.now
        var lastError: Error?

        if let proxyURL = resolvedProxyURL() {
            do {
                let suggestion = try await fetchFromProxy(
                    exerciseName: trimmed,
                    url: proxyURL,
                    languageCode: languageCode,
                    onDiagnostic: onDiagnostic
                )
                if !(suggestion.primaryMuscle == .other && !suggestion.secondaryMuscles.isEmpty) {
                    await cacheStore.set(suggestion, for: key)
                }
                return suggestion
            } catch {
                if isCancellationError(error) {
                    var cancelledFallback = offlineAnalyze(exerciseName: trimmed, languageCode: languageCode)
                    cancelledFallback.fallbackReason = friendlyErrorMessage(for: error)
                    return cancelledFallback
                }
                lastError = error
            }
        }

        let elapsed = ContinuousClock.now - startClock
        if let apiKey = bundledAPIKey(),
           !Task.isCancelled,
           elapsed < .seconds(overallSuggestDeadlineSeconds) {
            do {
                let suggestion = try await raceGeminiModels(
                    exerciseName: trimmed,
                    apiKey: apiKey,
                    languageCode: languageCode,
                    onDiagnostic: onDiagnostic
                )
                if !(suggestion.primaryMuscle == .other && !suggestion.secondaryMuscles.isEmpty) {
                    await cacheStore.set(suggestion, for: key)
                }
                return suggestion
            } catch {
                lastError = error
            }
        }

        var fallback = offlineAnalyze(exerciseName: trimmed, languageCode: languageCode)
        if let lastError {
            fallback.fallbackReason = friendlyErrorMessage(for: lastError)
        }
        return fallback
    }

    // MARK: - Proxy Client

    public static func makeProxyRequest(
        exerciseName: String,
        url: URL,
        languageCode: String = AppLocalization.effectiveLanguageCode()
    ) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = requestTimeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["exerciseName": exerciseName, "language": languageCode],
            options: []
        )
        return request
    }

    private static func fetchFromProxy(
        exerciseName: String,
        url: URL,
        languageCode: String,
        onDiagnostic: (@Sendable (String) -> Void)? = nil
    ) async throws -> ExerciseAISuggestion {
        let request = try makeProxyRequest(exerciseName: exerciseName, url: url, languageCode: languageCode)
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

        return try parseGeminiResponseJSON(text, exerciseName: exerciseName, onDiagnostic: onDiagnostic)
    }

    // MARK: - Gemini 3 Staggered Parallel Race (simplefittrack parity)

    private enum RaceEvent: Sendable {
        case suggestion(ExerciseAISuggestion)
        case primaryFailed(String)
        case backupFailed(String)
        case hedgeTick
        case cancelled
    }

    private static func raceGeminiModels(
        exerciseName: String,
        apiKey: String,
        languageCode: String,
        onDiagnostic: (@Sendable (String) -> Void)? = nil
    ) async throws -> ExerciseAISuggestion {
        try Task.checkCancellation()
        return try await withThrowingTaskGroup(of: RaceEvent.self) { group in
            for spec in primaryModels {
                group.addTask {
                    do {
                        let result = try await fetchSingleGeminiModel(
                            exerciseName: exerciseName,
                            spec: spec,
                            apiKey: apiKey,
                            languageCode: languageCode,
                            onDiagnostic: onDiagnostic
                        )
                        return .suggestion(result)
                    } catch {
                        if isCancellationError(error) {
                            return .cancelled
                        }
                        return .primaryFailed(friendlyErrorMessage(for: error))
                    }
                }
            }

            group.addTask {
                do {
                    try await Task.sleep(for: .seconds(hedgeDelaySeconds))
                    return .hedgeTick
                } catch {
                    return .cancelled
                }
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
                                apiKey: apiKey,
                                languageCode: languageCode,
                                onDiagnostic: onDiagnostic
                            )
                            return .suggestion(result)
                        } catch {
                            if isCancellationError(error) {
                                return .cancelled
                            }
                            return .backupFailed(friendlyErrorMessage(for: error))
                        }
                    }
                }
            }

            while let event = try await group.next() {
                if Task.isCancelled {
                    group.cancelAll()
                    throw CancellationError()
                }
                switch event {
                case .suggestion(let suggestion):
                    group.cancelAll()
                    return suggestion
                case .primaryFailed(let msg):
                    primaryFailures += 1
                    lastErrorMessage = msg
                    if !hedgeStarted && primaryFailures >= primaryModels.count && !Task.isCancelled {
                        hedgeStarted = true
                        launchBackups(&group)
                    }
                case .hedgeTick:
                    if !hedgeStarted && !Task.isCancelled {
                        hedgeStarted = true
                        launchBackups(&group)
                    }
                case .backupFailed(let msg):
                    backupFailures += 1
                    lastErrorMessage = msg
                case .cancelled:
                    if Task.isCancelled {
                        group.cancelAll()
                        throw CancellationError()
                    }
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
        apiKey: String,
        languageCode: String = AppLocalization.effectiveLanguageCode()
    ) throws -> URLRequest {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(spec.model):generateContent") else {
            throw AIError.invalidEndpoint
        }

        let validMuscles = MuscleGroup.allFilterGroups.map(\.rawValue)
        let validStressTags = BiomechanicalStress.allCases.map(\.rawValue)
        let instructionLanguageLine = languageCode == "vi"
            ? #"- "instructions": array of 4 concise step-by-step form instructions written in natural Vietnamese for gym-goers (without leading numbers like "1." or "Bước 1:")."#
            : #"- "instructions": array of 4 concise step-by-step form instructions written in English (without leading numbers like "1."). "#
        let promptText = """
        Return ONLY valid JSON for the exercise "\(exerciseName)" (the exercise name may be in English or Vietnamese) with these exact keys:
        - "muscleGroup": one canonical English string from [\(validMuscles.joined(separator: ", "))]
        - "secondaryMuscles": array of 0 to 3 canonical English strings from [\(validMuscles.joined(separator: ", "))] (do not repeat muscleGroup)
        - "kind": "cardio" for endurance/distance/time cardio, "reps" for pure bodyweight/calisthenics exercises (e.g., pull-ups, push-ups, dips, crunches, chống đẩy, kéo xà), or "strength" for weighted exercises
        - "equipment": short canonical English equipment name (e.g. "Dumbbell", "Barbell", "Cable", "Machine", "Bodyweight")
        - "isUnilateral": boolean (true if performed one arm or one leg at a time, e.g., Single Arm Row, Bulgarian Split Squat, Concentration Curl, một tay, một chân; otherwise false)
        - "stressTags": array of 0 or more canonical strings from [\(validStressTags.joined(separator: ", "))] representing significant joint or spine stresses for injury screening (use [] if low joint stress)
        \(instructionLanguageLine)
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
        apiKey: String,
        languageCode: String,
        onDiagnostic: (@Sendable (String) -> Void)? = nil
    ) async throws -> ExerciseAISuggestion {
        let request = try makeGeminiRequest(
            exerciseName: exerciseName,
            spec: spec,
            apiKey: apiKey,
            languageCode: languageCode
        )

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIError.invalidHTTPResponse(-1)
        }
        guard (200...299).contains(http.statusCode) else {
            let detail = extractAPIErrorMessage(from: data)
            throw AIError.invalidHTTPResponse(http.statusCode, detail)
        }

        let text = try extractGeminiCandidateText(from: data)
        return try parseGeminiResponseJSON(text, exerciseName: exerciseName, onDiagnostic: onDiagnostic)
    }

    public static func extractGeminiCandidateText(from data: Data) throws -> String {
        guard let root = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
              let candidates = root["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.first(where: { part in
                  (part["thought"] as? Bool) != true
                      && (part["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
              })?["text"] as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIError.emptyContent
        }
        return text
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

    public static func parseGeminiResponseJSON(
        _ rawText: String,
        exerciseName: String? = nil,
        onDiagnostic: (@Sendable (String) -> Void)? = nil
    ) throws -> ExerciseAISuggestion {
        var cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: .newlines)
            let stripped = lines.drop(while: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") })
                .reversed()
                .drop(while: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") })
                .reversed()
            cleaned = stripped.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let startBrace = cleaned.firstIndex(of: "{"),
           let endBrace = cleaned.lastIndex(of: "}"),
           startBrace <= endBrace {
            cleaned = String(cleaned[startBrace...endBrace])
        }

        guard let data = cleaned.data(using: .utf8),
              let rootDict = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw AIError.invalidJSONPayload
        }

        // Unwrap raw Gemini candidates envelope if a proxy forwarded it directly
        if rootDict["candidates"] != nil,
           let extracted = try? extractGeminiCandidateText(from: data) {
            return try parseGeminiResponseJSON(extracted, exerciseName: exerciseName, onDiagnostic: onDiagnostic)
        }

        let dict = unwrapResponseDictionary(rootDict)
        let lowerMap = Dictionary(
            dict.map { ($0.key.lowercased(), $0.value) },
            uniquingKeysWith: { first, _ in first }
        )

        let rawKind = (lowerMap["kind"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "strength"
        let kind = ExerciseKind(rawValue: rawKind) ?? .strength

        let primary = extractPrimaryMuscle(
            from: dict,
            lowerMap: lowerMap,
            kind: kind,
            exerciseName: exerciseName,
            onDiagnostic: onDiagnostic
        )

        let rawSecondary = (
            (lowerMap["secondarymuscles"] as? [Any])
            ?? (lowerMap["secondary_muscles"] as? [Any])
            ?? (lowerMap["secondary"] as? [Any])
        )?.compactMap { extractMuscleString(from: $0) } ?? []
        var seen = Set<MuscleGroup>()
        let secondary: [MuscleGroup] = rawSecondary.compactMap { item in
            guard let m = normalizeMuscle(item), m != primary, m != .cardio else { return nil }
            guard seen.insert(m).inserted else { return nil }
            return m
        }

        let rawEquipment = (lowerMap["equipment"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let equipment = rawEquipment.isEmpty ? (kind == .reps ? "Bodyweight" : "Barbell") : rawEquipment
        let isUnilateral = (lowerMap["isunilateral"] as? Bool) ?? (lowerMap["is_unilateral"] as? Bool) ?? false

        let rawInstructions = (
            (lowerMap["instructions"] as? [Any])
            ?? (lowerMap["steps"] as? [Any])
        )?.compactMap { $0 as? String } ?? []
        let instructions = rawInstructions
            .map { stripLeadingStepPrefix($0) }
            .filter { !$0.isEmpty }

        guard !instructions.isEmpty else {
            throw AIError.invalidJSONPayload
        }

        let resolvedStressTags: [BiomechanicalStress]? = {
            let rawTagArray = (lowerMap["stresstags"] as? [Any]) ?? (lowerMap["stress_tags"] as? [Any])
            if let rawTagArray {
                let valid = Set(
                    rawTagArray
                        .compactMap { $0 as? String }
                        .compactMap { BiomechanicalStress(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
                )
                return BiomechanicalStress.allCases.filter { valid.contains($0) }
            }
            if let name = exerciseName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                let tempDef = ExerciseDefinition(
                    id: "ai-stress-preview",
                    name: name,
                    muscleGroup: primary,
                    secondaryMuscles: secondary.isEmpty ? nil : secondary,
                    equipment: equipment,
                    kind: kind,
                    isCustom: true,
                    isUnilateral: isUnilateral ? true : nil
                )
                let inferred = InjurySafetyEngine.inferredStressTags(for: tempDef)
                return BiomechanicalStress.allCases.filter { inferred.contains($0) }
            }
            return nil
        }()

        return ExerciseAISuggestion(
            kind: kind,
            primaryMuscle: primary,
            secondaryMuscles: Array(secondary.prefix(4)),
            equipment: equipment,
            isUnilateral: isUnilateral,
            instructions: Array(instructions.prefix(6)),
            source: .geminiAI,
            stressTags: resolvedStressTags
        )
    }

    private static func unwrapResponseDictionary(_ root: [String: Any]) -> [String: Any] {
        let hasInstructions = root.keys.contains {
            let lower = $0.lowercased()
            return lower == "instructions" || lower == "steps"
        }
        if hasInstructions {
            return root
        }
        for wrapperKey in ["data", "result", "exercise", "suggestion"] {
            if let nested = root[wrapperKey] as? [String: Any] {
                return nested
            }
            if let nested = root.first(where: { $0.key.lowercased() == wrapperKey })?.value as? [String: Any] {
                return nested
            }
        }
        return root
    }

    private static func extractMuscleString(from value: Any) -> String? {
        if let str = value as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let dict = value as? [String: Any] {
            for k in ["name", "value", "muscle", "rawValue", "muscleGroup", "primaryMuscle"] {
                if let str = dict[k] as? String {
                    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { return trimmed }
                }
            }
        }
        return nil
    }

    private static func extractMuscle(from value: Any) -> MuscleGroup? {
        if let str = value as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return normalizeMuscle(trimmed)
        }
        if let arr = value as? [Any] {
            var sawOther = false
            for item in arr {
                guard let m = extractMuscle(from: item) else { continue }
                if m != .other { return m }
                sawOther = true
            }
            return sawOther ? .other : nil
        }
        if let dict = value as? [String: Any] {
            let nestedLower = Dictionary(
                dict.map { ($0.key.lowercased(), $0.value) },
                uniquingKeysWith: { first, _ in first }
            )
            for k in ["name", "value", "muscle", "rawvalue", "musclegroup", "primarymuscle"] {
                if let nestedVal = nestedLower[k], let m = extractMuscle(from: nestedVal) {
                    if m != .other { return m }
                }
            }
        }
        return nil
    }

    private static func extractPrimaryMuscle(
        from dict: [String: Any],
        lowerMap: [String: Any],
        kind: ExerciseKind,
        exerciseName: String?,
        onDiagnostic: (@Sendable (String) -> Void)?
    ) -> MuscleGroup {
        let prioritizedKeys = [
            "primarymuscle", "musclegroup", "primarymusclegroup",
            "primary_muscle", "muscle_group", "primary_muscle_group",
            "targetmuscle", "target_muscle", "mainmuscle", "main_muscle",
            "muscle", "primary", "bodypart", "body_part",
            "primarymuscles", "primary_muscles", "musclegroups", "muscle_groups",
        ]

        var sawExplicitOther = false
        for key in prioritizedKeys {
            guard let val = lowerMap[key], let parsed = extractMuscle(from: val) else { continue }
            if parsed != .other {
                return parsed
            }
            sawExplicitOther = true
        }

        // Unknown-key scan excluding metadata & secondary fields
        let ignoredKeys: Set<String> = [
            "secondarymuscles", "secondary_muscles", "secondary",
            "instructions", "steps", "equipment", "kind", "type",
            "isunilateral", "is_unilateral", "unilateral",
            "stresstags", "stress_tags",
            "name", "exercisename", "exercise_name", "title",
            "language", "lang", "model", "source", "error", "message", "fallbackreason",
        ]
        for (rawKey, val) in dict {
            let lowerKey = rawKey.lowercased()
            if ignoredKeys.contains(lowerKey) || prioritizedKeys.contains(lowerKey) {
                continue
            }
            if let parsed = extractMuscle(from: val), parsed != .other {
                return parsed
            }
        }

        if kind == .cardio {
            return .cardio
        }

        // Smart name-based fallback if upstream payload omitted or failed primary muscle
        if let name = exerciseName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            if let matched = matchBuiltInExercise(named: name), matched.muscleGroup != .other {
                return matched.muscleGroup
            }
            let inferred = offlineAnalyze(exerciseName: name)
            if inferred.primaryMuscle != .other {
                return inferred.primaryMuscle
            }
        }

        _ = sawExplicitOther
        let keyList = dict.keys.sorted().joined(separator: ",")
        onDiagnostic?("AI autofill resolved primaryMuscle=Other; keys=\(keyList)")
        return .other
    }

    private static func matchBuiltInExercise(named rawName: String) -> ExerciseDefinition? {
        let folded = ExerciseLocalization.foldForSearch(rawName)
        guard !folded.isEmpty else { return nil }
        let normalizedQuery = folded
            .replacingOccurrences(of: #"[\-_/,:]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        for ex in SeedData.defaultExercises {
            let exNameFolded = ExerciseLocalization.foldForSearch(ex.name)
                .replacingOccurrences(of: #"[\-_/,:]+"#, with: " ", options: .regularExpression)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if exNameFolded == normalizedQuery {
                return ex
            }
            if let viName = ExerciseLocalization.vietnameseNamesByID[ex.id] {
                let viFolded = ExerciseLocalization.foldForSearch(viName)
                    .replacingOccurrences(of: #"[\-_/,:]+"#, with: " ", options: .regularExpression)
                    .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if viFolded == normalizedQuery {
                    return ex
                }
            }
            if let aliases = ExerciseLocalization.searchAliasesByID[ex.id] {
                for alias in aliases {
                    let aliasFolded = ExerciseLocalization.foldForSearch(alias)
                        .replacingOccurrences(of: #"[\-_/,:]+"#, with: " ", options: .regularExpression)
                        .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if aliasFolded == normalizedQuery {
                        return ex
                    }
                }
            }
        }
        return nil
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
        let lowered = trimmed.lowercased()
        let legacyMap: [String: MuscleGroup] = [
            "back": .lats,
            "legs": .quadriceps,
            "shoulders": .middleDelts,
            "arms": .biceps,
            "core": .abs,
        ]
        if let legacy = legacyMap[lowered] {
            return legacy
        }

        let baseFolded = ExerciseLocalization.foldForSearch(trimmed)
            .replacingOccurrences(of: #"[\-_]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let withoutCoPrefix = baseFolded.hasPrefix("co ")
            ? String(baseFolded.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            : baseFolded

        let synonymMap: [String: MuscleGroup] = [
            // English exact / anatomical synonyms
            "chest": .chest, "pec": .chest, "pecs": .chest, "pectoral": .chest,
            "pectorals": .chest, "pectoralis": .chest, "pectoralis major": .chest,
            "upper chest": .chest, "lower chest": .chest, "inner chest": .chest, "chest muscles": .chest,
            "front delts": .frontDelts, "front delt": .frontDelts, "front deltoid": .frontDelts, "front deltoids": .frontDelts,
            "anterior delt": .frontDelts, "anterior delts": .frontDelts, "anterior deltoid": .frontDelts, "anterior deltoids": .frontDelts,
            "front shoulder": .frontDelts, "anterior shoulder": .frontDelts,
            "middle delts": .middleDelts, "middle delt": .middleDelts, "side delt": .middleDelts, "side delts": .middleDelts,
            "lateral delt": .middleDelts, "lateral delts": .middleDelts, "lateral deltoid": .middleDelts, "lateral deltoids": .middleDelts,
            "medial delt": .middleDelts, "medial deltoid": .middleDelts, "side shoulder": .middleDelts,
            "shoulder": .middleDelts, "shoulders": .middleDelts, "delt": .middleDelts, "delts": .middleDelts,
            "deltoid": .middleDelts, "deltoids": .middleDelts,
            "rear delts": .rearDelts, "rear delt": .rearDelts, "rear deltoid": .rearDelts, "rear deltoids": .rearDelts,
            "posterior delt": .rearDelts, "posterior delts": .rearDelts, "posterior deltoid": .rearDelts, "posterior deltoids": .rearDelts,
            "rear shoulder": .rearDelts,
            "bicep": .biceps, "biceps": .biceps, "biceps brachii": .biceps, "brachialis": .biceps,
            "tricep": .triceps, "triceps": .triceps, "triceps brachii": .triceps,
            "forearm": .forearms, "forearms": .forearms, "brachioradialis": .forearms, "grip": .forearms,
            "wrist flexors": .forearms, "wrist extensors": .forearms,
            "lat": .lats, "lats": .lats, "latissimus": .lats, "latissimus dorsi": .lats, "wings": .lats,
            "upper back": .upperBack, "mid back": .upperBack, "middle back": .upperBack,
            "rhomboid": .upperBack, "rhomboids": .upperBack, "trap": .upperBack, "traps": .upperBack,
            "trapezius": .upperBack, "upper traps": .upperBack, "middle traps": .upperBack,
            "lower back": .lowerBack, "low back": .lowerBack, "erector spinae": .lowerBack,
            "erectors": .lowerBack, "lumbar": .lowerBack, "spinal erectors": .lowerBack,
            "neck": .neck, "cervical": .neck, "sternocleidomastoid": .neck,
            "ab": .abs, "abs": .abs, "abdominal": .abs, "abdominals": .abs, "rectus abdominis": .abs,
            "oblique": .abs, "obliques": .abs, "transverse abdominis": .abs, "midsection": .abs, "core": .abs,
            "glute": .glutes, "glutes": .glutes, "gluteus": .glutes, "gluteus maximus": .glutes,
            "gluteus medius": .glutes, "butt": .glutes, "buttocks": .glutes, "hip extensors": .glutes,
            "hamstring": .hamstrings, "hamstrings": .hamstrings, "posterior thigh": .hamstrings, "biceps femoris": .hamstrings,
            "quad": .quadriceps, "quads": .quadriceps, "quadricep": .quadriceps, "quadriceps": .quadriceps,
            "thigh": .quadriceps, "thighs": .quadriceps, "front thigh": .quadriceps,
            "abductor": .abductors, "abductors": .abductors, "hip abductor": .abductors, "hip abductors": .abductors, "outer thigh": .abductors,
            "adductor": .adductors, "adductors": .adductors, "hip adductor": .adductors, "hip adductors": .adductors, "inner thigh": .adductors, "groin": .adductors,
            "calf": .calves, "calves": .calves, "gastrocnemius": .calves, "soleus": .calves,
            "olympic": .olympic, "olympic lifting": .olympic, "olympic lift": .olympic, "olympic lifts": .olympic,
            "full body": .fullBody, "total body": .fullBody, "whole body": .fullBody,
            "cardio": .cardio, "cardiovascular": .cardio, "aerobic": .cardio, "conditioning": .cardio, "endurance": .cardio, "hiit": .cardio,
            "other": .other,
            // Vietnamese synonyms
            "nguc": .chest, "nguc tren": .chest, "nguc duoi": .chest,
            "vai truoc": .frontDelts,
            "vai giua": .middleDelts, "vai ngang": .middleDelts, "vai": .middleDelts,
            "vai sau": .rearDelts,
            "tay truoc": .biceps, "bap tay truoc": .biceps, "tay": .biceps,
            "tay sau": .triceps, "bap tay sau": .triceps,
            "cang tay": .forearms,
            "xo": .lats, "lung": .lats,
            "lung tren": .upperBack, "lung giua": .upperBack, "cau vai": .upperBack,
            "lung duoi": .lowerBack,
            "co": .neck,
            "bung": .abs, "bung duoi": .abs, "co loi": .abs, "loi": .abs, "lien suon": .abs,
            "mong": .glutes,
            "dui sau": .hamstrings,
            "dui truoc": .quadriceps, "dui": .quadriceps, "chan": .quadriceps,
            "dui ngoai": .abductors,
            "dui trong": .adductors,
            "bap chan": .calves,
            "cu ta olympic": .olympic,
            "toan than": .fullBody,
            "khac": .other,
        ]

        if let mapped = synonymMap[baseFolded] {
            return mapped
        }
        if let mapped = synonymMap[withoutCoPrefix] {
            return mapped
        }

        // Segment fallback for decorated strings like "Chest (Pectoralis Major)" or "Upper back / Traps"
        if trimmed.range(of: #"[()/,:]|\s-\s"#, options: .regularExpression) != nil {
            let parts = trimmed
                .replacingOccurrences(of: #"\s-\s"#, with: "/", options: .regularExpression)
                .components(separatedBy: CharacterSet(charactersIn: "()/,:") )
            var sawOther = false
            for part in parts {
                let candidate = part.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !candidate.isEmpty, candidate != trimmed else { continue }
                if let m = normalizeMuscle(candidate) {
                    if m != .other { return m }
                    sawOther = true
                }
            }
            if sawOther { return .other }
        }

        return nil
    }

    private static func stripLeadingStepPrefix(_ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.replacingOccurrences(
            of: #"^(?:(?:step|bước|buoc)\s*\d+[:.\-\)]\s*|\d+[:.\-\)]\s*)"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Smart Offline Fallback Analyzer (Unit-Tested)

    public static func offlineAnalyze(
        exerciseName: String,
        languageCode: String = AppLocalization.effectiveLanguageCode()
    ) -> ExerciseAISuggestion {
        if let matched = matchBuiltInExercise(named: exerciseName) {
            let instructions = ExerciseGuides.instructions(for: matched, languageCode: languageCode)
            let equipment = matched.equipment == "Rowing Machine" ? "Cardio Machine" : matched.equipment
            let matchedTags = InjurySafetyEngine.stressTags(for: matched)
            return ExerciseAISuggestion(
                kind: matched.kind,
                primaryMuscle: matched.muscleGroup,
                secondaryMuscles: matched.secondaryMuscles ?? [],
                equipment: equipment,
                isUnilateral: matched.isUnilateral ?? false,
                instructions: instructions,
                source: .offlineSmartFill,
                stressTags: BiomechanicalStress.allCases.filter { matchedTags.contains($0) }
            )
        }

        let n = ExerciseLocalization.foldForSearch(exerciseName)

        func matches(_ pattern: String) -> Bool {
            n.range(of: pattern, options: .regularExpression) != nil
        }

        // 1. Equipment detection (English + Vietnamese keywords)
        let equipment: String = {
            if matches(#"\b(dumbbell|db|ta\s*don)\b"#) { return "Dumbbell" }
            if matches(#"\b(barbell|bb|pendlay|landmine|don\s*ta|thanh\s*don)\b"#) { return "Barbell" }
            if matches(#"\b(ez[\s-]?bar|thanh\s*ez)\b"#) { return "EZ Bar" }
            if matches(#"\b(kettlebell|kb|ta\s*am)\b"#) { return "Kettlebell" }
            if matches(#"\b(cable|pulley|rope|v-bar|day\s*cap|cap)\b"#) { return "Cable" }
            if matches(#"\b(smith|may\s*smith)\b"#) { return "Smith Machine" }
            if matches(#"\b(treadmill|elliptical|stairmaster|bike|cycling|erg|rower|rowing\s*machine|may\s*chay|xe\s*dap)\b"#) { return "Cardio Machine" }
            if matches(#"\b(machine|pec\s*deck|hack|leg\s*press|may\s*tap|may)\b"#) { return "Machine" }
            if matches(#"\b(band|banded|resistance|day\s*khang\s*luc)\b"#) { return "Resistance Band" }
            if matches(#"\b(bodyweight|push[\s-]?up|pull[\s-]?up|chin[\s-]?up|plank|crunch|burpee|dip|pistol|chong\s*day|hit\s*dat|keo\s*xa|hit\s*xa|xa\s*kep|gap\s*bung)\b"#) { return "Bodyweight" }
            return "Barbell"
        }()

        // 2. Kind detection (English + Vietnamese keywords)
        let kind: ExerciseKind = {
            if matches(#"\b(run|running|jog|sprint|cycling|cycle|bike|treadmill|elliptical|stair|swim|rowing\s*machine|erg|chay\s*bo|dap\s*xe|di\s*bo|boi)\b"#) {
                return .cardio
            }
            if equipment == "Bodyweight" && !matches(#"\b(weighted|deo\s*ta)\b"#) {
                return .reps
            }
            return .strength
        }()

        // 3. Unilateral detection (English + Vietnamese keywords)
        let isUnilateral = matches(#"\b(single[\s-]?arm|single[\s-]?leg|one[\s-]?arm|one[\s-]?leg|unilateral|bulgarian|split\s*squat|lunge|pistol|concentration|iso[\s-]?row|step[\s-]?up|mot\s*tay|mot\s*chan|1\s*tay|1\s*chan|tung\s*tay|tung\s*chan)\b"#)

        // 4. Muscle group inference (specific rules before broad rules)
        let (primary, secondary): (MuscleGroup, [MuscleGroup]) = {
            if kind == .cardio {
                return (.cardio, [.quadriceps, .hamstrings, .calves])
            }
            if matches(#"\b(calf|calves|bap\s*chan|nhon\s*chan)\b"#) {
                return (.calves, [])
            }
            if matches(#"\b(pushdown|tricep|skull[\s-]?crusher|french\s*press|jm\s*press|tricep\s*kickback|overhead\s*(tricep|extension)|tay\s*sau)\b"#) {
                return (.triceps, [.frontDelts])
            }
            if matches(#"\b(reverse\s*pec\s*deck|face\s*pull|rear\s*delt|reverse\s*fly|vai\s*sau)\b"#) {
                return (.rearDelts, [.upperBack])
            }
            if matches(#"\b(rdl|romanian|leg\s*curl|hamstring\s*curl|nordic\s*curl|glute\s*ham|hamstring|good\s*morning|kettlebell\s*swing|pull[\s-]?through|dui\s*sau|moc\s*dui)\b"#) {
                return (.hamstrings, [.glutes, .lowerBack])
            }
            if matches(#"\b(hip\s*thrust|glute\s*bridge|kickback|day\s*hong|mong)\b"#) {
                return (.glutes, [.hamstrings])
            }
            if matches(#"\bdeadlift\b"#) {
                return (.hamstrings, [.glutes, .lowerBack, .upperBack])
            }
            if matches(#"\b(squat|lunge|leg\s*press|leg\s*extension|split\s*squat|hack|step[\s-]?up|dui\s*truoc|dap\s*dui|da\s*dui|nhun\s*chan)\b"#) {
                return (.quadriceps, [.glutes, .hamstrings])
            }
            if matches(#"\b(adductor|adduction|groin|dui\s*trong)\b"#) {
                return (.adductors, [.glutes])
            }
            if matches(#"\b(abductor|abduction|band\s*walk|dui\s*ngoai)\b"#) {
                return (.abductors, [.glutes])
            }
            if matches(#"\b(crunch|plank|sit[\s-]?up|leg\s*raise|knee\s*raise|ab\s*wheel|woodchop|woodchopper|russian\s*twist|hollow|pallof|dead[\s-]?bug|gap\s*bung|bung)\b"#) {
                return (.abs, [.lowerBack])
            }
            if matches(#"\b(back\s*extension|hyperextension|lung\s*duoi)\b"#) {
                return (.lowerBack, [.glutes, .hamstrings])
            }
            if matches(#"\b(pulldown|pull[\s-]?up|chin[\s-]?up|pullover|keo\s*xo|keo\s*xa|hit\s*xa|xo)\b"#) {
                return (.lats, [.biceps, .upperBack])
            }
            if matches(#"\b(pendlay|barbell\s*row|seated\s*row|t[\s-]?bar|cable\s*row|chest[\s-]?supported|lung\s*tren)\b"#) {
                return (.upperBack, [.lats, .biceps, .rearDelts])
            }
            if matches(#"\b(row|keo\s*lung|cheo\s*ta)\b"#) {
                return (.lats, [.upperBack, .biceps, .rearDelts])
            }
            if matches(#"\b(lateral\s*raise|upright\s*row|vai\s*giua|vai\s*ngang|bay\s*vai)\b"#) {
                return (.middleDelts, [.upperBack, .frontDelts])
            }
            if matches(#"\b(overhead|shoulder\s*press|military|arnold|front\s*raise|day\s*vai|vai\s*truoc|vai)\b"#) {
                return (.frontDelts, [.middleDelts, .triceps])
            }
            if matches(#"\b(shrug|neck|cau\s*vai)\b"#) {
                return (.upperBack, [.forearms])
            }
            if matches(#"\b(hammer\s*curl|wrist\s*curl|farmer|cang\s*tay)\b"#) {
                return (.forearms, [.biceps])
            }
            if matches(#"\b(curl|preacher|spider|tay\s*truoc|cuon\s*tay)\b"#) {
                return (.biceps, [.forearms])
            }
            if matches(#"\b(dip|xa\s*kep)\b"#) {
                return (.triceps, [.chest, .frontDelts])
            }
            if matches(#"\b(bench|incline\s*press|chest|pec|fly|flye|crossover|push[\s-]?up|nguc|day\s*nguc|ep\s*nguc|banh\s*nguc|chong\s*day|hit\s*dat)\b"#) {
                return (.chest, [.triceps, .frontDelts])
            }
            if matches(#"\b(clean|snatch|jerk)\b"#) {
                return (.olympic, [.quadriceps, .glutes, .upperBack])
            }
            if matches(#"\b(burpee|thruster|turkish|sled|toan\s*than)\b"#) {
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
        let instructions = ExerciseGuides.instructions(for: tempDef, languageCode: languageCode)
        let inferredTags = InjurySafetyEngine.inferredStressTags(for: tempDef)

        return ExerciseAISuggestion(
            kind: kind,
            primaryMuscle: primary,
            secondaryMuscles: secondary,
            equipment: equipment,
            isUnilateral: isUnilateral,
            instructions: instructions,
            source: .offlineSmartFill,
            stressTags: BiomechanicalStress.allCases.filter { inferredTags.contains($0) }
        )
    }
}
