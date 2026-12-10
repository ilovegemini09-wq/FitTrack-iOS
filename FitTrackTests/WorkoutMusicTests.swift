import AVFoundation
import XCTest
@testable import FitTrack

final class WorkoutMusicTests: XCTestCase {
    private var hadEnabledKey = false
    private var previousEnabled = true
    private var hadExpandedKey = false
    private var previousExpanded = false
    private var hadShortcutKey = false
    private var previousShortcut: String?

    override func setUp() {
        super.setUp()
        let defaults = UserDefaults.standard
        hadEnabledKey = defaults.object(forKey: StorageKeys.workoutMusicBarEnabled) != nil
        previousEnabled = defaults.bool(forKey: StorageKeys.workoutMusicBarEnabled)
        hadExpandedKey = defaults.object(forKey: StorageKeys.workoutMusicBarExpanded) != nil
        previousExpanded = defaults.bool(forKey: StorageKeys.workoutMusicBarExpanded)
        hadShortcutKey = defaults.object(forKey: StorageKeys.lastMusicAppShortcut) != nil
        previousShortcut = defaults.string(forKey: StorageKeys.lastMusicAppShortcut)
    }

    override func tearDown() {
        let defaults = UserDefaults.standard
        if hadEnabledKey {
            defaults.set(previousEnabled, forKey: StorageKeys.workoutMusicBarEnabled)
        } else {
            defaults.removeObject(forKey: StorageKeys.workoutMusicBarEnabled)
        }
        if hadExpandedKey {
            defaults.set(previousExpanded, forKey: StorageKeys.workoutMusicBarExpanded)
        } else {
            defaults.removeObject(forKey: StorageKeys.workoutMusicBarExpanded)
        }
        if hadShortcutKey {
            defaults.set(previousShortcut, forKey: StorageKeys.lastMusicAppShortcut)
        } else {
            defaults.removeObject(forKey: StorageKeys.lastMusicAppShortcut)
        }
        super.tearDown()
    }

    func testActiveSourcePriorityResolution() {
        // Connected Spotify with a track takes priority over everything else.
        XCTAssertEqual(
            WorkoutMusicManager.resolveActiveSource(
                isSpotifyConnected: true,
                hasSpotifyTrack: true,
                isAppleMusicAuthorized: true,
                isAppleMusicPlaying: true,
                hasAppleMusicTrack: true,
                isOtherAudioPlaying: true
            ),
            .spotify
        )

        // Playing Apple Music takes priority over external audio flag.
        XCTAssertEqual(
            WorkoutMusicManager.resolveActiveSource(
                isSpotifyConnected: false,
                hasSpotifyTrack: false,
                isAppleMusicAuthorized: true,
                isAppleMusicPlaying: true,
                hasAppleMusicTrack: true,
                isOtherAudioPlaying: true
            ),
            .appleMusic
        )

        // Unknown external audio beats paused Apple Music track.
        XCTAssertEqual(
            WorkoutMusicManager.resolveActiveSource(
                isSpotifyConnected: false,
                hasSpotifyTrack: false,
                isAppleMusicAuthorized: true,
                isAppleMusicPlaying: false,
                hasAppleMusicTrack: true,
                isOtherAudioPlaying: true
            ),
            .unknownExternal
        )

        // Paused Apple Music track without other audio stays on Apple Music.
        XCTAssertEqual(
            WorkoutMusicManager.resolveActiveSource(
                isSpotifyConnected: false,
                hasSpotifyTrack: false,
                isAppleMusicAuthorized: true,
                isAppleMusicPlaying: false,
                hasAppleMusicTrack: true,
                isOtherAudioPlaying: false
            ),
            .appleMusic
        )

        // Nothing active -> .none.
        XCTAssertEqual(
            WorkoutMusicManager.resolveActiveSource(
                isSpotifyConnected: false,
                hasSpotifyTrack: false,
                isAppleMusicAuthorized: false,
                isAppleMusicPlaying: false,
                hasAppleMusicTrack: false,
                isOtherAudioPlaying: false
            ),
            .none
        )
    }

