import AVFoundation
import XCTest
@testable import FitTrack

final class WorkoutMusicTests: XCTestCase {
    private var hadEnabledKey = false
    private var previousEnabled = true
    private var hadExpandedKey = false
    private var previousExpanded = false

    override func setUp() {
        super.setUp()
        let defaults = UserDefaults.standard
        hadEnabledKey = defaults.object(forKey: StorageKeys.workoutMusicBarEnabled) != nil
        previousEnabled = defaults.bool(forKey: StorageKeys.workoutMusicBarEnabled)
        hadExpandedKey = defaults.object(forKey: StorageKeys.workoutMusicBarExpanded) != nil
        previousExpanded = defaults.bool(forKey: StorageKeys.workoutMusicBarExpanded)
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
        super.tearDown()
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

        // Paused Apple Music item from an earlier session should not mask Spotify/YT Music playing now.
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

    func testVolumeSymbolMapping() {
        XCTAssertEqual(WorkoutMusicManager.volumeSymbolName(for: 0.0), "speaker.slash.fill")
        XCTAssertEqual(WorkoutMusicManager.volumeSymbolName(for: 0.2), "speaker.wave.1.fill")
        XCTAssertEqual(WorkoutMusicManager.volumeSymbolName(for: 0.5), "speaker.wave.2.fill")
        XCTAssertEqual(WorkoutMusicManager.volumeSymbolName(for: 0.9), "speaker.wave.3.fill")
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

        XCTAssertTrue(persistence.loadWorkoutMusicBarEnabled())
        XCTAssertFalse(persistence.loadWorkoutMusicBarExpanded())

        persistence.saveWorkoutMusicBarEnabled(false)
        persistence.saveWorkoutMusicBarExpanded(true)

        XCTAssertFalse(persistence.loadWorkoutMusicBarEnabled())
        XCTAssertTrue(persistence.loadWorkoutMusicBarExpanded())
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
        XCTAssertGreaterThan(
            portrait.bottomScrollInset(hasOngoingBar: false, hasRestTimer: false, hasMusicBar: true, isMusicBarExpanded: true, usesNativeTabBar: true),
            portrait.bottomScrollInset(hasOngoingBar: false, hasRestTimer: false, hasMusicBar: true, isMusicBarExpanded: false, usesNativeTabBar: true)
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
    }
}
