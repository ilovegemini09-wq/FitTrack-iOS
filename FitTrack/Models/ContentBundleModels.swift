import Foundation

public enum ContentBundleFileNames {
    public static let manifest = "manifest.json"
    public static let exercises = "exercises.json"
    public static let exerciseAliases = "exercise_aliases.json"
    public static let exerciseNamesVI = "exercise_names_vi.json"
    public static let exerciseGuides = "exercise_guides.json"
    public static let programs = "programs.json"
    public static let mobilityPools = "mobility_pools.json"
    public static let aiCoachConfig = "ai_coach_config.json"
    public static let featureFlags = "feature_flags.json"
    public static let l10nOverrides = "l10n_overrides.json"

    public static let allPayloadFiles: [String] = [
        exercises,
        exerciseAliases,
        exerciseNamesVI,
        exerciseGuides,
        programs,
        mobilityPools,
        aiCoachConfig,
        featureFlags,
        l10nOverrides,
    ]
}

public struct ContentFileEntry: Codable, Equatable, Sendable {
    public let sha256: String
    public let sizeBytes: Int

    public init(sha256: String, sizeBytes: Int) {
        self.sha256 = sha256
        self.sizeBytes = sizeBytes
    }
}

public struct ContentManifest: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let contentVersion: Int
    public let minAppVersion: String
    public let publishedAt: String
    public let titleEN: String
    public let titleVI: String
    public let releaseNotesEN: String
    public let releaseNotesVI: String
    public let files: [String: ContentFileEntry]

    public init(
        schemaVersion: Int = 1,
        contentVersion: Int,
        minAppVersion: String,
        publishedAt: String,
        titleEN: String,
        titleVI: String,
        releaseNotesEN: String,
        releaseNotesVI: String,
        files: [String: ContentFileEntry]
    ) {
        self.schemaVersion = schemaVersion
        self.contentVersion = contentVersion
        self.minAppVersion = minAppVersion
        self.publishedAt = publishedAt
        self.titleEN = titleEN
        self.titleVI = titleVI
        self.releaseNotesEN = releaseNotesEN
        self.releaseNotesVI = releaseNotesVI
        self.files = files
    }

    public var totalSizeBytes: Int {
        files.values.reduce(0) { $0 + max(0, $1.sizeBytes) }
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        AppLocalization.isVietnamese(locale) ? titleVI : titleEN
    }

    public func localizedReleaseNotes(locale: Locale = AppLocalization.currentLocale) -> String {
        AppLocalization.isVietnamese(locale) ? releaseNotesVI : releaseNotesEN
    }
}

public struct ExerciseGuidesPayload: Codable, Equatable, Sendable {
    public let en: [String: [String]]
    public let vi: [String: [String]]

    public init(en: [String: [String]], vi: [String: [String]]) {
        self.en = en
        self.vi = vi
    }
}

public struct MobilityPoolsPayload: Codable, Equatable, Sendable {
    public let warmup: [String: [MobilityPrescriptionBuilder.MobilitySpec]]
    public let cooldown: [String: [MobilityPrescriptionBuilder.MobilitySpec]]

    public init(
        warmup: [String: [MobilityPrescriptionBuilder.MobilitySpec]],
        cooldown: [String: [MobilityPrescriptionBuilder.MobilitySpec]]
    ) {
        self.warmup = warmup
        self.cooldown = cooldown
    }

    public func resolvedWarmupPools() -> [DayMobilityProfile: [MobilityPrescriptionBuilder.MobilitySpec]] {
        var result: [DayMobilityProfile: [MobilityPrescriptionBuilder.MobilitySpec]] = [:]
        for (key, value) in warmup {
            if let profile = DayMobilityProfile(rawValue: key) {
                result[profile] = value
            }
        }
        return result
    }

    public func resolvedCooldownPools() -> [DayMobilityProfile: [MobilityPrescriptionBuilder.MobilitySpec]] {
        var result: [DayMobilityProfile: [MobilityPrescriptionBuilder.MobilitySpec]] = [:]
        for (key, value) in cooldown {
            if let profile = DayMobilityProfile(rawValue: key) {
                result[profile] = value
            }
        }
        return result
    }
}

public struct LiveCoachThresholdsPayload: Codable, Equatable, Sendable {
    public let restOverrunThresholdSec: TimeInterval
    public let longSessionBufferMinutes: Int
    public let restOverrunTriggerCount: Int
    public let highEffortEarlyTriggerCount: Int
    public let easyPaceTriggerCount: Int

    public init(
        restOverrunThresholdSec: TimeInterval = 180,
        longSessionBufferMinutes: Int = 20,
        restOverrunTriggerCount: Int = 2,
        highEffortEarlyTriggerCount: Int = 2,
        easyPaceTriggerCount: Int = 3
    ) {
        self.restOverrunThresholdSec = restOverrunThresholdSec
        self.longSessionBufferMinutes = longSessionBufferMinutes
        self.restOverrunTriggerCount = restOverrunTriggerCount
        self.highEffortEarlyTriggerCount = highEffortEarlyTriggerCount
        self.easyPaceTriggerCount = easyPaceTriggerCount
    }

    public static let defaults = LiveCoachThresholdsPayload()
}

