import Foundation
import Observation
import os
@preconcurrency import SpotifyiOS
import UIKit

public struct SpotifyConfig: Equatable, Sendable {
    public let clientID: String
    public let redirectURL: URL

    public init(clientID: String, redirectURL: URL) {
        self.clientID = clientID
        self.redirectURL = redirectURL
    }
}

public enum SpotifyCallbackResult: Equatable, Sendable {
    case token(String)
    case error(String)
    case ignored
}

public struct SpotifyContentItemSnapshot: Identifiable, Equatable, Sendable {
    public let id: String
    public let uri: String
    public let title: String
    public let subtitle: String
    public let isPlayable: Bool
    public let isContainer: Bool

    public init(
        uri: String,
        title: String,
        subtitle: String,
        isPlayable: Bool,
        isContainer: Bool
    ) {
        self.id = uri
        self.uri = uri
        self.title = title
        self.subtitle = subtitle
        self.isPlayable = isPlayable
        self.isContainer = isContainer
    }

    public nonisolated static func deduplicate(_ items: [SpotifyContentItemSnapshot]) -> [SpotifyContentItemSnapshot] {
        var seen: Set<String> = []
        var result: [SpotifyContentItemSnapshot] = []
        result.reserveCapacity(items.count)
        for item in items {
            let trimmedURI = item.uri.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedURI.isEmpty, !seen.contains(trimmedURI) else { continue }
            seen.insert(trimmedURI)
            result.append(item)
        }
        return result
    }
}

private final class SpotifyDelegateBridge: NSObject, SPTAppRemoteDelegate, SPTAppRemotePlayerStateDelegate, @unchecked Sendable {
    weak var manager: SpotifyRemoteManager?
    weak var appRemote: SPTAppRemote?
    private let lastFetchedArtworkURI = OSAllocatedUnfairLock<String?>(initialState: nil)

    func resetArtworkCache() {
        lastFetchedArtworkURI.withLock { $0 = nil }
    }

    func appRemoteDidEstablishConnection(_ appRemote: SPTAppRemote) {
        Task { @MainActor [weak manager] in
            manager?.handleDidConnect()
        }
    }

