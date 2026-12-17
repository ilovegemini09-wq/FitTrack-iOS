@preconcurrency import AVFoundation
import Foundation
@preconcurrency import MediaPlayer
import Observation
import SwiftUI
import UIKit

public enum MusicAppShortcut: String, CaseIterable, Identifiable, Hashable, Sendable {
    case youtubeMusic
    case spotify
    case appleMusic

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .youtubeMusic: return L10n.string("YouTube Music")
        case .spotify: return L10n.string("Spotify")
        case .appleMusic: return L10n.string("Apple Music")
        }
    }

    public var shortLabel: String {
        switch self {
        case .youtubeMusic: return L10n.string("YT Music")
        case .spotify: return L10n.string("Spotify")
        case .appleMusic: return L10n.string("Apple Music")
        }
    }

    public var urlScheme: String {
        switch self {
        case .youtubeMusic: return "youtubemusic"
        case .spotify: return "spotify"
        case .appleMusic: return "music"
        }
    }

    public var appURL: URL {
        switch self {
        case .youtubeMusic: return URL(string: "youtubemusic://")!
        case .spotify: return URL(string: "spotify://")!
        case .appleMusic: return URL(string: "music://")!
        }
    }

    public var fallbackWebURL: URL {
        switch self {
        case .youtubeMusic: return URL(string: "https://music.youtube.com")!
        case .spotify: return URL(string: "https://open.spotify.com")!
        case .appleMusic: return URL(string: "https://music.apple.com")!
        }
    }

    public var symbolName: String {
        switch self {
        case .youtubeMusic: return "play.circle.fill"
        case .spotify: return "waveform.circle.fill"
        case .appleMusic: return "music.note"
        }
    }

    public var accentHex: UInt32 {
        switch self {
        case .youtubeMusic: return 0xFF0033
        case .spotify: return 0x1DB954
        case .appleMusic: return 0xFA243C
        }
    }

    public static func resolveVisibleShortcuts(canOpenURL: (URL) -> Bool) -> [MusicAppShortcut] {
        let installed = Self.allCases.filter { canOpenURL($0.appURL) }
        return installed.isEmpty ? Self.allCases : installed
    }
}

public enum AudioOutputCategory: String, Equatable, Sendable {
    case airPods
    case bluetooth
    case wiredHeadphones
    case airPlay
    case speaker
    case other

    public var symbolName: String {
        switch self {
        case .airPods: return "airpodspro"
        case .bluetooth, .wiredHeadphones: return "headphones"
        case .airPlay: return "airplayaudio"
        case .speaker: return "speaker.wave.2.fill"
        case .other: return "hifispeaker.fill"
        }
    }

    public static func categorize(portType: AVAudioSession.Port, portName: String) -> AudioOutputCategory {
        if portName.localizedCaseInsensitiveContains("airpods") {
            return .airPods
        }
        switch portType {
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE:
            return .bluetooth
        case .headphones, .headsetMic, .usbAudio:
            return .wiredHeadphones
        case .airPlay:
            return .airPlay
        case .builtInSpeaker, .builtInReceiver:
            return .speaker
        default:
            return .other
        }
    }
}

public enum ActiveMusicSource: String, Equatable, Sendable {
    case spotify
    case appleMusic
    case unknownExternal
    case none
}

public enum WorkoutMusicBrowseMode: String, Equatable, Sendable {
    case spotifyLibrary
    case appleMusicLibrary
    case hidden
}

public enum WorkoutMusicDisplayMode: String, Equatable, Sendable {
    case appleMusicPlaying
    case externalAudioPlaying
    case appleMusicPaused
    case idle

    public static func resolve(
        isAuthorized: Bool,
        isAppleMusicPlaying: Bool,
        hasAppleMusicTrack: Bool,
        isOtherAudioPlaying: Bool
    ) -> WorkoutMusicDisplayMode {
        if isAuthorized && isAppleMusicPlaying && hasAppleMusicTrack {
            return .appleMusicPlaying
        }
        if isOtherAudioPlaying {
            return .externalAudioPlaying
        }
        if isAuthorized && hasAppleMusicTrack {
            return .appleMusicPaused
        }
        return .idle
    }
}

