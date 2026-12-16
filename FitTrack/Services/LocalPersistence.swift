import Foundation

public enum StorageKeys {
    public static let appData = "kinetix_app_data_v1"
    public static let unitPreferences = "fittrack_unit_preferences"
    public static let theme = "kinetix_theme_v1"
    public static let uiSoundEnabled = "fittrack_ui_sound_enabled"
    public static let routines = "fittrack_routines_v1"
    public static let activeDraft = "active_workout_draft_v1"
    public static let userProfile = "fittrack_user_profile_v1"
    public static let homeBentoLayout = "fittrack_home_bento_layout_v1"
    public static let appLanguage = "fittrack_app_language_v1"
    public static let workoutMusicBarEnabled = "fittrack_workout_music_bar_enabled"
    public static let workoutMusicBarExpanded = "fittrack_workout_music_bar_expanded"
    public static let lastMusicAppShortcut = "fittrack_last_music_app_shortcut"
    public static let pedometerHistory = "fittrack_pedometer_history_v1"
    public static let deletedDefaultExerciseIDs = "fittrack_deleted_default_exercises_v1"
    public static let activeProgramState = "fittrack_active_program_state_v1"
    public static let programCoachState = "fittrack_program_coach_state_v1"
    public static let programExerciseOverrides = "fittrack_program_exercise_overrides_v1"
    public static let injuryProfile = "fittrack_injury_profile_v1"
    public static let onboardingCompleted = "fittrack_onboarding_completed_v1"
    public static let onboardingSurvey = "fittrack_onboarding_survey_v1"
    public static let syncState = "fittrack_sync_state_v1"
}

public struct PersistedSyncState: Codable, Equatable, Sendable {
    public var accountUID: String?
    public var baseAppData: AppData?
    public var hasPendingAppDataSync: Bool
    public var hasPendingUnitPrefsSync: Bool
    public var hasPendingPedometerSync: Bool
    public var lastLocalAppDataMutationMs: Int64
    public var lastKnownRemoteAppDataUpdatedAtMs: Int64?
    public var lastSuccessfulSyncDate: Date?

    public init(
        accountUID: String? = nil,
        baseAppData: AppData? = nil,
        hasPendingAppDataSync: Bool = false,
        hasPendingUnitPrefsSync: Bool = false,
        hasPendingPedometerSync: Bool = false,
        lastLocalAppDataMutationMs: Int64 = 0,
        lastKnownRemoteAppDataUpdatedAtMs: Int64? = nil,
        lastSuccessfulSyncDate: Date? = nil
    ) {
        self.accountUID = accountUID
        self.baseAppData = baseAppData
        self.hasPendingAppDataSync = hasPendingAppDataSync
        self.hasPendingUnitPrefsSync = hasPendingUnitPrefsSync
        self.hasPendingPedometerSync = hasPendingPedometerSync
        self.lastLocalAppDataMutationMs = lastLocalAppDataMutationMs
        self.lastKnownRemoteAppDataUpdatedAtMs = lastKnownRemoteAppDataUpdatedAtMs
        self.lastSuccessfulSyncDate = lastSuccessfulSyncDate
    }

    public static let empty = PersistedSyncState()
}

public final class LocalPersistence: Sendable {
    private let baseDirectory: URL
    private let userDefaultsSuiteName: String?

    private var userDefaults: UserDefaults {
        userDefaultsSuiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public init(
        fileManager: FileManager = .default,
        baseDirectory: URL? = nil,
        userDefaultsSuiteName: String? = nil
    ) {
        self.userDefaultsSuiteName = userDefaultsSuiteName
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.baseDirectory = appSupport.appendingPathComponent("FitTrack", isDirectory: true)
        }
    }

