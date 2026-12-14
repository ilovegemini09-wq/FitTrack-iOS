@preconcurrency import MediaPlayer
import SwiftUI

public struct WorkoutMusicBarView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Bindable public var musicManager: WorkoutMusicManager
    public let audioManager: AudioManager

    @State private var showMediaPicker = false
    @State private var showSpotifyPicker = false
    @State private var showPermissionDeniedAlert = false
    @State private var routePickerController = AudioRoutePickerController()
    @Namespace private var musicNamespace

    public init(musicManager: WorkoutMusicManager, audioManager: AudioManager) {
        self.musicManager = musicManager
        self.audioManager = audioManager
    }

    private var compact: Bool {
        layout.isCompactHeight
    }

    private var canTapPlayAction: Bool {
        musicManager.canControlPlayback || (musicManager.spotify.isConfigured && !musicManager.spotify.isConnected)
    }

    private var isVisualizerActive: Bool {
        musicManager.isPlaying && (musicManager.canControlPlayback || musicManager.activeSource == .unknownExternal)
    }

    private var visualizerColors: [Color] {
        switch musicManager.activeSource {
        case .spotify:
            return [Color(hex: MusicAppShortcut.spotify.accentHex), AppTheme.tealCyan]
        case .appleMusic:
            return [Color(hex: MusicAppShortcut.appleMusic.accentHex), AppTheme.electricBlue]
        case .unknownExternal, .none:
            return [AppTheme.electricBlue, AppTheme.tealCyan]
        }
    }

    private var effectiveSubtitle: String {
        if musicManager.activeSource == .unknownExternal || musicManager.activeSource == .none,
           !musicManager.spotify.isConfigured,
           musicManager.visibleShortcuts.contains(.spotify) {
            return L10n.string("Spotify not configured")
        }
        return musicManager.nowPlayingSubtitle
    }

    public var body: some View {
        Group {
            if musicManager.isExpanded {
                expandedDeck
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .bottom)))
            } else {
                collapsedBar
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .bottom)))
            }
        }
        .fullScreenCover(isPresented: $showMediaPicker) {
            AppleMusicPickerSheet(
                onPick: { collection in
                    musicManager.playPickedCollection(collection)
                    showMediaPicker = false
                },
                onCancel: {
                    showMediaPicker = false
                }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showSpotifyPicker) {
            SpotifyContentPickerSheet(
                spotify: musicManager.spotify,
                audioManager: audioManager,
                onOpenSpotify: {
                    musicManager.openMusicApp(.spotify)
                }
            )
        }
        .alert("Apple Music Access Needed", isPresented: $showPermissionDeniedAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow Media & Apple Music access in Settings → FitTrack to display live Apple Music tracks and pick workout playlists in-app. Universal volume, audio output, and app switcher controls continue to work without it.")
        }
    }

    // MARK: - Collapsed Slim Capsule

    private var collapsedBar: some View {
        HStack(spacing: 8) {
            Button {
                toggleExpanded(true)
            } label: {
                HStack(spacing: 8) {
                    artworkOrLogoTile(size: compact ? 30 : 34, cornerRadius: 8)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(musicManager.nowPlayingTitle)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(effectiveSubtitle)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    MusicVisualizerView(
                        style: .compact,
                        timeline: musicManager.playbackTimeline,
                        beatProfile: musicManager.currentBeatProfile,
                        isPlaying: isVisualizerActive,
                        accentColors: visualizerColors
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            collapsedTransportAndExpand
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 6 : 8)
        .liquidGlassCapsule()
    }

    private var collapsedTransportAndExpand: some View {
        HStack(spacing: 4) {
            Button {
                audioManager.impactLight()
                musicManager.skipPrevious()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.caption2.weight(.bold))
                    .frame(width: 28, height: 28)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.liquidGlassIcon)
            .disabled(!musicManager.canControlPlayback)
            .opacity(musicManager.canControlPlayback ? 1.0 : 0.38)
            .accessibilityLabel(L10n.string("Previous track"))

            Button {
                audioManager.impactLight()
                musicManager.togglePlayPause()
            } label: {
                Image(systemName: musicManager.isPlaying && musicManager.canControlPlayback ? "pause.fill" : "play.fill")
                    .font(.caption.weight(.bold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 30, height: 30)
                    .background(canTapPlayAction ? AppTheme.electricBlue.opacity(0.16) : Color.primary.opacity(0.08))
                    .foregroundStyle(canTapPlayAction ? AppTheme.adaptiveBlue(for: colorScheme) : Color.primary)
                    .clipShape(Circle())
            }
            .buttonStyle(.liquidGlassIcon)
            .disabled(!canTapPlayAction)
            .opacity(canTapPlayAction ? 1.0 : 0.38)
            .accessibilityLabel(musicManager.isPlaying && musicManager.canControlPlayback ? L10n.string("Pause") : L10n.string("Play"))

            Button {
                audioManager.impactLight()
                musicManager.skipNext()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.caption2.weight(.bold))
                    .frame(width: 28, height: 28)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.liquidGlassIcon)
            .disabled(!musicManager.canControlPlayback)
            .opacity(musicManager.canControlPlayback ? 1.0 : 0.38)
            .accessibilityLabel(L10n.string("Next track"))

            Button {
                toggleExpanded(true)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.caption2.weight(.bold))
                    .frame(width: 28, height: 28)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.liquidGlassIcon)
            .accessibilityLabel(L10n.string("Expand music controls"))
        }
    }

    // MARK: - Expanded Control Deck

    private var expandedDeck: some View {
        VStack(spacing: compact ? 8 : 10) {
            expandedHeaderRow
            transportAndVisualizerRow
            appSwitcherAndRouteRow
        }
        .padding(.horizontal, compact ? 12 : 14)
        .padding(.vertical, compact ? 10 : 12)
        .liquidGlassRoundedRect(cornerRadius: 24, interactive: true)
    }

    private var expandedHeaderRow: some View {
        HStack(spacing: 10) {
            artworkOrLogoTile(size: compact ? 44 : 52, cornerRadius: 12)

            VStack(alignment: .leading, spacing: 2) {
                Text(musicManager.nowPlayingTitle)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(effectiveSubtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if musicManager.spotify.isConfigured && !musicManager.spotify.isConnected && musicManager.activeSource != .appleMusic {
                connectSpotifyPillButton
            } else if musicManager.browseMode != .hidden {
                browseMusicButton
            }

            collapseButton
        }
    }

    private var transportAndVisualizerRow: some View {
        HStack(spacing: 10) {
            transportControlButtons

            Spacer(minLength: 8)

            MusicVisualizerView(
                style: .expanded,
                timeline: musicManager.playbackTimeline,
                beatProfile: musicManager.currentBeatProfile,
                isPlaying: isVisualizerActive,
                accentColors: visualizerColors
            )
            .padding(.trailing, 4)
        }
    }

    @ViewBuilder
    private var transportControlButtons: some View {
        let isPlayActive = musicManager.isPlaying && musicManager.canControlPlayback
        let controlsEnabled = musicManager.canControlPlayback

        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        audioManager.impactLight()
                        musicManager.skipPrevious()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .tint(.primary)
                    .glassEffectID("prev", in: musicNamespace)
                    .disabled(!controlsEnabled)
                    .opacity(controlsEnabled ? 1.0 : 0.38)
                    .accessibilityLabel(L10n.string("Previous track"))

                    Button {
                        audioManager.impactLight()
                        musicManager.togglePlayPause()
                    } label: {
                        Image(systemName: isPlayActive ? "pause.fill" : "play.fill")
                            .font(.system(size: 16, weight: .bold))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(AppTheme.electricBlue)
                    .glassEffectID("playPause", in: musicNamespace)
                    .disabled(!canTapPlayAction)
                    .opacity(canTapPlayAction ? 1.0 : 0.38)
                    .accessibilityLabel(isPlayActive ? L10n.string("Pause") : L10n.string("Play"))

                    Button {
                        audioManager.impactLight()
                        musicManager.skipNext()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .tint(.primary)
                    .glassEffectID("next", in: musicNamespace)
                    .disabled(!controlsEnabled)
                    .opacity(controlsEnabled ? 1.0 : 0.38)
                    .accessibilityLabel(L10n.string("Next track"))
                }
            }
        } else {
            HStack(spacing: 10) {
                Button {
                    audioManager.impactLight()
                    musicManager.skipPrevious()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 36, height: 36)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .disabled(!controlsEnabled)
                .opacity(controlsEnabled ? 1.0 : 0.38)
                .accessibilityLabel(L10n.string("Previous track"))

                Button {
                    audioManager.impactLight()
                    musicManager.togglePlayPause()
                } label: {
                    Image(systemName: isPlayActive ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .background(AppTheme.electricBlue)
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .disabled(!canTapPlayAction)
                .opacity(canTapPlayAction ? 1.0 : 0.38)
                .accessibilityLabel(isPlayActive ? L10n.string("Pause") : L10n.string("Play"))

                Button {
                    audioManager.impactLight()
                    musicManager.skipNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 36, height: 36)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .disabled(!controlsEnabled)
                .opacity(controlsEnabled ? 1.0 : 0.38)
                .accessibilityLabel(L10n.string("Next track"))
            }
        }
    }

    @ViewBuilder
    private var connectSpotifyPillButton: some View {
        let spotifyGreen = Color(hex: MusicAppShortcut.spotify.accentHex)
        if #available(iOS 26.0, *) {
            Button {
                audioManager.impactLight()
                musicManager.spotify.connect()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "waveform.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(spotifyGreen)
                    Text("Connect Spotify")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.primary)
                }
            }
            .buttonStyle(.glass)
            .tint(.primary)
        } else {
            Button {
                audioManager.impactLight()
                musicManager.spotify.connect()
            } label: {
                Label("Connect Spotify", systemImage: "waveform.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(spotifyGreen)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(spotifyGreen.opacity(0.14))
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
        }
    }

    @ViewBuilder
    private var browseMusicButton: some View {
        let tintColor: Color = musicManager.browseMode == .spotifyLibrary
            ? Color(hex: MusicAppShortcut.spotify.accentHex)
            : AppTheme.adaptiveBlue(for: colorScheme)

        if #available(iOS 26.0, *) {
            Button {
                handleBrowseMusicTap()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "music.note.list")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(tintColor)
                    Text("Browse")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.primary)
                }
            }
            .buttonStyle(.glass)
            .tint(.primary)
            .accessibilityLabel(L10n.string("Browse Music"))
        } else {
            Button {
                handleBrowseMusicTap()
            } label: {
                Label("Browse", systemImage: "music.note.list")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tintColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(tintColor.opacity(0.12))
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
            .accessibilityLabel(L10n.string("Browse Music"))
        }
    }

    private var collapseButton: some View {
        Button {
            toggleExpanded(false)
        } label: {
            Image(systemName: "chevron.down")
                .font(.caption.weight(.bold))
                .frame(width: 30, height: 30)
                .background(Color.primary.opacity(0.08))
                .clipShape(Circle())
        }
        .buttonStyle(.liquidGlassIcon)
        .accessibilityLabel(L10n.string("Collapse music controls"))
    }

    private var appSwitcherAndRouteRow: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                if #available(iOS 26.0, *) {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(musicManager.visibleShortcuts) { shortcut in
                                musicAppShortcutButton(shortcut, useNativeGlass: true)
                            }
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        ForEach(musicManager.visibleShortcuts) { shortcut in
                            musicAppShortcutButton(shortcut, useNativeGlass: false)
                        }
                    }
                }
            }

            audioOutputRouteButton
        }
    }

    @ViewBuilder
    private var audioOutputRouteButton: some View {
        let label = HStack(spacing: 5) {
            Image(systemName: musicManager.outputCategory.symbolName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(
                    musicManager.outputCategory == .speaker
                        ? Color.primary
                        : AppTheme.adaptiveBlue(for: colorScheme)
                )
            Text(musicManager.outputRouteName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .frame(maxWidth: 96, alignment: .leading)
        }
        .contentShape(Capsule())

        if #available(iOS 26.0, *) {
            Button {
                audioManager.impactLight()
                routePickerController.presentRoutePicker()
            } label: {
                label
            }
            .buttonStyle(.glass)
            .tint(.primary)
            .background {
                AudioRoutePickerHostView(controller: routePickerController)
                    .allowsHitTesting(false)
            }
            .accessibilityLabel(L10n.string("Audio Output"))
            .accessibilityValue(musicManager.outputRouteName)
        } else {
            Button {
                audioManager.impactLight()
                routePickerController.presentRoutePicker()
            } label: {
                label
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
            .background {
                AudioRoutePickerHostView(controller: routePickerController)
                    .allowsHitTesting(false)
            }
            .accessibilityLabel(L10n.string("Audio Output"))
            .accessibilityValue(musicManager.outputRouteName)
        }
    }

    @ViewBuilder
    private func musicAppShortcutButton(_ shortcut: MusicAppShortcut, useNativeGlass: Bool) -> some View {
        let label = HStack(spacing: 5) {
            Image(systemName: shortcut.symbolName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(hex: shortcut.accentHex))
            Text(shortcut.shortLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }

        if useNativeGlass {
            if #available(iOS 26.0, *) {
                Button {
                    audioManager.impactLight()
                    musicManager.openMusicApp(shortcut)
                } label: {
                    label
                }
                .buttonStyle(.glass)
                .tint(.primary)
            }
        } else {
            Button {
                audioManager.impactLight()
                musicManager.openMusicApp(shortcut)
            } label: {
                label
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
        }
    }

    @ViewBuilder
    private func artworkOrLogoTile(size: CGFloat, cornerRadius: CGFloat) -> some View {
        if let artwork = musicManager.nowPlayingArtwork {
            Image(uiImage: artwork)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else if let shortcut = musicManager.sourceLogoShortcut {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: shortcut.accentHex),
                                Color(hex: shortcut.accentHex).opacity(0.68)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: shortcut.symbolName)
                    .font(.system(size: size * 0.48, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AppTheme.electricBlue, AppTheme.tealCyan],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.44, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        }
    }

    private func toggleExpanded(_ expanded: Bool) {
        audioManager.impactLight()
        if reduceMotion {
            musicManager.isExpanded = expanded
        } else {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                musicManager.isExpanded = expanded
            }
        }
    }

    private func handleBrowseMusicTap() {
        audioManager.impactLight()
        switch musicManager.browseMode {
        case .spotifyLibrary:
            showSpotifyPicker = true
        case .appleMusicLibrary:
            handleAppleMusicBrowseTap()
        case .hidden:
            break
        }
    }

    private func handleAppleMusicBrowseTap() {
        if musicManager.isAppleMusicAuthorized {
            showMediaPicker = true
            return
        }

        if musicManager.authorizationStatus == .notDetermined {
            Task {
                let status = await musicManager.requestAppleMusicAccess()
                if status == .authorized {
                    showMediaPicker = true
                } else if status == .denied || status == .restricted {
                    showPermissionDeniedAlert = true
                }
            }
        } else {
            showPermissionDeniedAlert = true
        }
    }
}
