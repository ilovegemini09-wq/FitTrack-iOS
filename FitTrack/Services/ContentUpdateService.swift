import Foundation
import Observation

public protocol ContentUpdateTransport: Sendable {
    func fetchData(from url: URL, ignoreCache: Bool) async throws -> (Data, Int)
}

public struct URLSessionContentUpdateTransport: ContentUpdateTransport, Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchData(from url: URL, ignoreCache: Bool) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.cachePolicy = ignoreCache ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy
        request.timeoutInterval = 15
        request.setValue("FitTrack-iOS-ContentUpdater", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http.statusCode)
    }
}

public enum ContentDownloadState: Equatable, Sendable {
    case idle
    case checking
    case available(ContentManifest)
    case downloading(progress: Double)
    case applying
    case completed(version: Int)
    case failed(String)

    public var isBannerVisible: Bool {
        switch self {
        case .downloading, .applying, .completed, .failed:
            return true
        case .idle, .checking, .available:
            return false
        }
    }
}

@MainActor
@Observable
public final class ContentUpdateService {
    nonisolated public static let defaultBaseURL = URL(
        string: "https://raw.githubusercontent.com/ilovegemini09-wq/FitTrack-iOS/master/FitTrack/Resources/ContentBundle/"
    )!

    private static let lastCheckKey = "fittrack_content_last_check_ts"
    private static let snoozedUntilKey = "fittrack_content_snoozed_until_ts"
    private static let skippedVersionKey = "fittrack_content_skipped_version"
    private static let throttleSeconds: TimeInterval = 2 * 3600

    public private(set) var isUpdateAvailable: Bool = false
    public private(set) var availableManifest: ContentManifest?
    public private(set) var requiresAppStoreUpdate: Bool = false
    public private(set) var downloadState: ContentDownloadState = .idle
    public var shouldPresentPrompt: Bool = false
    public private(set) var activeContentVersion: Int
    public private(set) var activeContentSource: ContentBundleSource
    public private(set) var lastCheckedDate: Date?
    public private(set) var statusMessage: String?

    public let installedVersion: String
    public let installedBuild: String
    private let baseURL: URL
    private let store: ContentBundleStore
    private let transport: ContentUpdateTransport
    private let defaults: UserDefaults
    private var updateTask: Task<Void, Never>?
    private var toastResetTask: Task<Void, Never>?

    public var onDiagnostic: (@MainActor @Sendable (DiagnosticSeverity, String, String, String, Int) -> Void)?
    public var onContentApplied: (@MainActor () -> Void)?

    public init(
        baseURL: URL = ContentUpdateService.defaultBaseURL,
        store: ContentBundleStore = .shared,
        transport: ContentUpdateTransport = URLSessionContentUpdateTransport(),
        bundle: Bundle = .main,
        defaults: UserDefaults = .standard
    ) {
        self.baseURL = baseURL
        self.store = store
        self.transport = transport
        self.defaults = defaults
        self.installedVersion = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.2.0"
        self.installedBuild = bundle.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        self.activeContentVersion = store.activeContentVersion
        self.activeContentSource = store.activeContentSource

        let savedTs = defaults.double(forKey: Self.lastCheckKey)
        if savedTs > 0 {
            self.lastCheckedDate = Date(timeIntervalSince1970: savedTs)
        }
    }

    public var activeDisplayLabel: String {
        let sourceLabel = activeContentSource == .ota ? L10n.string("OTA") : L10n.string("Built-in")
        return L10n.format("v%lld · %@", activeContentVersion, sourceLabel)
    }

    public var isChecking: Bool {
        downloadState == .checking
    }

    public var isDownloadingOrApplying: Bool {
        switch downloadState {
        case .downloading, .applying:
            return true
        default:
            return false
        }
    }

    public func deltaBytes(for manifest: ContentManifest) -> Int {
        let activeFiles = store.activeManifest?.files ?? [:]
        var total = 0
        for (name, entry) in manifest.files {
            if activeFiles[name]?.sha256.lowercased() != entry.sha256.lowercased() {
                total += max(0, entry.sizeBytes)
            }
        }
        return total > 0 ? total : manifest.totalSizeBytes
    }

