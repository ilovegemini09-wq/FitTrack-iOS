import SwiftUI

public struct BackgroundUpdateToast: View {
    @Environment(\.locale) private var locale
    public let state: ContentDownloadState
    public let onRetry: () -> Void
    public let onDismiss: () -> Void

    public init(
        state: ContentDownloadState,
        onRetry: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.state = state
        self.onRetry = onRetry
        self.onDismiss = onDismiss
    }

    public var body: some View {
        if state.isBannerVisible {
            toastPill
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(.spring(response: 0.36, dampingFraction: 0.84), value: state)
        }
    }

    @ViewBuilder
    private var toastPill: some View {
        let content = HStack(spacing: 10) {
            leadingIcon
            statusText
            Spacer(minLength: 4)
            trailingAction
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 420)

        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular, in: .capsule)
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        }
    }

    @ViewBuilder
    private var leadingIcon: some View {
        switch state {
        case .downloading, .applying:
            ProgressView()
                .controlSize(.small)
                .tint(AppTheme.electricBlue)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.green)
                .contentTransition(.symbolEffect(.replace))
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(AppTheme.coralOrange)
                .contentTransition(.symbolEffect(.replace))
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var statusText: some View {
        switch state {
        case .downloading(let progress):
            let pct = Int((min(1.0, max(0.0, progress)) * 100).rounded())
            Text(L10n.format("Updating content… %lld%%", locale: locale, pct))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(.primary)
                .lineLimit(1)
        case .applying:
            Text(L10n.string("Applying update…", locale: locale))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
        case .completed(let version):
            Text(L10n.format("Content updated to v%lld", locale: locale, version))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
        case .failed(let message):
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var trailingAction: some View {
        switch state {
        case .failed:
            Button(L10n.string("Retry", locale: locale)) {
                onRetry()
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(AppTheme.electricBlue)
            .buttonStyle(.plain)

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("Dismiss", locale: locale))
        case .completed:
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("Dismiss", locale: locale))
        default:
            EmptyView()
        }
    }
}
