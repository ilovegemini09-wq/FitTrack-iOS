import Foundation
import Observation
import UIKit

public struct AppReleaseInfo: Codable, Sendable, Equatable {
    public let tagName: String
    public let displayVersion: String
    public let buildNumber: Int?
    public let title: String
    public let releaseNotes: String
    public let ipaDownloadURL: URL
    public let releasePageURL: URL
    public let publishedAt: String?
    public let assetSizeBytes: Int?

    public init(
        tagName: String,
        displayVersion: String,
        buildNumber: Int?,
        title: String,
        releaseNotes: String,
        ipaDownloadURL: URL,
        releasePageURL: URL,
        publishedAt: String?,
        assetSizeBytes: Int?
    ) {
        self.tagName = tagName
        self.displayVersion = displayVersion
        self.buildNumber = buildNumber
        self.title = title
        self.releaseNotes = releaseNotes
        self.ipaDownloadURL = ipaDownloadURL
        self.releasePageURL = releasePageURL
        self.publishedAt = publishedAt
        self.assetSizeBytes = assetSizeBytes
    }

    public var shortLabel: String {
        if let buildNumber {
            return L10n.format("v%@ · Build %lld", displayVersion, buildNumber)
        }
        return "v\(displayVersion)"
    }
}

public enum AppVersionComparator: Sendable {
    public struct ParsedVersion: Sendable, Equatable {
        public let semantic: [Int]
        public let build: Int?
    }