    public func checkForUpdates(force: Bool = false) async {
        guard !isChecking && !isDownloadingOrApplying else { return }
        if !force && AppVersionComparator.shouldThrottleCheck(lastChecked: lastCheckedDate, interval: Self.throttleSeconds) {
            return
        }

        downloadState = .checking
        if force {
            statusMessage = nil
        }

        let manifestURL = baseURL.appendingPathComponent(ContentBundleFileNames.manifest)
        do {
            let (data, statusCode) = try await transport.fetchData(from: manifestURL, ignoreCache: force)
            guard (200...299).contains(statusCode) else {
                downloadState = .idle
                if force {
                    statusMessage = L10n.format("Content server returned HTTP %lld.", statusCode)
                }
                return
            }

            let manifest = try JSONDecoder().decode(ContentManifest.self, from: data)
            recordCheckedNow()

            guard manifest.schemaVersion == 1 else {
                requiresAppStoreUpdate = true
                isUpdateAvailable = false
                availableManifest = nil
                downloadState = .idle
                if force {
                    statusMessage = L10n.string("This content update requires a newer version of FitTrack.")
                }
                return
            }

            let needsBinaryUpdate = AppVersionComparator.isNewer(
                remoteTag: manifest.minAppVersion,
                installedVersion: installedVersion,
                installedBuild: installedBuild
            )
            if needsBinaryUpdate {
                requiresAppStoreUpdate = true
                isUpdateAvailable = false
                availableManifest = nil
                downloadState = .idle
                if force {
                    statusMessage = L10n.format("App update required (%@+) before installing Content v%lld.", manifest.minAppVersion, manifest.contentVersion)
                }
                return
            }

            requiresAppStoreUpdate = false

            if manifest.contentVersion > activeContentVersion {
                availableManifest = manifest
                isUpdateAvailable = true
                downloadState = .available(manifest)

                let skipped = defaults.integer(forKey: Self.skippedVersionKey)
                let snoozedUntilTs = defaults.double(forKey: Self.snoozedUntilKey)
                let isSnoozed = snoozedUntilTs > Date().timeIntervalSince1970

                if force || (skipped != manifest.contentVersion && !isSnoozed) {
                    shouldPresentPrompt = true
                }

                if force {
                    statusMessage = L10n.format("Content update available: v%lld", manifest.contentVersion)
                }
            } else {
                availableManifest = nil
                isUpdateAvailable = false
                shouldPresentPrompt = false
                downloadState = .idle
                if force {
                    statusMessage = L10n.format("Content is up to date (%@).", activeDisplayLabel)
                }
            }
        } catch {
            downloadState = .idle
            onDiagnostic?(.warning, "ota.check.error", "Content update check failed: \(error.localizedDescription)", #fileID, #line)
            if force {
                statusMessage = L10n.string("Unable to check for content updates right now.")
            }
        }
    }

    public func remindLater() {
        let snoozeUntil = Date().addingTimeInterval(24 * 3600)
        defaults.set(snoozeUntil.timeIntervalSince1970, forKey: Self.snoozedUntilKey)
        shouldPresentPrompt = false
    }

    public func cancelUpdate() {
        if let version = availableManifest?.contentVersion {
            defaults.set(version, forKey: Self.skippedVersionKey)
        }
        shouldPresentPrompt = false
    }

    public func dismissToast() {
        toastResetTask?.cancel()
        toastResetTask = nil
        if case .downloading = downloadState { return }
        if case .applying = downloadState { return }
        downloadState = .idle
    }

    public func startBackgroundUpdate() {
        guard let manifest = availableManifest else { return }
        shouldPresentPrompt = false
        toastResetTask?.cancel()
        updateTask?.cancel()

        updateTask = Task { [weak self] in
            guard let self else { return }
            await self.performBackgroundDownloadAndApply(manifest: manifest)
        }
    }

    public func awaitBackgroundUpdate() async {
        await updateTask?.value
    }

    public func performBackgroundDownloadAndApply(manifest: ContentManifest) async {
        guard !isDownloadingOrApplying else { return }
        shouldPresentPrompt = false
        downloadState = .downloading(progress: 0.05)

        do {
            let stagingDir = try store.prepareCleanStagingDirectory()
            let fm = FileManager.default
            let activeFiles = store.activeManifest?.files ?? [:]

            var filesToDownload: [String] = []
            for (name, entry) in manifest.files.sorted(by: { $0.key < $1.key }) {
                let localHash = activeFiles[name]?.sha256.lowercased()
                let canReuseLocal = localHash == entry.sha256.lowercased() && store.existingFileURL(named: name) != nil
                if canReuseLocal, let existingURL = store.existingFileURL(named: name) {
                    let targetURL = stagingDir.appendingPathComponent(name)
                    try fm.copyItem(at: existingURL, to: targetURL)
                } else {
                    filesToDownload.append(name)
                }
            }

            let totalToFetch = max(1, filesToDownload.count)
            for (index, fileName) in filesToDownload.enumerated() {
                let fileURL = baseURL.appendingPathComponent(fileName)
                let (data, statusCode) = try await transport.fetchData(from: fileURL, ignoreCache: true)
                guard (200...299).contains(statusCode) else {
                    throw ContentBundleStoreError.missingFile("\(fileName) (HTTP \(statusCode))")
                }

                if let expected = manifest.files[fileName]?.sha256 {
                    let actual = ContentBundleStore.sha256Hex(of: data)
                    if actual.lowercased() != expected.lowercased() {
                        throw ContentBundleStoreError.digestMismatch(file: fileName, expected: expected, actual: actual)
                    }
                }

                let targetURL = stagingDir.appendingPathComponent(fileName)
                try data.write(to: targetURL, options: .atomic)

                let progress = min(0.9, Double(index + 1) / Double(totalToFetch) * 0.85 + 0.05)
                downloadState = .downloading(progress: progress)
            }

            downloadState = .applying
            let applied = try store.activateStagedBundle(manifest: manifest, stagingDirectory: stagingDir)
            activeContentVersion = applied.contentVersion
            activeContentSource = applied.source
            availableManifest = nil
            isUpdateAvailable = false
            defaults.removeObject(forKey: Self.snoozedUntilKey)
            defaults.removeObject(forKey: Self.skippedVersionKey)
            statusMessage = L10n.format("Updated content to v%lld.", applied.contentVersion)

            onDiagnostic?(.info, "ota.applied", "Activated OTA content bundle v\(applied.contentVersion)", #fileID, #line)
            onContentApplied?()

            downloadState = .completed(version: applied.contentVersion)
            scheduleToastAutoDismiss(after: 3.5)
        } catch {
            store.quarantineDirectoryContents(store.stagingDirectory, prefix: "download-failed")
            try? FileManager.default.removeItem(at: store.stagingDirectory)
            let message = error.localizedDescription
            onDiagnostic?(.error, "ota.apply.error", "OTA content update failed: \(message)", #fileID, #line)
            downloadState = .failed(message)
            statusMessage = message
        }
    }

    public func resetToBuiltIn() {
        let builtIn = store.resetToBuiltIn()
        activeContentVersion = builtIn.contentVersion
        activeContentSource = builtIn.source
        availableManifest = nil
        isUpdateAvailable = false
        shouldPresentPrompt = false
        downloadState = .idle
        statusMessage = L10n.string("Content reset to built-in defaults.")
        onDiagnostic?(.info, "ota.reset", "Reset content bundle to built-in v\(builtIn.contentVersion)", #fileID, #line)
        onContentApplied?()
    }

    private func scheduleToastAutoDismiss(after seconds: TimeInterval) {
        toastResetTask?.cancel()
        toastResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            if case .completed = self?.downloadState {
                self?.downloadState = .idle
            }
        }
    }

    private func recordCheckedNow() {
        let now = Date()
        lastCheckedDate = now
        defaults.set(now.timeIntervalSince1970, forKey: Self.lastCheckKey)
    }
}
