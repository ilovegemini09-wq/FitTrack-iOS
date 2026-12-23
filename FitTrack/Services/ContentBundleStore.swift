import CryptoKit
import Foundation
import os

public enum ContentBundleStoreError: LocalizedError, Sendable {
    case missingManifest
    case missingFile(String)
    case digestMismatch(file: String, expected: String, actual: String)
    case invalidPayload(file: String, detail: String)
    case unsupportedSchema(Int)

    public var errorDescription: String? {
        switch self {
        case .missingManifest:
            return L10n.string("Content manifest is missing.")
        case .missingFile(let name):
            return L10n.format("Missing content file: %@", name)
        case .digestMismatch(let file, _, _):
            return L10n.format("Verification failed for %@.", file)
        case .invalidPayload(let file, _):
            return L10n.format("Invalid content format in %@.", file)
        case .unsupportedSchema(let version):
            return L10n.format("Unsupported content schema version %lld.", version)
        }
    }
}

public final class ContentBundleStore: Sendable {
    public static let shared = ContentBundleStore()
    public static let maxQuarantinedBundles = 10

    private let baseDirectory: URL
    private let bundle: Bundle
    private let state: OSAllocatedUnfairLock<LoadedContentBundle>

    public var activeDirectory: URL {
        baseDirectory.appendingPathComponent("Active", isDirectory: true)
    }

    public var backupDirectory: URL {
        baseDirectory.appendingPathComponent("Backup", isDirectory: true)
    }

    public var stagingDirectory: URL {
        baseDirectory.appendingPathComponent("Staging", isDirectory: true)
    }

    public var quarantineDirectory: URL {
        baseDirectory.appendingPathComponent("Quarantine", isDirectory: true)
    }

    public init(
        baseDirectory: URL? = nil,
        bundle: Bundle = .main
    ) {
        let resolvedBase: URL
        if let baseDirectory {
            resolvedBase = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            resolvedBase = appSupport
                .appendingPathComponent("FitTrack", isDirectory: true)
                .appendingPathComponent("ContentBundle", isDirectory: true)
        }
        self.baseDirectory = resolvedBase
        self.bundle = bundle
        self.state = OSAllocatedUnfairLock(initialState: .emptyBuiltIn)
        reloadInitialBundle()
    }

    // MARK: - Synchronous Lock-Protected Reads

    public var currentBundle: LoadedContentBundle {
        state.withLock { $0 }
    }

    public var activeManifest: ContentManifest? {
        state.withLock { $0.manifest }
    }

    public var activeContentVersion: Int {
        state.withLock { $0.contentVersion }
    }

    public var activeContentSource: ContentBundleSource {
        state.withLock { $0.source }
    }

    public var exercises: [ExerciseDefinition]? {
        state.withLock { $0.exercises }
    }

    public var exerciseAliases: [String: [String]]? {
        state.withLock { $0.exerciseAliases }
    }

    public var exerciseNamesVI: [String: String]? {
        state.withLock { $0.exerciseNamesVI }
    }

    public var guides: ExerciseGuidesPayload? {
        state.withLock { $0.guides }
    }

    public var programs: [WorkoutProgram]? {
        state.withLock { $0.programs }
    }

    public var mobilityPools: MobilityPoolsPayload? {
        state.withLock { $0.mobilityPools }
    }

    public var aiCoachConfig: AICoachConfigPayload? {
        state.withLock { $0.aiCoachConfig }
    }

    public var featureFlags: FeatureFlagsPayload? {
        state.withLock { $0.featureFlags }
    }

    public var l10nOverrides: L10nOverridesPayload? {
        state.withLock { $0.l10nOverrides }
    }

    public func localizedOverride(forKey key: String, languageCode: String) -> String? {
        state.withLock { loaded in
            guard let overrides = loaded.l10nOverrides else { return nil }
            if languageCode == "vi" {
                return overrides.vi[key]
            }
            return overrides.en[key]
        }
    }

    // MARK: - Resolution Helpers

    public func existingFileURL(named fileName: String) -> URL? {
        let fm = FileManager.default
        let activeCandidate = activeDirectory.appendingPathComponent(fileName)
        if fm.fileExists(atPath: activeCandidate.path) {
            return activeCandidate
        }
        return builtInFileURL(named: fileName)
    }

    public func builtInFileURL(named fileName: String) -> URL? {
        let stem = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        if let url = bundle.url(forResource: stem, withExtension: ext, subdirectory: "ContentBundle") {
            return url
        }
        return bundle.url(forResource: stem, withExtension: ext)
    }

    public static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Load / Recovery / Activation