    func testDisplayModeResolutionPrioritizesExternalAudioOverStalePausedAppleMusic() {
        XCTAssertEqual(
            WorkoutMusicDisplayMode.resolve(
                isAuthorized: true,
                isAppleMusicPlaying: true,
                hasAppleMusicTrack: true,
                isOtherAudioPlaying: true
            ),
            .appleMusicPlaying
        )

        XCTAssertEqual(
            WorkoutMusicDisplayMode.resolve(
                isAuthorized: true,
                isAppleMusicPlaying: false,
                hasAppleMusicTrack: true,
                isOtherAudioPlaying: true
            ),
            .externalAudioPlaying
        )

        XCTAssertEqual(
            WorkoutMusicDisplayMode.resolve(
                isAuthorized: true,
                isAppleMusicPlaying: false,
                hasAppleMusicTrack: true,
                isOtherAudioPlaying: false
            ),
            .appleMusicPaused
        )

        XCTAssertEqual(
            WorkoutMusicDisplayMode.resolve(
                isAuthorized: false,
                isAppleMusicPlaying: false,
                hasAppleMusicTrack: false,
                isOtherAudioPlaying: true
            ),
            .externalAudioPlaying
        )

        XCTAssertEqual(
            WorkoutMusicDisplayMode.resolve(
                isAuthorized: false,
                isAppleMusicPlaying: false,
                hasAppleMusicTrack: false,
                isOtherAudioPlaying: false
            ),
            .idle
        )
    }

    func testPreviousTrackThreeSecondRestartThreshold() {
        XCTAssertFalse(WorkoutMusicManager.shouldRestartCurrentTrack(playbackTime: 0.0))
        XCTAssertFalse(WorkoutMusicManager.shouldRestartCurrentTrack(playbackTime: 2.9))
        XCTAssertFalse(WorkoutMusicManager.shouldRestartCurrentTrack(playbackTime: 3.0))
        XCTAssertFalse(WorkoutMusicManager.shouldRestartCurrentTrack(playbackTime: .nan))
        XCTAssertTrue(WorkoutMusicManager.shouldRestartCurrentTrack(playbackTime: 3.1))
        XCTAssertTrue(WorkoutMusicManager.shouldRestartCurrentTrack(playbackTime: 45.0))
    }

    func testSpotifyConfigPlistParsing() throws {
        XCTAssertNil(SpotifyRemoteManager.loadConfig(fromPlistPath: nil))
        XCTAssertNil(SpotifyRemoteManager.loadConfig(fromPlistPath: "/nonexistent/SpotifyConfig.plist"))

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SpotifyConfigTest_\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        // Empty client ID -> unconfigured
        let emptyDict: NSDictionary = ["SPOTIFY_CLIENT_ID": "   "]
        XCTAssertTrue(emptyDict.write(to: tempURL, atomically: true))
        XCTAssertNil(SpotifyRemoteManager.loadConfig(fromPlistPath: tempURL.path))

        // Valid client ID with default redirect fallback
        let validDict: NSDictionary = ["SPOTIFY_CLIENT_ID": "abc123clientid"]
        XCTAssertTrue(validDict.write(to: tempURL, atomically: true))
        let parsed = try XCTUnwrap(SpotifyRemoteManager.loadConfig(fromPlistPath: tempURL.path))
        XCTAssertEqual(parsed.clientID, "abc123clientid")
        XCTAssertEqual(parsed.redirectURL.absoluteString, SpotifyRemoteManager.defaultRedirectURIString)
    }

    func testSpotifyCallbackParameterParsing() {
        XCTAssertEqual(
            SpotifyRemoteManager.parseCallbackParameters(
                ["access_token": "tok_123"],
                accessTokenKey: "access_token",
                errorDescriptionKey: "error"
            ),
            .token("tok_123")
        )
        XCTAssertEqual(
            SpotifyRemoteManager.parseCallbackParameters(
                ["error": "user_cancelled"],
                accessTokenKey: "access_token",
                errorDescriptionKey: "error"
            ),
            .error("user_cancelled")
        )
        XCTAssertEqual(
            SpotifyRemoteManager.parseCallbackParameters(
                nil,
                accessTokenKey: "access_token",
                errorDescriptionKey: "error"
            ),
            .ignored
        )
    }

    func testAudioOutputCategorization() {
        XCTAssertEqual(
            AudioOutputCategory.categorize(portType: .bluetoothA2DP, portName: "Minh's AirPods Pro"),
            .airPods
        )
        XCTAssertEqual(
            AudioOutputCategory.categorize(portType: .bluetoothA2DP, portName: "JBL Flip 6"),
            .bluetooth
        )
        XCTAssertEqual(
            AudioOutputCategory.categorize(portType: .headphones, portName: "Headphones"),
            .wiredHeadphones
        )
        XCTAssertEqual(
            AudioOutputCategory.categorize(portType: .airPlay, portName: "HomePod"),
            .airPlay
        )
        XCTAssertEqual(
            AudioOutputCategory.categorize(portType: .builtInSpeaker, portName: "Speaker"),
            .speaker
        )
    }

