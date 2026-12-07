import SwiftUI
import WebKit

/// Embeds a YouTube video inside a `WKWebView` with an HTTPS `baseURL` and strict-origin referrer policy
/// to prevent YouTube Error 153 while keeping user music uninterrupted until Play is tapped.
public struct YouTubeEmbedPlayerView: UIViewRepresentable {
    public let videoID: String
    @Binding public var isLoading: Bool

    public init(videoID: String, isLoading: Binding<Bool>) {
        self.videoID = videoID
        self._isLoading = isLoading
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = .all

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear

        loadVideo(videoID, into: webView, coordinator: context.coordinator)
        return webView
    }

    public func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.loadedVideoID != videoID {
            loadVideo(videoID, into: uiView, coordinator: context.coordinator)
        }
    }

    private func loadVideo(_ videoID: String, into webView: WKWebView, coordinator: Coordinator) {
        coordinator.loadedVideoID = videoID
        let html = ExerciseGuides.youtubeEmbedHTML(videoID: videoID)
        let baseURL = URL(string: "https://com.minh.fittrack.native")
        webView.loadHTMLString(html, baseURL: baseURL)
    }

    @MainActor
    public final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: YouTubeEmbedPlayerView
        var loadedVideoID: String?

        init(_ parent: YouTubeEmbedPlayerView) {
            self.parent = parent
        }

        public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            parent.isLoading = true
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.isLoading = false
        }

        public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            parent.isLoading = false
        }

        public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            parent.isLoading = false
        }
    }
}

public struct YouTubeTutorialCardView: View {
    @Environment(\.colorScheme) private var colorScheme

    public let videoID: String

    @State private var isLoading = true

    public init(videoID: String) {
        self.videoID = videoID
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text("Video Tutorial")
                    .font(.headline)

                Spacer()

                if let watchURL = ExerciseGuides.youtubeWatchURL(videoID: videoID) {
                    Link(destination: watchURL) {
                        Label("YouTube", systemImage: "arrow.up.right.square")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                    }
                }
            }

            ZStack {
                Color.black
                YouTubeEmbedPlayerView(videoID: videoID, isLoading: $isLoading)
                if isLoading {
                    ProgressView()
                        .tint(.white)
                }
            }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
            )
        }
        .fitTrackCard(padding: 16)
    }
}