    private func ensureDirectory() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: baseDirectory.path) {
            try? fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        }
    }

    private func fileURL(for key: String) -> URL {
        baseDirectory.appendingPathComponent("\(key).json", isDirectory: false)
    }

    // MARK: - AppData

    public func loadAppData() -> AppData? {
        let url = fileURL(for: StorageKeys.appData)
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        if case .success(let parsed) = AppDataValidator.validateAndParse(raw) {
            return parsed
        }
        return nil
    }

    public func saveAppData(_ data: AppData) {
        ensureDirectory()
        guard let json = try? AppDataValidator.serializeCompactJSON(data),
              let bytes = json.data(using: .utf8) else {
            return
        }
        try? bytes.write(to: fileURL(for: StorageKeys.appData), options: .atomic)
    }

    // MARK: - Active Workout Draft

    public func loadActiveDraft() -> ActiveWorkoutDraft? {
        let url = fileURL(for: StorageKeys.activeDraft)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ActiveWorkoutDraft.self, from: data)
    }

    public func saveActiveDraft(_ draft: ActiveWorkoutDraft?) {
        let url = fileURL(for: StorageKeys.activeDraft)
        if let draft {
            ensureDirectory()
            if let data = try? JSONEncoder().encode(draft) {
                try? data.write(to: url, options: .atomic)
            }
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: - Routines

    public func loadRoutines() -> [RoutineTemplate] {
        let url = fileURL(for: StorageKeys.routines)
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([RoutineTemplate].self, from: data),
           !decoded.isEmpty {
            return decoded
        }
        return RoutineTemplate.defaults
    }

    public func saveRoutines(_ routines: [RoutineTemplate]) {
        ensureDirectory()
        if let data = try? JSONEncoder().encode(routines) {
            try? data.write(to: fileURL(for: StorageKeys.routines), options: .atomic)
        }
    }

    // MARK: - Deleted Default Exercises & Active Program State

    public func loadDeletedDefaultExerciseIDs() -> Set<String> {
        let url = fileURL(for: StorageKeys.deletedDefaultExerciseIDs)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return Set(decoded)
    }

    public func saveDeletedDefaultExerciseIDs(_ ids: Set<String>) {
        let url = fileURL(for: StorageKeys.deletedDefaultExerciseIDs)
        if ids.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        ensureDirectory()
        if let data = try? JSONEncoder().encode(Array(ids).sorted()) {
            try? data.write(to: url, options: .atomic)
        }
    }

    public func loadActiveProgramState() -> ActiveProgramState? {
        let url = fileURL(for: StorageKeys.activeProgramState)
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ActiveProgramState.self, from: data)
    }

    public func saveActiveProgramState(_ state: ActiveProgramState?) {
        let url = fileURL(for: StorageKeys.activeProgramState)
        guard let state else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        ensureDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(state) {
            try? data.write(to: url, options: .atomic)
        }
    }

    public func loadProgramCoachState() -> ProgramCoachState {
        let url = fileURL(for: StorageKeys.programCoachState)
        guard let data = try? Data(contentsOf: url) else { return .empty }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(ProgramCoachState.self, from: data)) ?? .empty
    }

    public func saveProgramCoachState(_ state: ProgramCoachState) {
        let url = fileURL(for: StorageKeys.programCoachState)
        if state.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        ensureDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(state) {
            try? data.write(to: url, options: .atomic)
        }
    }

    public func loadProgramExerciseOverrides() -> [String: [String: String]] {
        let url = fileURL(for: StorageKeys.programExerciseOverrides)
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: [String: String]].self, from: data)) ?? [:]
    }

    public func saveProgramExerciseOverrides(_ overrides: [String: [String: String]]) {
        let url = fileURL(for: StorageKeys.programExerciseOverrides)
        if overrides.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        ensureDirectory()
        if let data = try? JSONEncoder().encode(overrides) {
            try? data.write(to: url, options: .atomic)
        }
    }

    public func loadInjuryProfile() -> InjuryProfile {
        let url = fileURL(for: StorageKeys.injuryProfile)
        guard let data = try? Data(contentsOf: url) else { return .none }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(InjuryProfile.self, from: data)) ?? .none
    }

    public func saveInjuryProfile(_ profile: InjuryProfile) {
        let url = fileURL(for: StorageKeys.injuryProfile)
        if !profile.isActive {
            try? FileManager.default.removeItem(at: url)
            return
        }
        ensureDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(profile) {
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: - UserProfile

    public func loadUserProfile() -> UserProfile {
        let url = fileURL(for: StorageKeys.userProfile)
        guard let data = try? Data(contentsOf: url) else {
            return .default
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(UserProfile.self, from: data)) ?? .default
    }

    public func saveUserProfile(_ profile: UserProfile) {
        ensureDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(profile) {
            try? data.write(to: fileURL(for: StorageKeys.userProfile), options: .atomic)
        }
    }

    // MARK: - Onboarding State & Survey

    public func loadOnboardingCompleted() -> Bool {
        userDefaults.bool(forKey: StorageKeys.onboardingCompleted)
    }

    public func saveOnboardingCompleted(_ completed: Bool) {
        userDefaults.set(completed, forKey: StorageKeys.onboardingCompleted)
    }

    public func loadOnboardingSurvey() -> OnboardingSurveyInput? {
        let url = fileURL(for: StorageKeys.onboardingSurvey)
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(OnboardingSurveyInput.self, from: data)
    }

    public func saveOnboardingSurvey(_ survey: OnboardingSurveyInput?) {
        let url = fileURL(for: StorageKeys.onboardingSurvey)
        guard let survey else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        ensureDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(survey) {
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: - UserDefaults Preferences

    public func loadUnitPreferences() -> UnitPreferences {
        guard let raw = userDefaults.string(forKey: StorageKeys.unitPreferences),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(UnitPreferences.self, from: data) else {
            return .default
        }
        return decoded
    }

    public func saveUnitPreferences(_ prefs: UnitPreferences) {
        if let data = try? JSONEncoder().encode(prefs),
           let raw = String(data: data, encoding: .utf8) {
            userDefaults.set(raw, forKey: StorageKeys.unitPreferences)
        }
    }

    public func loadAppearance() -> AppAppearance {
        guard let raw = userDefaults.string(forKey: StorageKeys.theme),
              let appearance = AppAppearance(rawValue: raw) else {
            return .system
        }
        return appearance
    }

    public func saveAppearance(_ appearance: AppAppearance) {
        userDefaults.set(appearance.rawValue, forKey: StorageKeys.theme)
    }

    public func loadAppLanguage() -> AppLanguage {
        guard let raw = userDefaults.string(forKey: StorageKeys.appLanguage),
              let language = AppLanguage(rawValue: raw) else {
            return .system
        }
        return language
    }

    public func saveAppLanguage(_ language: AppLanguage) {
        userDefaults.set(language.rawValue, forKey: StorageKeys.appLanguage)
    }

    public func loadUISoundEnabled() -> Bool {
        if userDefaults.object(forKey: StorageKeys.uiSoundEnabled) == nil {
            return true
        }
        return userDefaults.bool(forKey: StorageKeys.uiSoundEnabled)
    }

    public func saveUISoundEnabled(_ enabled: Bool) {
        userDefaults.set(enabled, forKey: StorageKeys.uiSoundEnabled)
    }

    public func loadWorkoutMusicBarEnabled() -> Bool {
        if userDefaults.object(forKey: StorageKeys.workoutMusicBarEnabled) == nil {
            return true
        }
        return userDefaults.bool(forKey: StorageKeys.workoutMusicBarEnabled)
    }

    public func saveWorkoutMusicBarEnabled(_ enabled: Bool) {
        userDefaults.set(enabled, forKey: StorageKeys.workoutMusicBarEnabled)
    }

    public func loadWorkoutMusicBarExpanded() -> Bool {
        userDefaults.bool(forKey: StorageKeys.workoutMusicBarExpanded)
    }

    public func saveWorkoutMusicBarExpanded(_ expanded: Bool) {
        userDefaults.set(expanded, forKey: StorageKeys.workoutMusicBarExpanded)
    }

    public func loadLastMusicAppShortcut() -> String? {
        userDefaults.string(forKey: StorageKeys.lastMusicAppShortcut)
    }

    public func saveLastMusicAppShortcut(_ rawValue: String?) {
        if let rawValue {
            userDefaults.set(rawValue, forKey: StorageKeys.lastMusicAppShortcut)
        } else {
            userDefaults.removeObject(forKey: StorageKeys.lastMusicAppShortcut)
        }
    }

    // MARK: - Home Bento Layout

    public func loadHomeBentoLayout() -> [HomeBentoItem] {
        guard let data = userDefaults.data(forKey: StorageKeys.homeBentoLayout),
              let decoded = try? JSONDecoder().decode([HomeBentoItem].self, from: data),
              !decoded.isEmpty else {
            return HomeBentoItem.defaultLayout
        }
        return decoded
    }

    public func saveHomeBentoLayout(_ items: [HomeBentoItem]) {
        if let data = try? JSONEncoder().encode(items) {
            userDefaults.set(data, forKey: StorageKeys.homeBentoLayout)
        }
    }

    // MARK: - Pedometer History

    public func loadPedometerHistory() -> PedometerHistoryPayload {
        let url = fileURL(for: StorageKeys.pedometerHistory)
        guard let raw = try? String(contentsOf: url, encoding: .utf8),
              let parsed = PedometerHistoryPayload.parseJSON(raw) else {
            return PedometerHistoryPayload()
        }
        return parsed
    }

    public func savePedometerHistory(_ payload: PedometerHistoryPayload) {
        ensureDirectory()
        guard let json = try? PedometerHistoryPayload.serializeCompactJSON(payload),
              let bytes = json.data(using: .utf8) else {
            return
        }
        try? bytes.write(to: fileURL(for: StorageKeys.pedometerHistory), options: .atomic)
    }

    // MARK: - Cloud Sync State

    public func loadSyncState() -> PersistedSyncState {
        let url = fileURL(for: StorageKeys.syncState)
        guard let data = try? Data(contentsOf: url) else {
            return .empty
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(PersistedSyncState.self, from: data)) ?? .empty
    }

    public func saveSyncState(_ state: PersistedSyncState) {
        ensureDirectory()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(state) else {
            return
        }
        try? data.write(to: fileURL(for: StorageKeys.syncState), options: .atomic)
    }
}