public struct MusicTrackSnapshot: Equatable, Sendable {
    public let persistentID: UInt64
    public let title: String
    public let artist: String
    public let albumTitle: String?

    public init(
        persistentID: UInt64,
        title: String,
        artist: String,
        albumTitle: String? = nil
    ) {
        self.persistentID = persistentID
        self.title = title
        self.artist = artist
        self.albumTitle = albumTitle
    }
}

@MainActor
@Observable
public final class WorkoutMusicManager {
    public nonisolated static let previousTrackRestartThreshold: TimeInterval = 3.0

    public var isBarEnabled: Bool {
        didSet {
            persistence.saveWorkoutMusicBarEnabled(isBarEnabled)
        }
    }

    public var isExpanded: Bool {
        didSet {
            persistence.saveWorkoutMusicBarExpanded(isExpanded)
        }
    }

    public let spotify: SpotifyRemoteManager

    public private(set) var authorizationStatus: MPMediaLibraryAuthorizationStatus
    public private(set) var currentTrack: MusicTrackSnapshot?
    public private(set) var currentArtwork: UIImage?
    public private(set) var playbackState: MPMusicPlaybackState = .stopped
    public private(set) var isOtherAudioPlaying: Bool = false
    public private(set) var outputRouteName: String
    public private(set) var outputCategory: AudioOutputCategory = .speaker
    public private(set) var visibleShortcuts: [MusicAppShortcut] = MusicAppShortcut.allCases
    public private(set) var lastAppShortcut: MusicAppShortcut?
    public private(set) var isAppleMusicInstalled: Bool = false
    public private(set) var currentBeatProfile: TrackBeatProfile = .defaultFallback

    public var isAppleMusicAuthorized: Bool {
        authorizationStatus == .authorized
    }

    public var isAppleMusicPlaying: Bool {
        playbackState == .playing
    }

    public var playbackTimeline: PlaybackTimelineSnapshot {
        switch activeSource {
        case .spotify:
            return spotify.playbackTimeline
        case .appleMusic:
            return appleMusicTimeline
        case .unknownExternal:
            return externalFallbackTimeline
        case .none:
            return .idle()
        }
    }

    public var activeSource: ActiveMusicSource {
        Self.resolveActiveSource(
            isSpotifyConnected: spotify.isConnected,
            hasSpotifyTrack: spotify.hasTrack,
            isAppleMusicAuthorized: isAppleMusicAuthorized,
            isAppleMusicPlaying: isAppleMusicPlaying,
            hasAppleMusicTrack: currentTrack != nil,
            isOtherAudioPlaying: isOtherAudioPlaying
        )
    }

    public var browseMode: WorkoutMusicBrowseMode {
        Self.resolveBrowseMode(
            activeSource: activeSource,
            isSpotifyConnected: spotify.isConnected,
            isAppleMusicInstalled: isAppleMusicInstalled
        )
    }

    public var displayMode: WorkoutMusicDisplayMode {
        WorkoutMusicDisplayMode.resolve(
            isAuthorized: isAppleMusicAuthorized,
            isAppleMusicPlaying: isAppleMusicPlaying,
            hasAppleMusicTrack: currentTrack != nil,
            isOtherAudioPlaying: isOtherAudioPlaying
        )
    }

    public var canControlPlayback: Bool {
        activeSource == .spotify || activeSource == .appleMusic
    }

    public var isPlaying: Bool {
        switch activeSource {
        case .spotify:
            return !spotify.isPaused
        case .appleMusic:
            return isAppleMusicPlaying
        case .unknownExternal:
            return true
        case .none:
            return false
        }
    }

    public var nowPlayingTitle: String {
        switch activeSource {
        case .spotify:
            return spotify.trackName ?? L10n.string("Spotify")
        case .appleMusic:
            return currentTrack?.title ?? L10n.string("Apple Music")
        case .unknownExternal:
            if let shortcut = lastAppShortcut {
                return L10n.format("Playing in %@", shortcut.displayName)
            }
            return L10n.string("External Audio Playing")
        case .none:
            return L10n.string("Nothing playing")
        }
    }

