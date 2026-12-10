@preconcurrency import MediaPlayer
import SwiftUI

public struct WorkoutMusicBarView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Bindable public var musicManager: WorkoutMusicManager
    public let audioManager: AudioManager

    @State private var showMediaPicker = false
    @State private var showPermissionDeniedAlert = false
    @Namespace private var musicNamespace

    public init(musicManager: WorkoutMusicManager, audioManager: AudioManager) {
        self.musicManager = musicManager
        self.audioManager = audioManager
    }

    private var compact: Bool {
        layout.isCompactHeight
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
        .sheet(isPresented: $showMediaPicker) {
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
        HStack(spacing: 10) {
            Button {
                toggleExpanded(true)
            } label: {
                HStack(spacing: 10) {
                    collapsedLeadingBadge
                    collapsedTitleStack
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            collapsedTrailingControls
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 6 : 8)
        .liquidGlassCapsule()
    }

    @ViewBuilder
    private var collapsedLeadingBadge: some View {
        let mode = musicManager.displayMode
        if (mode == .appleMusicPlaying || mode == .appleMusicPaused), musicManager.currentTrack != nil {
            artworkThumbnail(size: compact ? 30 : 34, cornerRadius: 8)
        } else {
            ZStack {
                Circle()
                    .fill(
                        mode == .externalAudioPlaying
                            ? AppTheme.tealCyan.opacity(0.16)
                            : AppTheme.electricBlue.opacity(0.14)
                    )
                    .frame(width: compact ? 30 : 34, height: compact ? 30 : 34)
                Image(systemName: mode == .externalAudioPlaying ? "waveform" : "music.note")
                    .font(.system(size: compact ? 13 : 14, weight: .semibold))
                    .foregroundStyle(
                        mode == .externalAudioPlaying
                            ? AppTheme.tealCyan
                            : AppTheme.adaptiveBlue(for: colorScheme)
                    )
            }
        }
    }

    @ViewBuilder
    private var collapsedTitleStack: some View {
        let mode = musicManager.displayMode
        if (mode == .appleMusicPlaying || mode == .appleMusicPaused), let track = musicManager.currentTrack {
            VStack(alignment: .leading, spacing: 1) {
                Text(track.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Text(mode == .externalAudioPlaying ? "Audio Playing" : "Workout Music")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: musicManager.outputCategory.symbolName)
                        .font(.system(size: 10, weight: .semibold))
                    Text(musicManager.outputRouteName)
                        .font(.caption2.weight(.medium))
                        .lineLimit(1)
                }
                .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var collapsedTrailingControls: some View {
        let mode = musicManager.displayMode
        HStack(spacing: 4) {
            if (mode == .appleMusicPlaying || mode == .appleMusicPaused), musicManager.currentTrack != nil {
                Button {
                    audioManager.impactLight()
                    musicManager.togglePlayPause()
                } label: {
                    Image(systemName: musicManager.isAppleMusicPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .accessibilityLabel(musicManager.isAppleMusicPlaying ? L10n.string("Pause") : L10n.string("Play"))

                Button {
                    audioManager.impactLight()
                    musicManager.skipNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .accessibilityLabel(L10n.string("Next track"))
            } else {
                AudioRoutePickerView()
                    .frame(width: 28, height: 28)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(Circle())
                    .accessibilityLabel(L10n.string("Audio Output"))
            }

            Button {
                toggleExpanded(true)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.liquidGlassIcon)
            .accessibilityLabel(L10n.string("Expand music controls"))
        }
    }

    // MARK: - Expanded Control Deck

    private var expandedDeck: some View {
        VStack(spacing: compact ? 8 : 11) {
            expandedHeaderRow
            volumeAndRouteRow
            appSwitcherRow
        }
        .padding(.horizontal, compact ? 12 : 14)
        .padding(.vertical, compact ? 10 : 12)
        .liquidGlassRoundedRect(cornerRadius: 24, interactive: true)
    }

    @ViewBuilder
    private var expandedHeaderRow: some View {
        let mode = musicManager.displayMode
        if (mode == .appleMusicPlaying || mode == .appleMusicPaused), let track = musicManager.currentTrack {
            HStack(spacing: 10) {
                Button {
                    handleBrowseMusicTap()
                } label: {
                    HStack(spacing: 10) {
                        artworkThumbnail(size: compact ? 38 : 44, cornerRadius: 10)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(track.artist)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                appleMusicTransportControls

                Button {
                    handleBrowseMusicTap()
                } label: {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .accessibilityLabel(L10n.string("Browse Music"))

                collapseButton
            }
        } else {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            mode == .externalAudioPlaying
                                ? AppTheme.tealCyan.opacity(0.16)
                                : AppTheme.electricBlue.opacity(0.14)
                        )
                        .frame(width: compact ? 36 : 40, height: compact ? 36 : 40)
                    Image(systemName: mode == .externalAudioPlaying ? "waveform" : "music.note")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(
                            mode == .externalAudioPlaying
                                ? AppTheme.tealCyan
                                : AppTheme.adaptiveBlue(for: colorScheme)
                        )
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(mode == .externalAudioPlaying ? "External Audio Playing" : "Workout Music")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Image(systemName: musicManager.outputCategory.symbolName)
                            .font(.system(size: 10, weight: .semibold))
                        Text(musicManager.outputRouteName)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                browseMusicPillButton
                collapseButton
            }
        }
    }

    @ViewBuilder
    private var appleMusicTransportControls: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 5) {
                HStack(spacing: 5) {
                    Button {
                        audioManager.impactLight()
                        musicManager.skipPrevious()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.glass)
                    .glassEffectID("prev", in: musicNamespace)
                    .accessibilityLabel(L10n.string("Previous track"))

                    Button {
                        audioManager.impactLight()
                        musicManager.togglePlayPause()
                    } label: {
                        Image(systemName: musicManager.isAppleMusicPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(AppTheme.electricBlue)
                    .glassEffectID("playPause", in: musicNamespace)
                    .accessibilityLabel(musicManager.isAppleMusicPlaying ? L10n.string("Pause") : L10n.string("Play"))

                    Button {
                        audioManager.impactLight()
                        musicManager.skipNext()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.glass)
                    .glassEffectID("next", in: musicNamespace)
                    .accessibilityLabel(L10n.string("Next track"))
                }
            }
        } else {
            HStack(spacing: 4) {
                Button {
                    audioManager.impactLight()
                    musicManager.skipPrevious()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .accessibilityLabel(L10n.string("Previous track"))

                Button {
                    audioManager.impactLight()
                    musicManager.togglePlayPause()
                } label: {
                    Image(systemName: musicManager.isAppleMusicPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 32, height: 32)
                        .background(AppTheme.electricBlue)
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .accessibilityLabel(musicManager.isAppleMusicPlaying ? L10n.string("Pause") : L10n.string("Play"))

                Button {
                    audioManager.impactLight()
                    musicManager.skipNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .accessibilityLabel(L10n.string("Next track"))
            }
        }
    }

    @ViewBuilder
    private var browseMusicPillButton: some View {
        let titleKey = musicManager.isAppleMusicAuthorized ? "Browse" : "Apple Music"
        if #available(iOS 26.0, *) {
            Button {
                handleBrowseMusicTap()
            } label: {
                Label(titleKey, systemImage: "music.note.list")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.glass)
            .tint(AppTheme.electricBlue)
        } else {
            Button {
                handleBrowseMusicTap()
            } label: {
                Label(titleKey, systemImage: "music.note.list")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppTheme.electricBlue.opacity(0.12))
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
        }
    }

    private var collapseButton: some View {
        Button {
            toggleExpanded(false)
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 12, weight: .bold))
                .frame(width: 30, height: 30)
                .background(Color.primary.opacity(0.08))
                .clipShape(Circle())
        }
        .buttonStyle(.liquidGlassIcon)
        .accessibilityLabel(L10n.string("Collapse music controls"))
    }

    private var volumeAndRouteRow: some View {
        HStack(spacing: 10) {
            Image(systemName: WorkoutMusicManager.volumeSymbolName(for: musicManager.systemVolume))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 20)

            SystemVolumeSliderView(currentVolume: musicManager.systemVolume)
                .frame(maxWidth: .infinity)

            HStack(spacing: 5) {
                AudioRoutePickerView()
                    .frame(width: 24, height: 24)
                Text(musicManager.outputRouteName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .frame(maxWidth: 88, alignment: .leading)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.08))
            .clipShape(Capsule())
            .accessibilityLabel(L10n.string("Audio Output"))
        }
    }

    private var appSwitcherRow: some View {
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
    }

    @ViewBuilder
    private func musicAppShortcutButton(_ shortcut: MusicAppShortcut, useNativeGlass: Bool) -> some View {
        let label = HStack(spacing: 5) {
            Image(systemName: shortcut.symbolName)
                .font(.system(size: 12, weight: .semibold))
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
    private func artworkThumbnail(size: CGFloat, cornerRadius: CGFloat) -> some View {
        if let artwork = musicManager.currentArtwork {
            Image(uiImage: artwork)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xFA243C), AppTheme.electricBlue],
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
