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

    public private(set) var authorizationStatus: MPMediaLibraryAuthorizationStatus
    public private(set) var currentTrack: MusicTrackSnapshot?
    public private(set) var currentArtwork: UIImage?
    public private(set) var playbackState: MPMusicPlaybackState = .stopped
    public private(set) var isOtherAudioPlaying: Bool = false
    public private(set) var outputRouteName: String
    public private(set) var outputCategory: AudioOutputCategory = .speaker
    public private(set) var systemVolume: Float = 0.5
    public private(set) var visibleShortcuts: [MusicAppShortcut] = MusicAppShortcut.allCases

    public var isAppleMusicAuthorized: Bool {
        authorizationStatus == .authorized
    }

    public var isAppleMusicPlaying: Bool {
        playbackState == .playing
    }

    public var displayMode: WorkoutMusicDisplayMode {
        WorkoutMusicDisplayMode.resolve(
            isAuthorized: isAppleMusicAuthorized,
            isAppleMusicPlaying: isAppleMusicPlaying,
            hasAppleMusicTrack: currentTrack != nil,
            isOtherAudioPlaying: isOtherAudioPlaying
        )
    }

    private let persistence: LocalPersistence
    private var isMonitoring = false
    private var cachedArtworkPersistentID: UInt64?
    nonisolated(unsafe) private var notificationTokens: [NSObjectProtocol] = []
    nonisolated(unsafe) private var volumeObservation: NSKeyValueObservation?

    public init(persistence: LocalPersistence) {
        self.persistence = persistence
        self.isBarEnabled = persistence.loadWorkoutMusicBarEnabled()
        self.isExpanded = persistence.loadWorkoutMusicBarExpanded()
        self.authorizationStatus = MPMediaLibrary.authorizationStatus()
        self.outputRouteName = L10n.string("Speaker")
        refreshAudioSessionState()
        refreshVisibleShortcuts()
    }

    deinit {
        let tokens = notificationTokens
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
        volumeObservation?.invalidate()
    }

    public nonisolated static func shouldRestartCurrentTrack(playbackTime: TimeInterval) -> Bool {
        playbackTime.isFinite && playbackTime > previousTrackRestartThreshold
    }

    public nonisolated static func volumeSymbolName(for volume: Float) -> String {
        if volume <= 0.01 {
            return "speaker.slash.fill"
        }
        if volume < 0.34 {
            return "speaker.wave.1.fill"
        }
        if volume < 0.67 {
            return "speaker.wave.2.fill"
        }
        return "speaker.wave.3.fill"
    }

    public func startMonitoring() {
        guard !isMonitoring else { return }
        isMonitoring = true
        refreshState()

        if isAppleMusicAuthorized {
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

        let session = AVAudioSession.sharedInstance()
        volumeObservation = session.observe(\.outputVolume, options: [.initial, .new]) { [weak self] audioSession, _ in
            let nextVolume = audioSession.outputVolume
            Task { @MainActor [weak self] in
                self?.systemVolume = nextVolume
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

        volumeObservation?.invalidate()
        volumeObservation = nil

        if isAppleMusicAuthorized {
            MPMusicPlayerController.systemMusicPlayer.endGeneratingPlaybackNotifications()
        }
    }

    public func refreshState() {
        authorizationStatus = MPMediaLibrary.authorizationStatus()
        refreshVisibleShortcuts()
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
        if status == .authorized && isMonitoring {
            MPMusicPlayerController.systemMusicPlayer.beginGeneratingPlaybackNotifications()
        }
        refreshState()
        return status
    }

    public func togglePlayPause() {
        guard isAppleMusicAuthorized else { return }
        let player = MPMusicPlayerController.systemMusicPlayer
        if player.playbackState == .playing {
            player.pause()
        } else {
            player.play()
        }
        refreshState()
    }

    public func skipNext() {
        guard isAppleMusicAuthorized else { return }
        MPMusicPlayerController.systemMusicPlayer.skipToNextItem()
    }

    public func skipPrevious() {
        guard isAppleMusicAuthorized else { return }
        let player = MPMusicPlayerController.systemMusicPlayer
        if Self.shouldRestartCurrentTrack(playbackTime: player.currentPlaybackTime) {
            player.skipToBeginning()
        } else {
            player.skipToPreviousItem()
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
        if UIApplication.shared.canOpenURL(shortcut.appURL) {
            UIApplication.shared.open(shortcut.appURL)
        } else {
            UIApplication.shared.open(shortcut.fallbackWebURL)
        }
    }

    // MARK: - Private Helpers

    private func refreshVisibleShortcuts() {
        visibleShortcuts = MusicAppShortcut.resolveVisibleShortcuts { url in
            UIApplication.shared.canOpenURL(url)
        }
    }

    private func refreshAudioSessionState() {
        let session = AVAudioSession.sharedInstance()
        isOtherAudioPlaying = session.isOtherAudioPlaying
        systemVolume = session.outputVolume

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
            return
        }

        let player = MPMusicPlayerController.systemMusicPlayer
        playbackState = player.playbackState

        guard let item = player.nowPlayingItem else {
            currentTrack = nil
            currentArtwork = nil
            cachedArtworkPersistentID = nil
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

        if cachedArtworkPersistentID != item.persistentID {
            cachedArtworkPersistentID = item.persistentID
            currentArtwork = item.artwork?.image(at: CGSize(width: 96, height: 96))
        }
    }
}