    public var nowPlayingSubtitle: String {
        switch activeSource {
        case .spotify:
            let artist = spotify.artistName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return artist.isEmpty ? L10n.string("Spotify") : "\(artist) · \(L10n.string("Spotify"))"
        case .appleMusic:
            let artist = currentTrack?.artist.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return artist.isEmpty ? L10n.string("Apple Music") : "\(artist) · \(L10n.string("Apple Music"))"
        case .unknownExternal:
            if spotify.isConfigured && !spotify.isConnected {
                return L10n.string("Tap to connect Spotify")
            }
            return outputRouteName
        case .none:
            if spotify.isConfigured && !spotify.isConnected {
                return L10n.string("Tap to connect Spotify")
            }
            return outputRouteName
        }
    }

    public var nowPlayingArtwork: UIImage? {
        switch activeSource {
        case .spotify:
            return spotify.artwork
        case .appleMusic:
            return currentArtwork
        case .unknownExternal, .none:
            return nil
        }
    }

    public var sourceLogoShortcut: MusicAppShortcut? {
        switch activeSource {
        case .spotify:
            return .spotify
        case .appleMusic:
            return .appleMusic
        case .unknownExternal:
            return lastAppShortcut ?? (visibleShortcuts.contains(.spotify) ? .spotify : nil)
        case .none:
            return nil
        }
    }

    private let persistence: LocalPersistence
    private let beatService: TrackBeatAnalysisService
    private var isMonitoring = false
    private var cachedArtworkPersistentID: UInt64?
    private var appleMusicTimeline: PlaybackTimelineSnapshot = .idle()
    private var externalFallbackTimeline = PlaybackTimelineSnapshot(
        trackKey: "external",
        basePositionSec: 0,
        durationSec: 0,
        playbackRate: 1.0,
        referenceDate: Date(),
        isPlaying: true
    )
    private var activeBeatLookupKey: String?
    nonisolated(unsafe) private var beatLookupTask: Task<Void, Never>?
    nonisolated(unsafe) private var notificationTokens: [NSObjectProtocol] = []
    nonisolated(unsafe) private var isGeneratingAppleMusicNotifications = false

    public init(
        persistence: LocalPersistence,
        spotify: SpotifyRemoteManager? = nil,
        beatService: TrackBeatAnalysisService = TrackBeatAnalysisService()
    ) {
        self.persistence = persistence
        self.spotify = spotify ?? SpotifyRemoteManager()
        self.beatService = beatService
        self.isBarEnabled = persistence.loadWorkoutMusicBarEnabled()
        self.isExpanded = persistence.loadWorkoutMusicBarExpanded()
        self.authorizationStatus = MPMediaLibrary.authorizationStatus()
        self.outputRouteName = L10n.string("Speaker")
        if let rawShortcut = persistence.loadLastMusicAppShortcut() {
            self.lastAppShortcut = MusicAppShortcut(rawValue: rawShortcut)
        }
        self.spotify.onTrackMetadataChanged = { [weak self] uri, artist, title in
            self?.resolveBeatProfileIfNeeded(trackKey: uri, artist: artist, title: title)
        }
        refreshAudioSessionState()
        refreshVisibleShortcuts()
    }

