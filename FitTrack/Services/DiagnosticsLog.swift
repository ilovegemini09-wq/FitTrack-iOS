import Foundation
import Observation

public struct DiagnosticEntry: Identifiable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let source: String
    public let message: String

    public init(id: UUID = UUID(), timestamp: Date = Date(), source: String, message: String) {
        self.id = id
        self.timestamp = timestamp
        self.source = source
        self.message = message
    }
}

@MainActor
@Observable
public final class DiagnosticsLog {
    public private(set) var entries: [DiagnosticEntry] = []
    public var onRecord: (@MainActor (DiagnosticEntry) -> Void)?

    public init() {}

    public func record(source: String, message: String) {
        let entry = DiagnosticEntry(source: source, message: message)
        entries.insert(entry, at: 0)
        if entries.count > 100 {
            entries.removeLast(entries.count - 100)
        }
        onRecord?(entry)
    }

    public func clear() {
        entries.removeAll()
    }
}