    func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: (any Error)?) {
        let message = error?.localizedDescription
        Task { @MainActor [weak manager] in
            manager?.handleDidFailConnection(message: message)
        }
    }

    func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: (any Error)?) {
        let message = error?.localizedDescription
        Task { @MainActor [weak manager] in
            manager?.handleDidDisconnect(message: message)
        }
    }

    func playerStateDidChange(_ playerState: any SPTAppRemotePlayerState) {
        handleIncomingPlayerState(playerState)
    }

    func handleIncomingPlayerState(_ playerState: any SPTAppRemotePlayerState) {
        let uri = playerState.track.uri
        let name = playerState.track.name
        let artist = playerState.track.artist.name
        let paused = playerState.isPaused
        let positionSec = Double(max(0, playerState.playbackPosition)) / 1000.0
        let durationSec = Double(playerState.track.duration) / 1000.0
        let playbackSpeed = Double(playerState.playbackSpeed)

        let shouldFetchArtwork = !uri.isEmpty && lastFetchedArtworkURI.withLock { $0 != uri }
        if shouldFetchArtwork {
            let targetSize = CGSize(width: 160, height: 160)
            appRemote?.imageAPI?.fetchImage(forItem: playerState.track, with: targetSize) { [weak self, weak manager] result, _ in
                let fetchedImage = result as? UIImage
                if fetchedImage != nil {
                    self?.lastFetchedArtworkURI.withLock { $0 = uri }
                }
                Task { @MainActor [weak manager] in
                    manager?.updateArtwork(fetchedImage, forURI: uri)
                }
            }
        }

        Task { @MainActor [weak manager] in
            manager?.handlePlayerState(
                uri: uri,
                name: name,
                artist: artist,
                paused: paused,
                positionSec: positionSec,
                durationSec: durationSec,
                playbackSpeed: playbackSpeed
            )
        }
    }

    func fetchRecommendedContent() {
        guard let remote = appRemote, let contentAPI = remote.contentAPI else {
            Task { @MainActor [weak manager] in
                manager?.handleRecommendedContentResult([], errorMessage: L10n.string("Open Spotify to play music"))
            }
            return
        }

        contentAPI.fetchRecommendedContentItems(forType: SPTAppRemoteContentTypeFitness, flattenContainers: true) { [weak self, weak manager] fitnessResult, fitnessError in
            guard let self else { return }
            var rawItems: [any SPTAppRemoteContentItem] = []
            var snapshots: [SpotifyContentItemSnapshot] = []

            if let fitnessItems = fitnessResult as? [any SPTAppRemoteContentItem] {
                self.collectSnapshots(from: fitnessItems, snapshots: &snapshots, rawItems: &rawItems)
            }

            contentAPI.fetchRecommendedContentItems(forType: SPTAppRemoteContentTypeDefault, flattenContainers: true) { [weak self, weak manager] defaultResult, defaultError in
                guard let self else { return }
                if let defaultItems = defaultResult as? [any SPTAppRemoteContentItem] {
                    self.collectSnapshots(from: defaultItems, snapshots: &snapshots, rawItems: &rawItems)
                }

                let deduplicated = SpotifyContentItemSnapshot.deduplicate(snapshots)
                let errorMessage: String? = deduplicated.isEmpty
                    ? (defaultError?.localizedDescription ?? fitnessError?.localizedDescription)
                    : nil

                // Fetch artwork for top items synchronously from rawItems before crossing actor boundary
                var seenArtURIs: Set<String> = []
                let imageAPI = self.appRemote?.imageAPI
                let artSize = CGSize(width: 96, height: 96)
                for rawItem in rawItems {
                    let uri = rawItem.uri.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !uri.isEmpty, !seenArtURIs.contains(uri) else { continue }
                    seenArtURIs.insert(uri)
                    if seenArtURIs.count > 16 { break }
                    imageAPI?.fetchImage(forItem: rawItem, with: artSize) { [weak manager] result, _ in
                        let img = result as? UIImage
                        Task { @MainActor [weak manager] in
                            manager?.updateContentArtwork(img, forURI: uri)
                        }
                    }
                }

                Task { @MainActor [weak manager] in
                    manager?.handleRecommendedContentResult(deduplicated, errorMessage: errorMessage)
                }
            }
        }
    }

    private func collectSnapshots(
        from items: [any SPTAppRemoteContentItem],
        snapshots: inout [SpotifyContentItemSnapshot],
        rawItems: inout [any SPTAppRemoteContentItem]
    ) {
        for item in items {
            let uri = item.uri.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = (item.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let subtitle = (item.subtitle ?? item.contentDescription ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            if !uri.isEmpty && !title.isEmpty && (item.isPlayable || item.isContainer) {
                snapshots.append(
                    SpotifyContentItemSnapshot(
                        uri: uri,
                        title: title,
                        subtitle: subtitle,
                        isPlayable: item.isPlayable,
                        isContainer: item.isContainer
                    )
                )
                rawItems.append(item)
            }

            if let children = item.children, !children.isEmpty {
                collectSnapshots(from: children, snapshots: &snapshots, rawItems: &rawItems)
            }
        }
    }
}

@MainActor
@Observable
public final class SpotifyRemoteManager {
    public nonisolated static let defaultRedirectURIString = "fittrack-spotify://callback"

    public private(set) var isConfigured: Bool
    public private(set) var isConnected: Bool = false
    public private(set) var isPaused: Bool = true
    public private(set) var trackURI: String?
    public private(set) var trackName: String?
    public private(set) var artistName: String?
    public private(set) var artwork: UIImage?
    public private(set) var lastError: String?
    public var onDiagnostic: (@MainActor @Sendable (DiagnosticSeverity, String, String, String, Int) -> Void)?
    public private(set) var hasSavedToken: Bool
    public private(set) var playbackTimeline: PlaybackTimelineSnapshot = .idle()
    public private(set) var recommendedItems: [SpotifyContentItemSnapshot] = []
    public private(set) var contentArtworkByURI: [String: UIImage] = [:]
    public private(set) var isLoadingContent: Bool = false
    public private(set) var contentError: String?
    public var onTrackMetadataChanged: (@MainActor (_ trackKey: String, _ artist: String, _ title: String) -> Void)?

    public var hasTrack: Bool {
        guard let trackName, !trackName.isEmpty else { return false }
        return true
    }

    private static let tokenSavedAtKey = "fittrack_spotify_token_saved_at_v1"
    private static let tokenMaxAgeSeconds: TimeInterval = 55 * 60
    private static let maxContentArtworkEntries = 50

    private let config: SpotifyConfig?
    private let delegateBridge = SpotifyDelegateBridge()
    private var appRemote: SPTAppRemote?
    private var shouldReauthorizeOnNextTap = false
    private var isConnecting = false

    private func validSavedToken() -> String? {
        guard let token = KeychainHelper.read(account: KeychainHelper.spotifyAccessTokenAccount) else {
            return nil
        }
        let savedAt = UserDefaults.standard.double(forKey: Self.tokenSavedAtKey)
        if savedAt > 0, Date().timeIntervalSince1970 - savedAt > Self.tokenMaxAgeSeconds {
            clearSavedToken()
            shouldReauthorizeOnNextTap = true
            return nil
        }
        return token
    }

    private func clearSavedToken() {
        KeychainHelper.delete(account: KeychainHelper.spotifyAccessTokenAccount)
        UserDefaults.standard.removeObject(forKey: Self.tokenSavedAtKey)
        hasSavedToken = false
    }

    public init(config: SpotifyConfig? = SpotifyRemoteManager.loadConfig()) {
        self.config = config
        self.isConfigured = config != nil
        let savedToken = KeychainHelper.read(account: KeychainHelper.spotifyAccessTokenAccount)
        self.hasSavedToken = savedToken != nil

        delegateBridge.manager = self

        if let config {
            let sptConfig = SPTConfiguration(clientID: config.clientID, redirectURL: config.redirectURL)
            sptConfig.playURI = ""
            let params = SPTAppRemoteConnectionParams(
                accessToken: savedToken,
                defaultImageSize: CGSize(width: 160, height: 160),
                imageFormat: .PNG
            )
            let remote = SPTAppRemote(configuration: sptConfig, connectionParameters: params, logLevel: .error)
            remote.delegate = delegateBridge
            delegateBridge.appRemote = remote
            self.appRemote = remote
        }
    }

    public nonisolated static func loadConfig(
        fromPlistPath path: String? = Bundle.main.path(forResource: "SpotifyConfig", ofType: "plist")
    ) -> SpotifyConfig? {
        guard let path,
              let dict = NSDictionary(contentsOfFile: path),
              let rawClientID = dict["SPOTIFY_CLIENT_ID"] as? String else {
            return nil
        }

        let clientID = rawClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clientID.isEmpty, !clientID.contains("YOUR_SPOTIFY") else {
            return nil
        }

        let rawRedirect = (dict["SPOTIFY_REDIRECT_URI"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let redirectString = (rawRedirect?.isEmpty == false) ? rawRedirect! : defaultRedirectURIString
        guard let redirectURL = URL(string: redirectString) else {
            return nil
        }

        return SpotifyConfig(clientID: clientID, redirectURL: redirectURL)
    }

    public nonisolated static func parseCallbackParameters(
        _ params: [String: String]?,
        accessTokenKey: String = SPTAppRemoteAccessTokenKey,
        errorDescriptionKey: String = SPTAppRemoteErrorDescriptionKey
    ) -> SpotifyCallbackResult {
        guard let params else { return .ignored }
        if let token = params[accessTokenKey]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !token.isEmpty {
            return .token(token)
        }
        if let err = params[errorDescriptionKey]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !err.isEmpty {
            return .error(err)
        }
        return .ignored
    }

    // MARK: - Connection Lifecycle

    public func connect() {
        guard isConfigured, let appRemote, !isConnecting else { return }
        lastError = nil

        if appRemote.isConnected {
            isConnected = true
            subscribeToPlayerState()
            return
        }

        if let token = validSavedToken(),
           !shouldReauthorizeOnNextTap {
            isConnecting = true
            appRemote.connectionParameters.accessToken = token
            appRemote.connect()
        } else {
            shouldReauthorizeOnNextTap = false
            isConnecting = true
            appRemote.authorizeAndPlayURI("") { [weak self] launched in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if !launched {
                        self.isConnecting = false
                        self.lastError = L10n.string("Open Spotify to play music")
                    }
                }
            }
        }
    }

    public func reconnectSilentlyIfAuthorized() {
        guard isConfigured, let appRemote, !appRemote.isConnected, !isConnecting, !shouldReauthorizeOnNextTap else { return }
        guard let token = validSavedToken() else {
            hasSavedToken = false
            return
        }
        hasSavedToken = true
        isConnecting = true
        appRemote.connectionParameters.accessToken = token
        appRemote.connect()
    }

    public func disconnect() {
        isConnecting = false
        isLoadingContent = false
        delegateBridge.resetArtworkCache()
        contentArtworkByURI.removeAll()
        guard let appRemote, appRemote.isConnected else {
            isConnected = false
            freezeTimeline()
            return
        }
        appRemote.playerAPI?.unsubscribe(toPlayerState: nil)
        appRemote.disconnect()
        isConnected = false
        freezeTimeline()
    }

    @discardableResult
    public func handleOpenURL(_ url: URL) -> Bool {
        guard let config,
              url.scheme?.lowercased() == config.redirectURL.scheme?.lowercased(),
              let appRemote else {
            return false
        }

        let params = appRemote.authorizationParameters(from: url)
        switch Self.parseCallbackParameters(params) {
        case .token(let token):
            let saved = KeychainHelper.save(account: KeychainHelper.spotifyAccessTokenAccount, value: token)
            hasSavedToken = saved
            if saved {
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.tokenSavedAtKey)
            }
            shouldReauthorizeOnNextTap = false
            lastError = nil
            isConnecting = true
            appRemote.connectionParameters.accessToken = token
            appRemote.connect()
            return true
        case .error(let message):
            isConnecting = false
            lastError = message
            shouldReauthorizeOnNextTap = true
            return true
        case .ignored:
            return false
        }
    }

    // MARK: - Playback Controls

    public func togglePlayPause() {
        guard let playerAPI = appRemote?.playerAPI, isConnected else {
            connect()
            return
        }
        let now = Date()
        let currentPos = playbackTimeline.interpolatedPosition(at: now)
        if isPaused {
            isPaused = false
            playbackTimeline = PlaybackTimelineSnapshot(
                trackKey: playbackTimeline.trackKey,
                basePositionSec: currentPos,
                durationSec: playbackTimeline.durationSec,
                playbackRate: 1.0,
                referenceDate: now,
                isPlaying: true
            )
            playerAPI.resume { [weak self] _, error in
                guard error != nil else { return }
                Task { @MainActor [weak self] in
                    self?.isPaused = true
                    self?.freezeTimeline()
                }
            }
        } else {
            isPaused = true
            playbackTimeline = PlaybackTimelineSnapshot(
                trackKey: playbackTimeline.trackKey,
                basePositionSec: currentPos,
                durationSec: playbackTimeline.durationSec,
                playbackRate: 0.0,
                referenceDate: now,
                isPlaying: false
            )
            playerAPI.pause { [weak self] _, error in
                guard error != nil else { return }
                Task { @MainActor [weak self] in
                    self?.isPaused = false
                }
            }
        }
    }

    public func skipNext() {
        guard let playerAPI = appRemote?.playerAPI, isConnected else {
            connect()
            return
        }
        playerAPI.skip(toNext: nil)
    }

    public func skipPrevious() {
        guard let playerAPI = appRemote?.playerAPI, isConnected else {
            connect()
            return
        }
        playerAPI.skip(toPrevious: nil)
    }

    public func fetchRecommendedContent() {
        guard isConnected else {
            contentError = L10n.string("Open Spotify to play music")
            isLoadingContent = false
            return
        }
        isLoadingContent = true
        contentError = nil
        delegateBridge.fetchRecommendedContent()
    }

    public func playURI(_ uri: String) {
        guard let playerAPI = appRemote?.playerAPI, isConnected else {
            connect()
            return
        }
        playerAPI.play(uri, callback: nil)
    }

    // MARK: - Delegate Callbacks

    fileprivate func handleDidConnect() {
        isConnecting = false
        isConnected = true
        shouldReauthorizeOnNextTap = false
        lastError = nil
        subscribeToPlayerState()
    }

    fileprivate func handleDidFailConnection(message: String?) {
        isConnecting = false
        isConnected = false
        isLoadingContent = false
        shouldReauthorizeOnNextTap = true
        clearSavedToken()
        lastError = message
        if let message, !message.isEmpty {
            onDiagnostic?(.warning, "spotify.warning", "Spotify connection failed: \(message)", #fileID, #line)
        }
    }

    fileprivate func handleDidDisconnect(message: String?) {
        isConnecting = false
        isConnected = false
        isLoadingContent = false
        delegateBridge.resetArtworkCache()
        contentArtworkByURI.removeAll()
        freezeTimeline()
        if let message, !message.isEmpty {
            lastError = message
            onDiagnostic?(.warning, "spotify.warning", "Spotify disconnected: \(message)", #fileID, #line)
        }
    }

    fileprivate func handlePlayerState(
        uri: String,
        name: String,
        artist: String,
        paused: Bool,
        positionSec: TimeInterval,
        durationSec: TimeInterval,
        playbackSpeed: Double
    ) {
        let normalizedURI = uri.isEmpty ? nil : uri
        let trackChanged = (trackURI != normalizedURI)
        if trackChanged {
            artwork = nil
        }
        trackURI = normalizedURI
        trackName = name.isEmpty ? nil : name
        artistName = artist.isEmpty ? nil : artist
        isPaused = paused

        let effectiveRate = paused ? 0.0 : (playbackSpeed > 0 ? playbackSpeed : 1.0)
        playbackTimeline = PlaybackTimelineSnapshot(
            trackKey: normalizedURI ?? "",
            basePositionSec: positionSec,
            durationSec: durationSec,
            playbackRate: effectiveRate,
            referenceDate: Date(),
            isPlaying: !paused
        )

        if trackChanged, let normalizedURI, !name.isEmpty {
            onTrackMetadataChanged?(normalizedURI, artist, name)
        }
    }

    private func freezeTimeline() {
        let now = Date()
        playbackTimeline = PlaybackTimelineSnapshot(
            trackKey: playbackTimeline.trackKey,
            basePositionSec: playbackTimeline.interpolatedPosition(at: now),
            durationSec: playbackTimeline.durationSec,
            playbackRate: 0.0,
            referenceDate: now,
            isPlaying: false
        )
    }

    fileprivate func updateArtwork(_ image: UIImage?, forURI uri: String) {
        guard trackURI == nil || trackURI == uri else { return }
        artwork = image
    }

    fileprivate func handleRecommendedContentResult(_ items: [SpotifyContentItemSnapshot], errorMessage: String?) {
        recommendedItems = items
        contentError = errorMessage
        isLoadingContent = false
    }

    fileprivate func updateContentArtwork(_ image: UIImage?, forURI uri: String) {
        guard let image else { return }
        if contentArtworkByURI.count >= Self.maxContentArtworkEntries && contentArtworkByURI[uri] == nil {
            contentArtworkByURI.removeAll()
        }
        contentArtworkByURI[uri] = image
    }

    private func subscribeToPlayerState() {
        guard let playerAPI = appRemote?.playerAPI else { return }
        playerAPI.delegate = delegateBridge
        playerAPI.subscribe { [weak self] result, error in
            if let error {
                let message = error.localizedDescription
                Task { @MainActor [weak self] in
                    self?.lastError = message
                }
                return
            }
            if let state = result as? any SPTAppRemotePlayerState {
                self?.delegateBridge.handleIncomingPlayerState(state)
            }
        }
    }
}
