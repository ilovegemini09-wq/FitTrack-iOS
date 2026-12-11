import Foundation

public enum SharedAppGroup: Sendable {
    public static let canonicalIdentifier = "group.com.minh.fittrack.native"
    public static let snapshotFileName = "widget_snapshot_v1.json"
    public static let sharedDirectoryName = "FitTrackShared"

    /// Resolves candidate App Group identifiers in priority order:
    /// 1. `ALTAppGroups` in the current bundle Info.plist (injected by AltStore / SideStore)
    /// 2. `ALTAppGroups` in the enclosing host `.app` Info.plist when running inside an `.appex`
    /// 3. The canonical App Group identifier (`group.com.minh.fittrack.native`)
    public static func candidateIdentifiers(bundle: Bundle = .main) -> [String] {
        var candidates: [String] = []

        func appendFromInfoDictionary(_ info: [String: Any]?) {
            guard let groups = info?["ALTAppGroups"] as? [String] else { return }
            for raw in groups {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty && !candidates.contains(trimmed) {
                    candidates.append(trimmed)
                }
            }
        }

        appendFromInfoDictionary(bundle.infoDictionary)

        if bundle.bundleURL.pathExtension == "appex" {
            let hostAppURL = bundle.bundleURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
            if let hostBundle = Bundle(url: hostAppURL) {
                appendFromInfoDictionary(hostBundle.infoDictionary)
            }
        }

        if !candidates.contains(canonicalIdentifier) {
            candidates.append(canonicalIdentifier)
        }
        return candidates
    }

    public static func resolvedContainerURL(bundle: Bundle = .main) -> (identifier: String, url: URL)? {
        let fm = FileManager.default
        for identifier in candidateIdentifiers(bundle: bundle) {
            if let url = fm.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
                return (identifier, url)
            }
        }
        return nil
    }

    public static var resolvedGroupIdentifier: String? {
        resolvedContainerURL()?.identifier
    }

    public static var isAvailable: Bool {
        resolvedContainerURL() != nil
    }

    private static func snapshotFileURL(in baseDirectory: URL) -> URL {
        baseDirectory
            .appendingPathComponent(sharedDirectoryName, isDirectory: true)
            .appendingPathComponent(snapshotFileName, isDirectory: false)
    }

    @discardableResult
    public static func writeSnapshot(_ snapshot: WidgetSnapshot, to directoryURL: URL? = nil) -> Bool {
        guard let targetRoot = directoryURL ?? resolvedContainerURL()?.url else {
            return false
        }
        let fileURL = snapshotFileURL(in: targetRoot)
        let dirURL = fileURL.deletingLastPathComponent()
        let fm = FileManager.default
        if !fm.fileExists(atPath: dirURL.path) {
            try? fm.createDirectory(at: dirURL, withIntermediateDirectories: true)
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else {
            return false
        }
        do {
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    public static func readSnapshot(from directoryURL: URL? = nil) -> WidgetSnapshot? {
        guard let targetRoot = directoryURL ?? resolvedContainerURL()?.url else {
            return nil
        }
        let fileURL = snapshotFileURL(in: targetRoot)
        guard let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }
}
