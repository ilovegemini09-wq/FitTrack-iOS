import SwiftUI

public struct SpotifyContentPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @Bindable public var spotify: SpotifyRemoteManager
    public let audioManager: AudioManager
    public let onOpenSpotify: () -> Void

    public init(
        spotify: SpotifyRemoteManager,
        audioManager: AudioManager,
        onOpenSpotify: @escaping () -> Void
    ) {
        self.spotify = spotify
        self.audioManager = audioManager
        self.onOpenSpotify = onOpenSpotify
    }

    public var body: some View {
        NavigationStack {
            Group {
                if spotify.isLoadingContent && spotify.recommendedItems.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Loading playlists...")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if spotify.recommendedItems.isEmpty {
                    emptyOrErrorView
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 10) {
                            Text("Tap a playlist or track to play in Spotify")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.bottom, 2)

                            ForEach(spotify.recommendedItems) { item in
                                contentRow(item)
                            }
                        }
                        .padding(16)
                    }
                    .softTopAndBottomScrollEdgeEffect()
                }
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Spotify Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        audioManager.impactLight()
                        onOpenSpotify()
                        dismiss()
                    } label: {
                        Label("Open Spotify", systemImage: "waveform.circle.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .tint(Color(hex: MusicAppShortcut.spotify.accentHex))
                }

                ToolbarItem(placement: .topBarTrailing) {
                    ModalCloseButton("Done") {
                        dismiss()
                    }
                }
            }
        }
        .task {
            spotify.fetchRecommendedContent()
        }
    }

    private func contentRow(_ item: SpotifyContentItemSnapshot) -> some View {
        Button {
            audioManager.impactLight()
            spotify.playURI(item.uri)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                if let art = spotify.contentArtworkByURI[item.uri] {
                    Image(uiImage: art)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(hex: MusicAppShortcut.spotify.accentHex),
                                        Color(hex: MusicAppShortcut.spotify.accentHex).opacity(0.65)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        Image(systemName: item.isContainer ? "music.note.list" : "waveform")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 48, height: 48)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                Image(systemName: "play.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Color(hex: MusicAppShortcut.spotify.accentHex))
            }
            .padding(12)
            .background(AppTheme.cardBackground(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
            )
        }
        .buttonStyle(.liquidGlassCard)
    }

    private var emptyOrErrorView: some View {
        VStack(spacing: 14) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(Color(hex: MusicAppShortcut.spotify.accentHex))

            Text("No Spotify playlists available right now")
                .font(.headline)
                .multilineTextAlignment(.center)

            if let err = spotify.contentError, !err.isEmpty {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 10) {
                Button {
                    audioManager.impactLight()
                    spotify.fetchRecommendedContent()
                } label: {
                    Label("Retry", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())
                .buttonStyle(.plain)

                Button {
                    audioManager.impactLight()
                    onOpenSpotify()
                    dismiss()
                } label: {
                    Label("Open Spotify", systemImage: "arrow.up.forward.app.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color(hex: MusicAppShortcut.spotify.accentHex))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
