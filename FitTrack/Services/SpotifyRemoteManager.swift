import Foundation
import Observation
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

private final class SpotifyDelegateBridge: NSObject, SPTAppRemoteDelegate, SPTAppRemotePlayerStateDelegate, @unchecked Sendable {
    weak var manager: SpotifyRemoteManager?
    weak var appRemote: SPTAppRemote?
    var lastFetchedArtworkURI: String?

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
        let uri = playerState.track.uri
        let name = playerState.track.name
        let artist = playerState.track.artist.name
        let paused = playerState.isPaused

        if !uri.isEmpty, uri != lastFetchedArtworkURI {
            lastFetchedArtworkURI = uri
            let targetSize = CGSize(width: 160, height: 160)
            appRemote?.imageAPI?.fetchImage(forItem: playerState.track, with: targetSize) { [weak manager] result, _ in
                let fetchedImage = result as? UIImage
                Task { @MainActor [weak manager] in
                    manager?.updateArtwork(fetchedImage, forURI: uri)
                }
            }
        }

        Task { @MainActor [weak manager] in
            manager?.handlePlayerState(uri: uri, name: name, artist: artist, paused: paused)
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
    public private(set) var hasSavedToken: Bool

    public var hasTrack: Bool {
        guard let trackName, !trackName.isEmpty else { return false }
        return true
    }

    private let config: SpotifyConfig?
    private let delegateBridge = SpotifyDelegateBridge()
    private var appRemote: SPTAppRemote?
    private var shouldReauthorizeOnNextTap = false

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
        guard isConfigured, let appRemote else { return }
        lastError = nil

        if appRemote.isConnected {
            isConnected = true
            subscribeToPlayerState()
            return
        }

        if let token = KeychainHelper.read(account: KeychainHelper.spotifyAccessTokenAccount),
           !shouldReauthorizeOnNextTap {
            appRemote.connectionParameters.accessToken = token
            appRemote.connect()
        } else {
            shouldReauthorizeOnNextTap = false
            appRemote.authorizeAndPlayURI("") { [weak self] launched in
                if !launched {
                    Task { @MainActor [weak self] in
                        self?.lastError = L10n.string("Open Spotify to play music")
                    }
                }
            }
        }
    }

    public func reconnectSilentlyIfAuthorized() {
        guard isConfigured, let appRemote, !appRemote.isConnected else { return }
        guard let token = KeychainHelper.read(account: KeychainHelper.spotifyAccessTokenAccount) else {
            hasSavedToken = false
            return
        }
        hasSavedToken = true
        appRemote.connectionParameters.accessToken = token
        appRemote.connect()
    }

    public func disconnect() {
        guard let appRemote, appRemote.isConnected else {
            isConnected = false
            return
        }
        appRemote.playerAPI?.unsubscribe(toPlayerState: nil)
        appRemote.disconnect()
        isConnected = false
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
            KeychainHelper.save(account: KeychainHelper.spotifyAccessTokenAccount, value: token)
            hasSavedToken = true
            shouldReauthorizeOnNextTap = false
            lastError = nil
            appRemote.connectionParameters.accessToken = token
            appRemote.connect()
            return true
        case .error(let message):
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
        if isPaused {
            playerAPI.resume(nil)
            isPaused = false
        } else {
            playerAPI.pause(nil)
            isPaused = true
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

    // MARK: - Delegate Callbacks

    fileprivate func handleDidConnect() {
        isConnected = true
        shouldReauthorizeOnNextTap = false
        lastError = nil
        subscribeToPlayerState()
    }

    fileprivate func handleDidFailConnection(message: String?) {
        isConnected = false
        shouldReauthorizeOnNextTap = true
        lastError = message
    }

    fileprivate func handleDidDisconnect(message: String?) {
        isConnected = false
        if let message, !message.isEmpty {
            lastError = message
        }
    }

    fileprivate func handlePlayerState(uri: String, name: String, artist: String, paused: Bool) {
        if trackURI != uri {
            artwork = nil
        }
        trackURI = uri.isEmpty ? nil : uri
        trackName = name.isEmpty ? nil : name
        artistName = artist.isEmpty ? nil : artist
        isPaused = paused
    }

    fileprivate func updateArtwork(_ image: UIImage?, forURI uri: String) {
        guard trackURI == nil || trackURI == uri else { return }
        artwork = image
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
                let uri = state.track.uri
                let name = state.track.name
                let artist = state.track.artist.name
                let paused = state.isPaused
                Task { @MainActor [weak self] in
                    self?.handlePlayerState(uri: uri, name: name, artist: artist, paused: paused)
                }
            }
        }
    }
}