    public static func parseTag(_ raw: String) -> ParsedVersion {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.lowercased().hasPrefix("v") {
            cleaned.removeFirst()
        }

        var versionPart = cleaned
        var buildNumber: Int?

        if let range = cleaned.range(of: #"(?:-b|\+)(\d+)$"#, options: .regularExpression) {
            let suffix = String(cleaned[range])
            let digits = suffix.replacingOccurrences(of: #"[^\d]"#, with: "", options: .regularExpression)
            buildNumber = Int(digits)
            versionPart = String(cleaned[..<range.lowerBound])
        }

        let parts = versionPart
            .split(separator: ".")
            .map { segment -> Int in
                let digits = segment.prefix { $0.isNumber }
                return Int(digits) ?? 0
            }

        return ParsedVersion(semantic: parts.isEmpty ? [0] : parts, build: buildNumber)
    }

    public static func isNewer(
        remoteTag: String,
        installedVersion: String,
        installedBuild: String
    ) -> Bool {
        let remote = parseTag(remoteTag)
        let local = parseTag(installedVersion)

        let maxCount = max(remote.semantic.count, local.semantic.count)
        for idx in 0..<maxCount {
            let r = idx < remote.semantic.count ? remote.semantic[idx] : 0
            let l = idx < local.semantic.count ? local.semantic[idx] : 0
            if r != l {
                return r > l
            }
        }

        if let remoteBuild = remote.build {
            let localBuild = Int(installedBuild.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            return remoteBuild > localBuild
        }
        return false
    }

    public static func shouldThrottleCheck(
        lastChecked: Date?,
        now: Date = Date(),
        interval: TimeInterval = 6 * 3600
    ) -> Bool {
        guard let lastChecked else { return false }
        let elapsed = now.timeIntervalSince(lastChecked)
        return elapsed >= 0 && elapsed < interval
    }

    public static func parseGitHubReleaseJSON(_ data: Data) throws -> AppReleaseInfo {
        struct AssetPayload: Decodable {
            let name: String
            let browser_download_url: String
            let size: Int?
        }
        struct ReleasePayload: Decodable {
            let tag_name: String
            let name: String?
            let body: String?
            let html_url: String
            let published_at: String?
            let assets: [AssetPayload]?
        }

        let decoded = try JSONDecoder().decode(ReleasePayload.self, from: data)
        guard let pageURL = URL(string: decoded.html_url) else {
            throw URLError(.badURL)
        }

        let ipaAsset = decoded.assets?.first(where: { $0.name.lowercased().hasSuffix(".ipa") })
        let downloadURL = ipaAsset.flatMap { URL(string: $0.browser_download_url) } ?? pageURL

        let parsed = parseTag(decoded.tag_name)
        let versionDisplay = parsed.semantic.map(String.init).joined(separator: ".")
        let notes = (decoded.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return AppReleaseInfo(
            tagName: decoded.tag_name,
            displayVersion: versionDisplay,
            buildNumber: parsed.build,
            title: (decoded.name ?? decoded.tag_name).trimmingCharacters(in: .whitespacesAndNewlines),
            releaseNotes: notes,
            ipaDownloadURL: downloadURL,
            releasePageURL: pageURL,
            publishedAt: decoded.published_at,
            assetSizeBytes: ipaAsset?.size
        )
    }
}

@MainActor
@Observable
public final class UpdateCheckerService {
    public static let releasesLatestEndpoint = URL(string: "https://api.github.com/repos/ilovegemini09-wq/FitTrack-iOS/releases/latest")!
    public static let sourceFeedURLString = "https://raw.githubusercontent.com/ilovegemini09-wq/FitTrack-iOS/master/source.json"
    private static let lastCheckTimestampKey = "fittrack_last_update_check_ts"
    private static let throttleSeconds: TimeInterval = 6 * 3600

    public private(set) var latestRelease: AppReleaseInfo?
    public private(set) var isUpdateAvailable: Bool = false
    public private(set) var isChecking: Bool = false
    public private(set) var statusMessage: String?
    public private(set) var lastCheckedDate: Date?

    private static let lastReleaseCacheKey = "fittrack_last_release_info_v1"

    public let installedVersion: String
    public let installedBuild: String
    private let defaults: UserDefaults
    public var onDiagnostic: (@MainActor @Sendable (DiagnosticSeverity, String, String, String, Int) -> Void)?

    public var installedDisplayVersion: String {
        L10n.format("v%@ · Build %@", installedVersion, installedBuild)
    }

    public init(bundle: Bundle = .main, defaults: UserDefaults = .standard) {
        let shortVer = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.2.0"
        let buildVer = bundle.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        self.installedVersion = shortVer
        self.installedBuild = buildVer
        self.defaults = defaults

        let savedTs = defaults.double(forKey: Self.lastCheckTimestampKey)
        if savedTs > 0 {
            self.lastCheckedDate = Date(timeIntervalSince1970: savedTs)
        }
        if let data = defaults.data(forKey: Self.lastReleaseCacheKey),
           let cached = try? JSONDecoder().decode(AppReleaseInfo.self, from: data) {
            self.latestRelease = cached
            self.isUpdateAvailable = AppVersionComparator.isNewer(
                remoteTag: cached.tagName,
                installedVersion: shortVer,
                installedBuild: buildVer
            )
        }
    }

    public var sideStoreSourceURL: URL? {
        guard let encoded = Self.sourceFeedURLString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        return URL(string: "sidestore://source?url=\(encoded)")
    }

    public var altStoreSourceURL: URL? {
        guard let encoded = Self.sourceFeedURLString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        return URL(string: "altstore://source?url=\(encoded)")
    }

    public var isSideStoreInstalled: Bool {
        guard let url = sideStoreSourceURL else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    public var isAltStoreInstalled: Bool {
        guard let url = altStoreSourceURL else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    public func checkForUpdates(force: Bool = false) async {
        guard !isChecking else { return }
        if !force && AppVersionComparator.shouldThrottleCheck(lastChecked: lastCheckedDate, interval: Self.throttleSeconds) {
            return
        }

        isChecking = true
        defer { isChecking = false }

        if force {
            statusMessage = nil
        }

        var request = URLRequest(url: Self.releasesLatestEndpoint)
        request.cachePolicy = force ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("FitTrack-iOS/\(installedVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                if force {
                    statusMessage = L10n.string("Unable to check for updates right now.")
                }
                return
            }

            if http.statusCode == 404 {
                recordCheckedNow()
                isUpdateAvailable = false
                if force {
                    statusMessage = L10n.string("No GitHub releases published yet.")
                }
                return
            }

            guard (200...299).contains(http.statusCode) else {
                if force {
                    statusMessage = L10n.format("GitHub returned status %lld. Try again later.", http.statusCode)
                }
                return
            }

            let release = try AppVersionComparator.parseGitHubReleaseJSON(data)
            recordCheckedNow()
            latestRelease = release
            if let encoded = try? JSONEncoder().encode(release) {
                defaults.set(encoded, forKey: Self.lastReleaseCacheKey)
            }

            let newer = AppVersionComparator.isNewer(
                remoteTag: release.tagName,
                installedVersion: installedVersion,
                installedBuild: installedBuild
            )
            isUpdateAvailable = newer

            if force {
                statusMessage = newer
                    ? L10n.format("Update available: %@", release.shortLabel)
                    : L10n.format("You're up to date (%@).", installedDisplayVersion)
            }
        } catch {
            onDiagnostic?(.warning, "update.error", "Update check failed: \(error.localizedDescription)", #fileID, #line)
            if force {
                statusMessage = L10n.string("Offline or unable to reach GitHub. Try again later.")
            }
        }
    }

    public func openInSideStore() {
        guard let url = sideStoreSourceURL else { return }
        UIApplication.shared.open(url)
    }

    public func openInAltStore() {
        guard let url = altStoreSourceURL else { return }
        UIApplication.shared.open(url)
    }

    public func openDownloadInSafari() {
        let target = latestRelease?.ipaDownloadURL
            ?? latestRelease?.releasePageURL
            ?? URL(string: "https://github.com/ilovegemini09-wq/FitTrack-iOS/releases/latest")!
        UIApplication.shared.open(target)
    }

    private func recordCheckedNow() {
        let now = Date()
        lastCheckedDate = now
        defaults.set(now.timeIntervalSince1970, forKey: Self.lastCheckTimestampKey)
    }
}