    func testMusicAppShortcutFilteringAndURLs() {
        let onlySpotify = MusicAppShortcut.resolveVisibleShortcuts { url in
            url.scheme == "spotify"
        }
        XCTAssertEqual(onlySpotify, [.spotify])

        let ytAndApple = MusicAppShortcut.resolveVisibleShortcuts { url in
            url.scheme == "youtubemusic" || url.scheme == "music"
        }
        XCTAssertEqual(ytAndApple, [.youtubeMusic, .appleMusic])

        let noneInstalled = MusicAppShortcut.resolveVisibleShortcuts { _ in false }
        XCTAssertEqual(noneInstalled, [.youtubeMusic, .spotify, .appleMusic])

        XCTAssertEqual(MusicAppShortcut.youtubeMusic.appURL.absoluteString, "youtubemusic://")
        XCTAssertEqual(MusicAppShortcut.spotify.appURL.absoluteString, "spotify://")
        XCTAssertEqual(MusicAppShortcut.appleMusic.appURL.absoluteString, "music://")
        XCTAssertEqual(MusicAppShortcut.youtubeMusic.fallbackWebURL.scheme, "https")
        XCTAssertEqual(MusicAppShortcut.spotify.fallbackWebURL.scheme, "https")
        XCTAssertEqual(MusicAppShortcut.appleMusic.fallbackWebURL.scheme, "https")
    }

    func testLocalPersistenceMusicBarPreferencesRoundTrip() {
        let persistence = LocalPersistence()
        UserDefaults.standard.removeObject(forKey: StorageKeys.workoutMusicBarEnabled)
        UserDefaults.standard.removeObject(forKey: StorageKeys.workoutMusicBarExpanded)
        UserDefaults.standard.removeObject(forKey: StorageKeys.lastMusicAppShortcut)

        XCTAssertTrue(persistence.loadWorkoutMusicBarEnabled())
        XCTAssertFalse(persistence.loadWorkoutMusicBarExpanded())
        XCTAssertNil(persistence.loadLastMusicAppShortcut())

        persistence.saveWorkoutMusicBarEnabled(false)
        persistence.saveWorkoutMusicBarExpanded(true)
        persistence.saveLastMusicAppShortcut("spotify")

        XCTAssertFalse(persistence.loadWorkoutMusicBarEnabled())
        XCTAssertTrue(persistence.loadWorkoutMusicBarExpanded())
        XCTAssertEqual(persistence.loadLastMusicAppShortcut(), "spotify")
    }

    func testResponsiveLayoutBottomInsetWithMusicBar() {
        let portrait = ResponsiveLayout.make(
            viewportSize: CGSize(width: 393, height: 759),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(portrait.bottomScrollInset(hasOngoingBar: false, hasRestTimer: false, usesNativeTabBar: true), 20)
        XCTAssertEqual(
            portrait.bottomScrollInset(hasOngoingBar: false, hasRestTimer: false, hasMusicBar: true, isMusicBarExpanded: false, usesNativeTabBar: true),
            86
        )
        XCTAssertEqual(
            portrait.bottomScrollInset(hasOngoingBar: false, hasRestTimer: true, hasMusicBar: true, isMusicBarExpanded: false, usesNativeTabBar: true),
            178
        )
        XCTAssertEqual(
            portrait.bottomScrollInset(hasOngoingBar: false, hasRestTimer: false, hasMusicBar: true, isMusicBarExpanded: true, usesNativeTabBar: true),
            184
        )

        let landscape = ResponsiveLayout.make(
            viewportSize: CGSize(width: 734, height: 372),
            horizontalSizeClass: .compact,
            verticalSizeClass: .compact
        )
        XCTAssertEqual(
            landscape.bottomScrollInset(hasOngoingBar: false, hasRestTimer: false, hasMusicBar: true, isMusicBarExpanded: false, usesNativeTabBar: true),
            78
        )
    }

    func testBilingualWorkoutMusicLocalizations() {
        let en = Locale(identifier: "en")
        let vi = Locale(identifier: "vi")

        XCTAssertEqual(L10n.string("Workout Music", locale: en), "Workout Music")
        XCTAssertEqual(L10n.string("Workout Music", locale: vi), "Nhạc tập luyện")
        XCTAssertEqual(L10n.string("Workout Music Bar", locale: vi), "Thanh nhạc khi tập")
        XCTAssertEqual(L10n.string("Browse Music", locale: vi), "Chọn nhạc")
        XCTAssertEqual(L10n.string("External Audio Playing", locale: vi), "Đang phát nhạc ngoài")
        XCTAssertEqual(L10n.string("Audio Output", locale: vi), "Đầu ra âm thanh")
        XCTAssertEqual(L10n.string("Connect Spotify", locale: vi), "Kết nối Spotify")
        XCTAssertEqual(L10n.string("Spotify not configured", locale: vi), "Chưa cấu hình Spotify")
        XCTAssertEqual(L10n.string("Nothing playing", locale: vi), "Chưa có bài hát")
    }
}