    private func reloadInitialBundle() {
        let fm = FileManager.default

        if fm.fileExists(atPath: activeDirectory.path) {
            if let loaded = try? Self.loadAndVerifyDirectory(activeDirectory, source: .ota) {
                state.withLock { $0 = loaded }
                return
            }
            quarantineDirectoryContents(activeDirectory, prefix: "active-corrupt")
            try? fm.removeItem(at: activeDirectory)
        }

        if fm.fileExists(atPath: backupDirectory.path) {
            if let recovered = try? Self.loadAndVerifyDirectory(backupDirectory, source: .ota) {
                try? fm.copyItem(at: backupDirectory, to: activeDirectory)
                state.withLock { $0 = recovered }
                return
            }
            quarantineDirectoryContents(backupDirectory, prefix: "backup-corrupt")
            try? fm.removeItem(at: backupDirectory)
        }

        let builtIn = loadBuiltInBundle()
        state.withLock { $0 = builtIn }
    }

    public func loadBuiltInBundle() -> LoadedContentBundle {
        let decoder = JSONDecoder()

        func loadBuiltIn<T: Decodable>(_ fileName: String, as type: T.Type) -> T? {
            guard let url = builtInFileURL(named: fileName),
                  let data = try? Data(contentsOf: url) else {
                return nil
            }
            return try? decoder.decode(type, from: data)
        }

        let manifest = loadBuiltIn(ContentBundleFileNames.manifest, as: ContentManifest.self)
        return LoadedContentBundle(
            manifest: manifest,
            contentVersion: manifest?.contentVersion ?? 1,
            source: .builtIn,
            exercises: loadBuiltIn(ContentBundleFileNames.exercises, as: [ExerciseDefinition].self),
            exerciseAliases: loadBuiltIn(ContentBundleFileNames.exerciseAliases, as: [String: [String]].self),
            exerciseNamesVI: loadBuiltIn(ContentBundleFileNames.exerciseNamesVI, as: [String: String].self),
            guides: loadBuiltIn(ContentBundleFileNames.exerciseGuides, as: ExerciseGuidesPayload.self),
            programs: loadBuiltIn(ContentBundleFileNames.programs, as: [WorkoutProgram].self),
            mobilityPools: loadBuiltIn(ContentBundleFileNames.mobilityPools, as: MobilityPoolsPayload.self),
            aiCoachConfig: loadBuiltIn(ContentBundleFileNames.aiCoachConfig, as: AICoachConfigPayload.self),
            featureFlags: loadBuiltIn(ContentBundleFileNames.featureFlags, as: FeatureFlagsPayload.self),
            l10nOverrides: loadBuiltIn(ContentBundleFileNames.l10nOverrides, as: L10nOverridesPayload.self)
        )
    }

    public func activateStagedBundle(
        manifest: ContentManifest,
        stagingDirectory stagedDir: URL? = nil
    ) throws -> LoadedContentBundle {
        let fm = FileManager.default
        let sourceDir = stagedDir ?? stagingDirectory

        guard manifest.schemaVersion == 1 else {
            throw ContentBundleStoreError.unsupportedSchema(manifest.schemaVersion)
        }

        let manifestData = try JSONEncoder().encode(manifest)
        try manifestData.write(to: sourceDir.appendingPathComponent(ContentBundleFileNames.manifest), options: .atomic)

        let verified: LoadedContentBundle
        do {
            verified = try Self.loadAndVerifyDirectory(sourceDir, source: .ota)
        } catch {
            quarantineDirectoryContents(sourceDir, prefix: "staging-invalid")
            throw error
        }

        try fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)

        if fm.fileExists(atPath: activeDirectory.path) {
            if fm.fileExists(atPath: backupDirectory.path) {
                try? fm.removeItem(at: backupDirectory)
            }
            try fm.moveItem(at: activeDirectory, to: backupDirectory)
        }

        do {
            try fm.moveItem(at: sourceDir, to: activeDirectory)
        } catch {
            if fm.fileExists(atPath: backupDirectory.path) && !fm.fileExists(atPath: activeDirectory.path) {
                try? fm.moveItem(at: backupDirectory, to: activeDirectory)
            }
            throw error
        }