    deinit {
        beatLookupTask?.cancel()
        if isGeneratingAppleMusicNotifications {
            isGeneratingAppleMusicNotifications = false
            MPMusicPlayerController.systemMusicPlayer.endGeneratingPlaybackNotifications()
        }
        let tokens = notificationTokens
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    public nonisolated static func resolveActiveSource(
        isSpotifyConnected: Bool,
        hasSpotifyTrack: Bool,
        isAppleMusicAuthorized: Bool,
        isAppleMusicPlaying: Bool,
        hasAppleMusicTrack: Bool,
        isOtherAudioPlaying: Bool
    ) -> ActiveMusicSource {
        if isSpotifyConnected && hasSpotifyTrack {
            return .spotify
        }
        if isAppleMusicAuthorized && isAppleMusicPlaying && hasAppleMusicTrack {
            return .appleMusic
        }
        if isOtherAudioPlaying {
            return .unknownExternal
        }
        if isAppleMusicAuthorized && hasAppleMusicTrack {
            return .appleMusic
        }
        return .none
    }

    public nonisolated static func resolveBrowseMode(
        activeSource: ActiveMusicSource,
        isSpotifyConnected: Bool,
        isAppleMusicInstalled: Bool
    ) -> WorkoutMusicBrowseMode {
        switch activeSource {
        case .spotify:
            return .spotifyLibrary
        case .appleMusic:
            return isAppleMusicInstalled ? .appleMusicLibrary : .hidden
        case .unknownExternal, .none:
            if isSpotifyConnected {
                return .spotifyLibrary
            }
            return isAppleMusicInstalled ? .appleMusicLibrary : .hidden
        }
    }

    public nonisolated static func shouldRestartCurrentTrack(playbackTime: TimeInterval) -> Bool {
        playbackTime.isFinite && playbackTime > previousTrackRestartThreshold
    }

    public func startMonitoring() {
        guard !isMonitoring else { return }
        isMonitoring = true
        refreshState()
        spotify.reconnectSilentlyIfAuthorized()

        if isAppleMusicAuthorized && !isGeneratingAppleMusicNotifications {
            isGeneratingAppleMusicNotifications = true
            MPMusicPlayerController.systemMusicPlayer.beginGeneratingPlaybackNotifications()
        }

        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            .MPMusicPlayerControllerNowPlayingItemDidChange,
            .MPMusicPlayerControllerPlaybackStateDidChange,
            AVAudioSession.routeChangeNotification,
            AVAudioSession.silenceSecondaryAudioHintNotification
        ]

        notificationTokens = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshState()
                }
            }
        }
    }

    public func stopMonitoring() {
        guard isMonitoring else { return }
        isMonitoring = false

        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
        notificationTokens.removeAll()

        if isGeneratingAppleMusicNotifications {
            isGeneratingAppleMusicNotifications = false
            MPMusicPlayerController.systemMusicPlayer.endGeneratingPlaybackNotifications()
        }
        beatLookupTask?.cancel()
        beatLookupTask = nil
    }

    public func refreshState() {
        authorizationStatus = MPMediaLibrary.authorizationStatus()
        refreshAudioSessionState()
        refreshAppleMusicState()
    }

    public func requestAppleMusicAccess() async -> MPMediaLibraryAuthorizationStatus {
        let status = await withCheckedContinuation { continuation in
            MPMediaLibrary.requestAuthorization { result in
                continuation.resume(returning: result)
            }
        }
        authorizationStatus = status
        if status == .authorized && isMonitoring && !isGeneratingAppleMusicNotifications {
            isGeneratingAppleMusicNotifications = true
            MPMusicPlayerController.systemMusicPlayer.beginGeneratingPlaybackNotifications()
        }
        refreshVisibleShortcuts()
        refreshState()
        return status
    }

    public func togglePlayPause() {
        switch activeSource {
        case .spotify:
            spotify.togglePlayPause()
        case .appleMusic:
            let player = MPMusicPlayerController.systemMusicPlayer
            if player.playbackState == .playing {
                player.pause()
            } else {
                player.play()
            }
            refreshState()
        case .unknownExternal, .none:
            if spotify.isConfigured && !spotify.isConnected {
                spotify.connect()
            }
        }
    }

    public func skipNext() {
        switch activeSource {
        case .spotify:
            spotify.skipNext()
        case .appleMusic:
            MPMusicPlayerController.systemMusicPlayer.skipToNextItem()
            refreshAppleMusicState()
        case .unknownExternal, .none:
            break
        }
    }

    public func skipPrevious() {
        switch activeSource {
        case .spotify:
            spotify.skipPrevious()
        case .appleMusic:
            let player = MPMusicPlayerController.systemMusicPlayer
            if Self.shouldRestartCurrentTrack(playbackTime: player.currentPlaybackTime) {
                player.skipToBeginning()
            } else {
                player.skipToPreviousItem()
            }
            refreshAppleMusicState()
        case .unknownExternal, .none:
            break
        }
    }

    public func playPickedCollection(_ collection: MPMediaItemCollection) {
        let player = MPMusicPlayerController.systemMusicPlayer
        player.setQueue(with: collection)
        player.prepareToPlay()
        player.play()
        refreshState()
    }

    public func openMusicApp(_ shortcut: MusicAppShortcut) {
        lastAppShortcut = shortcut
        persistence.saveLastMusicAppShortcut(shortcut.rawValue)
        if UIApplication.shared.canOpenURL(shortcut.appURL) {
            UIApplication.shared.open(shortcut.appURL)
        } else {
            UIApplication.shared.open(shortcut.fallbackWebURL)
        }
    }

    // MARK: - Private Helpers

    private func refreshVisibleShortcuts() {
        isAppleMusicInstalled = UIApplication.shared.canOpenURL(MusicAppShortcut.appleMusic.appURL)
        visibleShortcuts = MusicAppShortcut.resolveVisibleShortcuts { url in
            UIApplication.shared.canOpenURL(url)
        }
    }

    private func refreshAudioSessionState() {
        let session = AVAudioSession.sharedInstance()
        isOtherAudioPlaying = session.isOtherAudioPlaying

        if let output = session.currentRoute.outputs.first {
            let category = AudioOutputCategory.categorize(portType: output.portType, portName: output.portName)
            outputCategory = category
            if category == .speaker {
                outputRouteName = L10n.string("Speaker")
            } else {
                let trimmed = output.portName.trimmingCharacters(in: .whitespacesAndNewlines)
                outputRouteName = trimmed.isEmpty ? L10n.string("Audio Output") : trimmed
            }
        } else {
            outputCategory = .speaker
            outputRouteName = L10n.string("Speaker")
        }
    }

    private func refreshAppleMusicState() {
        guard isAppleMusicAuthorized else {
            playbackState = .stopped
            currentTrack = nil
            currentArtwork = nil
            cachedArtworkPersistentID = nil
            appleMusicTimeline = .idle()
            return
        }

        let player = MPMusicPlayerController.systemMusicPlayer
        playbackState = player.playbackState

        guard let item = player.nowPlayingItem else {
            currentTrack = nil
            currentArtwork = nil
            cachedArtworkPersistentID = nil
            appleMusicTimeline = .idle()
            return
        }

        let title = (item.title?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? L10n.string("Apple Music")
        let artist = (item.artist?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? L10n.string("Apple Music")

        currentTrack = MusicTrackSnapshot(
            persistentID: item.persistentID,
            title: title,
            artist: artist,
            albumTitle: item.albumTitle
        )

        let rawPos = player.currentPlaybackTime
        let pos = (rawPos.isFinite && rawPos >= 0) ? rawPos : 0
        let rawDur = item.playbackDuration
        let dur = (rawDur.isFinite && rawDur > 0) ? rawDur : 0
        let rawRate = Double(player.currentPlaybackRate)
        let rate = (playbackState == .playing) ? (rawRate > 0 ? rawRate : 1.0) : 0.0
        let appleKey = "apple:\(item.persistentID)"

        appleMusicTimeline = PlaybackTimelineSnapshot(
            trackKey: appleKey,
            basePositionSec: pos,
            durationSec: dur,
            playbackRate: rate,
            referenceDate: Date(),
            isPlaying: playbackState == .playing
        )

        if activeSource == .appleMusic {
            resolveBeatProfileIfNeeded(trackKey: appleKey, artist: artist, title: title)
        }

        if cachedArtworkPersistentID != item.persistentID {
            if let img = item.artwork?.image(at: CGSize(width: 96, height: 96)) {
                cachedArtworkPersistentID = item.persistentID
                currentArtwork = img
            } else {
                currentArtwork = nil
            }
        }
    }

    private func resolveBeatProfileIfNeeded(trackKey: String, artist: String, title: String) {
        guard !trackKey.isEmpty, trackKey != activeBeatLookupKey else { return }
        activeBeatLookupKey = trackKey
        beatLookupTask?.cancel()

        currentBeatProfile = TrackBeatAnalysisService.fallbackProfile(trackKey: trackKey)
        beatLookupTask = Task { [weak self] in
            guard let self else { return }
            let fetched = await self.beatService.fetchProfile(trackKey: trackKey, artist: artist, title: title)
            guard !Task.isCancelled, self.activeBeatLookupKey == trackKey else { return }
            self.currentBeatProfile = fetched
        }
    }
}