public struct AICoachConfigPayload: Codable, Equatable, Sendable {
    public let primaryModels: [ExerciseAIService.ModelSpec]
    public let backupModels: [ExerciseAIService.ModelSpec]
    public let hedgeDelaySeconds: TimeInterval
    public let requestTimeoutSeconds: TimeInterval
    public let overallSuggestDeadlineSeconds: TimeInterval
    public let liveCoach: LiveCoachThresholdsPayload

    public init(
        primaryModels: [ExerciseAIService.ModelSpec],
        backupModels: [ExerciseAIService.ModelSpec],
        hedgeDelaySeconds: TimeInterval = 3.5,
        requestTimeoutSeconds: TimeInterval = 35.0,
        overallSuggestDeadlineSeconds: TimeInterval = 25.0,
        liveCoach: LiveCoachThresholdsPayload = .defaults
    ) {
        self.primaryModels = primaryModels
        self.backupModels = backupModels
        self.hedgeDelaySeconds = hedgeDelaySeconds
        self.requestTimeoutSeconds = requestTimeoutSeconds
        self.overallSuggestDeadlineSeconds = overallSuggestDeadlineSeconds
        self.liveCoach = liveCoach
    }
}

public struct RemoteAnnouncement: Codable, Equatable, Sendable {
    public let id: String
    public let titleEN: String
    public let titleVI: String
    public let messageEN: String
    public let messageVI: String
    public let iconName: String
    public let isDismissible: Bool

    public init(
        id: String,
        titleEN: String,
        titleVI: String,
        messageEN: String,
        messageVI: String,
        iconName: String = "sparkles",
        isDismissible: Bool = true
    ) {
        self.id = id
        self.titleEN = titleEN
        self.titleVI = titleVI
        self.messageEN = messageEN
        self.messageVI = messageVI
        self.iconName = iconName
        self.isDismissible = isDismissible
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        AppLocalization.isVietnamese(locale) ? titleVI : titleEN
    }

    public func localizedMessage(locale: Locale = AppLocalization.currentLocale) -> String {
        AppLocalization.isVietnamese(locale) ? messageVI : messageEN
    }
}

public struct FeatureFlagsPayload: Codable, Equatable, Sendable {
    public let aiAutofillEnabled: Bool
    public let liveCoachEnabled: Bool
    public let spotifyBarEnabled: Bool
    public let mobilityPrescriptionsEnabled: Bool
    public let announcement: RemoteAnnouncement?

    public init(
        aiAutofillEnabled: Bool = true,
        liveCoachEnabled: Bool = true,
        spotifyBarEnabled: Bool = true,
        mobilityPrescriptionsEnabled: Bool = true,
        announcement: RemoteAnnouncement? = nil
    ) {
        self.aiAutofillEnabled = aiAutofillEnabled
        self.liveCoachEnabled = liveCoachEnabled
        self.spotifyBarEnabled = spotifyBarEnabled
        self.mobilityPrescriptionsEnabled = mobilityPrescriptionsEnabled
        self.announcement = announcement
    }

    public static let defaults = FeatureFlagsPayload()
}

public struct L10nOverridesPayload: Codable, Equatable, Sendable {
    public let en: [String: String]
    public let vi: [String: String]

    public init(en: [String: String] = [:], vi: [String: String] = [:]) {
        self.en = en
        self.vi = vi
    }

    public static let empty = L10nOverridesPayload()
}

public enum ContentBundleSource: String, Codable, Equatable, Sendable {
    case builtIn
    case ota
}

public struct LoadedContentBundle: Sendable {
    public let manifest: ContentManifest?
    public let contentVersion: Int
    public let source: ContentBundleSource
    public let exercises: [ExerciseDefinition]?
    public let exerciseAliases: [String: [String]]?
    public let exerciseNamesVI: [String: String]?
    public let guides: ExerciseGuidesPayload?
    public let programs: [WorkoutProgram]?
    public let mobilityPools: MobilityPoolsPayload?
    public let aiCoachConfig: AICoachConfigPayload?
    public let featureFlags: FeatureFlagsPayload?
    public let l10nOverrides: L10nOverridesPayload?

    public init(
        manifest: ContentManifest? = nil,
        contentVersion: Int = 1,
        source: ContentBundleSource = .builtIn,
        exercises: [ExerciseDefinition]? = nil,
        exerciseAliases: [String: [String]]? = nil,
        exerciseNamesVI: [String: String]? = nil,
        guides: ExerciseGuidesPayload? = nil,
        programs: [WorkoutProgram]? = nil,
        mobilityPools: MobilityPoolsPayload? = nil,
        aiCoachConfig: AICoachConfigPayload? = nil,
        featureFlags: FeatureFlagsPayload? = nil,
        l10nOverrides: L10nOverridesPayload? = nil
    ) {
        self.manifest = manifest
        self.contentVersion = contentVersion
        self.source = source
        self.exercises = exercises
        self.exerciseAliases = exerciseAliases
        self.exerciseNamesVI = exerciseNamesVI
        self.guides = guides
        self.programs = programs
        self.mobilityPools = mobilityPools
        self.aiCoachConfig = aiCoachConfig
        self.featureFlags = featureFlags
        self.l10nOverrides = l10nOverrides
    }

    public static let emptyBuiltIn = LoadedContentBundle()
}