        state.withLock { $0 = verified }
        return verified
    }

    public func resetToBuiltIn() -> LoadedContentBundle {
        let fm = FileManager.default
        try? fm.removeItem(at: activeDirectory)
        try? fm.removeItem(at: backupDirectory)
        try? fm.removeItem(at: stagingDirectory)
        let builtIn = loadBuiltInBundle()
        state.withLock { $0 = builtIn }
        return builtIn
    }

    public func prepareCleanStagingDirectory() throws -> URL {
        let fm = FileManager.default
        if fm.fileExists(atPath: stagingDirectory.path) {
            try? fm.removeItem(at: stagingDirectory)
        }
        try fm.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
        return stagingDirectory
    }

    public func quarantineDirectoryContents(_ directory: URL, prefix: String) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path) else { return }
        do {
            try fm.createDirectory(at: quarantineDirectory, withIntermediateDirectories: true)
            let timestamp = Int(Date().timeIntervalSince1970)
            let shortID = String(UUID().uuidString.prefix(8))
            let destination = quarantineDirectory.appendingPathComponent("\(prefix)-\(timestamp)-\(shortID)", isDirectory: true)
            try fm.copyItem(at: directory, to: destination)
            pruneQuarantine()
        } catch {
            // Best-effort quarantine
        }
    }

    public func quarantineCount() -> Int {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: quarantineDirectory, includingPropertiesForKeys: nil)) ?? []
        return items.count
    }

    private func pruneQuarantine() {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: quarantineDirectory,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        if items.count <= Self.maxQuarantinedBundles { return }
        let sorted = items.sorted { lhs, rhs in
            let lDate = (try? lhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let rDate = (try? rhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return lDate < rDate
        }
        let excess = sorted.prefix(items.count - Self.maxQuarantinedBundles)
        for url in excess {
            try? fm.removeItem(at: url)
        }
    }

    public static func loadAndVerifyDirectory(
        _ directory: URL,
        source: ContentBundleSource
    ) throws -> LoadedContentBundle {
        let fm = FileManager.default
        let decoder = JSONDecoder()

        let manifestURL = directory.appendingPathComponent(ContentBundleFileNames.manifest)
        guard fm.fileExists(atPath: manifestURL.path),
              let manifestData = try? Data(contentsOf: manifestURL),
              let manifest = try? decoder.decode(ContentManifest.self, from: manifestData) else {
            throw ContentBundleStoreError.missingManifest
        }

        guard manifest.schemaVersion == 1 else {
            throw ContentBundleStoreError.unsupportedSchema(manifest.schemaVersion)
        }

        func readVerifiedData(for fileName: String) throws -> Data {
            let fileURL = directory.appendingPathComponent(fileName)
            guard fm.fileExists(atPath: fileURL.path),
                  let data = try? Data(contentsOf: fileURL) else {
                throw ContentBundleStoreError.missingFile(fileName)
            }
            if let entry = manifest.files[fileName] {
                let actualHash = sha256Hex(of: data)
                if actualHash.lowercased() != entry.sha256.lowercased() {
                    throw ContentBundleStoreError.digestMismatch(
                        file: fileName,
                        expected: entry.sha256,
                        actual: actualHash
                    )
                }
            }
            return data
        }

        func decodeVerified<T: Decodable>(_ fileName: String, as type: T.Type) throws -> T? {
            guard manifest.files[fileName] != nil else { return nil }
            let data = try readVerifiedData(for: fileName)
            do {
                return try decoder.decode(type, from: data)
            } catch {
                throw ContentBundleStoreError.invalidPayload(file: fileName, detail: error.localizedDescription)
            }
        }

        let exercises = try decodeVerified(ContentBundleFileNames.exercises, as: [ExerciseDefinition].self)
        let exerciseAliases = try decodeVerified(ContentBundleFileNames.exerciseAliases, as: [String: [String]].self)
        let exerciseNamesVI = try decodeVerified(ContentBundleFileNames.exerciseNamesVI, as: [String: String].self)
        let guides = try decodeVerified(ContentBundleFileNames.exerciseGuides, as: ExerciseGuidesPayload.self)
        let programs = try decodeVerified(ContentBundleFileNames.programs, as: [WorkoutProgram].self)
        let mobilityPools = try decodeVerified(ContentBundleFileNames.mobilityPools, as: MobilityPoolsPayload.self)
        let aiCoachConfig = try decodeVerified(ContentBundleFileNames.aiCoachConfig, as: AICoachConfigPayload.self)
        let featureFlags = try decodeVerified(ContentBundleFileNames.featureFlags, as: FeatureFlagsPayload.self)
        let l10nOverrides = try decodeVerified(ContentBundleFileNames.l10nOverrides, as: L10nOverridesPayload.self)

        return LoadedContentBundle(
            manifest: manifest,
            contentVersion: manifest.contentVersion,
            source: source,
            exercises: exercises,
            exerciseAliases: exerciseAliases,
            exerciseNamesVI: exerciseNamesVI,
            guides: guides,
            programs: programs,
            mobilityPools: mobilityPools,
            aiCoachConfig: aiCoachConfig,
            featureFlags: featureFlags,
            l10nOverrides: l10nOverrides
        )
    }
}
