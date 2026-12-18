import Foundation
import Observation

public enum DiagnosticSeverity: String, Codable, Equatable, Sendable {
    case info
    case warning
    case error

    public static func infer(fromSource source: String) -> DiagnosticSeverity {
        if source.contains(".error")
            || source == "firestore.push"
            || source == "firestore.push.pedometer"
            || source == "firestore.payload_limit"
            || source.hasPrefix("firestore.listener.") {
            return .error
        }
        if source.contains(".warning") || source.hasPrefix("metrickit.") {
            return .warning
        }
        return .info
    }
}

public enum DiagnosticSanitizer: Sendable {
    public static func sanitize(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var result = text
        let replacements: [(pattern: String, template: String)] = [
            // Emails
            (#"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, "[redacted-email]"),
            // Bearer tokens
            (#"(?i)bearer\s+[A-Za-z0-9\-._~+/]+=*"#, "Bearer [redacted-token]"),
            // JWTs
            (#"eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}"#, "[redacted-jwt]"),
            // Google / OpenAI API keys
            (#"AIza[0-9A-Za-z\-_]{20,}"#, "[redacted-key]"),
            (#"sk-[0-9A-Za-z\-_]{16,}"#, "[redacted-key]"),
            // Generic key/token/secret/password assignments
            (#"(?i)(api[_-]?key|access[_-]?token|refresh[_-]?token|secret|password)\s*[:=]\s*[^\s,;\"']+"#, "$1=[redacted-key]"),
        ]
        for (pattern, template) in replacements {
            result = result.replacingOccurrences(
                of: pattern,
                with: template,
                options: .regularExpression
            )
        }
        return result
    }
}

public struct DiagnosticEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let sessionID: String
    public let severity: DiagnosticSeverity
    public let source: String
    public let message: String
    public let file: String?
    public let line: Int?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        sessionID: String = "",
        severity: DiagnosticSeverity? = nil,
        source: String,
        message: String,
        file: String? = nil,
        line: Int? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.sessionID = sessionID
        self.severity = severity ?? DiagnosticSeverity.infer(fromSource: source)
        self.source = source
        self.message = message
        self.file = file
        self.line = line
    }

    public var locationLabel: String? {
        guard let file, !file.isEmpty, let line, line > 0 else { return nil }
        return "\(file):\(line)"
    }
}

@MainActor
@Observable
public final class DiagnosticsLog {
    public private(set) var entries: [DiagnosticEntry] = []
    public let sessionID: String
    public var onRecord: (@MainActor (DiagnosticEntry) -> Void)?

    private let storageURL: URL?
    private let maxEntries: Int
    private var pendingPersistTask: Task<Void, Never>?

    public var totalErrorCount: Int {
        entries.reduce(0) { $0 + ($1.severity == .error ? 1 : 0) }
    }

    public var currentSessionErrorCount: Int {
        entries.reduce(0) { $0 + ($1.severity == .error && $1.sessionID == sessionID ? 1 : 0) }
    }

    public var errorEntries: [DiagnosticEntry] {
        entries.filter { $0.severity == .error }
    }

    public init(
        storageURL: URL? = nil,
        maxEntries: Int = 250,
        sessionID: String = String(UUID().uuidString.prefix(8))
    ) {
        self.storageURL = storageURL
        self.maxEntries = max(1, maxEntries)
        self.sessionID = sessionID
        if let storageURL {
            self.entries = Self.loadFromDisk(at: storageURL, maxEntries: self.maxEntries)
        }
    }

    public func record(
        source: String,
        message: String,
        severity: DiagnosticSeverity? = nil,
        file: String = #fileID,
        line: Int = #line
    ) {
        let sanitizedMessage = DiagnosticSanitizer.sanitize(message)
        let resolvedSeverity = severity ?? DiagnosticSeverity.infer(fromSource: source)
        let fileBasename = (file as NSString).lastPathComponent
        let entry = DiagnosticEntry(
            sessionID: sessionID,
            severity: resolvedSeverity,
            source: source,
            message: sanitizedMessage,
            file: fileBasename.isEmpty ? nil : fileBasename,
            line: line > 0 ? line : nil
        )
        entries.insert(entry, at: 0)
        if entries.count > maxEntries {
            entries.removeLast(entries.count - maxEntries)
        }
        onRecord?(entry)
        schedulePersist(immediate: resolvedSeverity == .error)
    }

    public func flushToDisk() {
        pendingPersistTask?.cancel()
        pendingPersistTask = nil
        guard let storageURL else { return }
        Self.writeToDisk(entries, at: storageURL)
    }

    public func clear() {
        pendingPersistTask?.cancel()
        pendingPersistTask = nil
        entries.removeAll()
        if let storageURL {
            try? FileManager.default.removeItem(at: storageURL)
        }
    }

    private func schedulePersist(immediate: Bool) {
        guard storageURL != nil else { return }
        if immediate {
            flushToDisk()
            return
        }
        pendingPersistTask?.cancel()
        pendingPersistTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.flushToDisk()
        }
    }

    private static func loadFromDisk(at url: URL, maxEntries: Int) -> [DiagnosticEntry] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode([DiagnosticEntry].self, from: data)
            if decoded.count > maxEntries {
                return Array(decoded.prefix(maxEntries))
            }
            return decoded
        } catch {
            // Silently ignore corrupt/unreadable log files so logging never triggers recursive errors.
            return []
        }
    }

    private static func writeToDisk(_ entries: [DiagnosticEntry], at url: URL) {
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
