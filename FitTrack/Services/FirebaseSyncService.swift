@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseFirestore
import Foundation

public struct RemoteCloudDocument: Equatable, Sendable {
    public let value: String
    public let updatedAtMs: Int64?
    public let isFromCache: Bool

    public init(value: String, updatedAtMs: Int64? = nil, isFromCache: Bool = false) {
        self.value = value
        self.updatedAtMs = updatedAtMs
        self.isFromCache = isFromCache
    }
}

@MainActor
public protocol CloudSyncTransport: AnyObject {
    var isConfigured: Bool { get }
    func configureIfAvailable()
    func startAuthListener(onChange: @escaping @MainActor (String?, String?) -> Void)
    func signIn(email: String, password: String) async throws -> (uid: String, email: String?)
    func register(email: String, password: String) async throws -> (uid: String, email: String?)
    func signOut() throws
    func pushCloudData(uid: String, key: String, jsonValue: String, updatedAtMs: Int64) async throws
    func subscribeCloudData(
        uid: String,
        key: String,
        onRemoteUpdate: @escaping @MainActor (RemoteCloudDocument) -> Void,
        onError: @escaping @MainActor (String) -> Void
    )
    func stopAllSubscriptions()
}

@MainActor
public final class FirebaseSyncService: CloudSyncTransport {
    public private(set) var isConfigured: Bool = false

    nonisolated(unsafe) private var authHandle: AuthStateDidChangeListenerHandle?
    nonisolated(unsafe) private var snapshotListeners: [String: ListenerRegistration] = [:]

    public init() {}

    deinit {
        if let authHandle {
            Auth.auth().removeStateDidChangeListener(authHandle)
        }
        for (_, listener) in snapshotListeners {
            listener.remove()
        }
    }

    public func configureIfAvailable() {
        if FirebaseApp.app() != nil {
            isConfigured = true
            return
        }
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path),
              let apiKey = dict["API_KEY"] as? String,
              !apiKey.isEmpty,
              !apiKey.contains("missing") else {
            isConfigured = false
            return
        }
        FirebaseApp.configure()
        isConfigured = FirebaseApp.app() != nil
    }

    public func startAuthListener(onChange: @escaping @MainActor (String?, String?) -> Void) {
        guard isConfigured else {
            onChange(nil, nil)
            return
        }
        if let existing = authHandle {
            Auth.auth().removeStateDidChangeListener(existing)
        }
        authHandle = Self.registerAuthListener { uid, email in
            Task { @MainActor in
                onChange(uid, email)
            }
        }
    }

    private nonisolated static func registerAuthListener(
        onChange: @escaping @Sendable (String?, String?) -> Void
    ) -> AuthStateDidChangeListenerHandle {
        Auth.auth().addStateDidChangeListener { _, user in
            onChange(user?.uid, user?.email)
        }
    }

    public func signIn(email: String, password: String) async throws -> (uid: String, email: String?) {
        guard isConfigured else {
            throw NSError(domain: "FitTrackSync", code: -1, userInfo: [NSLocalizedDescriptionKey: L10n.string("Firebase is not configured in this build.")])
        }
        let result = try await Auth.auth().signIn(withEmail: email, password: password)
        return (result.user.uid, result.user.email)
    }

    public func register(email: String, password: String) async throws -> (uid: String, email: String?) {
        guard isConfigured else {
            throw NSError(domain: "FitTrackSync", code: -1, userInfo: [NSLocalizedDescriptionKey: L10n.string("Firebase is not configured in this build.")])
        }
        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        return (result.user.uid, result.user.email)
    }

    public func signOut() throws {
        guard isConfigured else { return }
        stopAllSubscriptions()
        try Auth.auth().signOut()
    }

    public func pushCloudData(uid: String, key: String, jsonValue: String) async throws {
        try await pushCloudData(
            uid: uid,
            key: key,
            jsonValue: jsonValue,
            updatedAtMs: Int64(Date().timeIntervalSince1970 * 1000.0)
        )
    }

    public func pushCloudData(uid: String, key: String, jsonValue: String, updatedAtMs: Int64) async throws {
        guard isConfigured else { return }
        let db = Firestore.firestore()
        let ref = db.collection("users").document(uid).collection("appData").document(key)
        let payload: [String: Any] = [
            "value": jsonValue,
            "updatedAt": updatedAtMs,
        ]
        try await ref.setData(payload, merge: true)
    }

    public func subscribeCloudData(
        uid: String,
        key: String,
        onRemoteUpdate: @escaping @MainActor (RemoteCloudDocument) -> Void,
        onError: @escaping @MainActor (String) -> Void
    ) {
        guard isConfigured else { return }
        snapshotListeners[key]?.remove()

        let listener = Self.registerSnapshotListener(
            uid: uid,
            key: key,
            onRemoteUpdate: { doc in
                Task { @MainActor in
                    onRemoteUpdate(doc)
                }
            },
            onError: { message in
                Task { @MainActor in
                    onError(message)
                }
            }
        )
        snapshotListeners[key] = listener
    }

    private nonisolated static func registerSnapshotListener(
        uid: String,
        key: String,
        onRemoteUpdate: @escaping @Sendable (RemoteCloudDocument) -> Void,
        onError: @escaping @Sendable (String) -> Void
    ) -> ListenerRegistration {
        let db = Firestore.firestore()
        let ref = db.collection("users").document(uid).collection("appData").document(key)
        return ref.addSnapshotListener { snapshot, error in
            if let error {
                onError(error.localizedDescription)
                return
            }
            guard let snapshot, snapshot.exists, !snapshot.metadata.hasPendingWrites else {
                return
            }
            let data = snapshot.data()
            guard let rawValue = data?["value"] as? String else {
                return
            }
            let updatedAtMs = parseUpdatedAtMs(data?["updatedAt"])
            let doc = RemoteCloudDocument(
                value: rawValue,
                updatedAtMs: updatedAtMs,
                isFromCache: snapshot.metadata.isFromCache
            )
            onRemoteUpdate(doc)
        }
    }

    private nonisolated static func parseUpdatedAtMs(_ raw: Any?) -> Int64? {
        switch raw {
        case let value as Int64:
            return value
        case let value as Int:
            return Int64(value)
        case let value as Double:
            return value.isFinite ? value.clampedInt64(min: 0, max: 9_000_000_000_000) : nil
        case let value as NSNumber:
            return value.int64Value
        default:
            return nil
        }
    }

    public func stopAllSubscriptions() {
        for (_, listener) in snapshotListeners {
            listener.remove()
        }
        snapshotListeners.removeAll()
    }

    public static func friendlyAuthError(_ error: Error) -> String {
        let message = error.localizedDescription.lowercased()
        if message.contains("invalid-credential") || message.contains("wrong password") || message.contains("user-not-found") || message.contains("malformed") {
            return L10n.string("Incorrect email or password.")
        }
        if message.contains("email-already-in-use") || message.contains("already in use") {
            return L10n.string("An account with this email already exists. Switch to Sign In.")
        }
        if message.contains("weak-password") || message.contains("at least 6") {
            return L10n.string("Password must be at least 6 characters.")
        }
        if message.contains("invalid-email") || message.contains("badly formatted") {
            return L10n.string("Please enter a valid email address.")
        }
        if message.contains("network") {
            return L10n.string("Network unavailable. Check your internet connection.")
        }
        return error.localizedDescription
    }
}
