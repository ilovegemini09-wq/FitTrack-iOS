import SwiftUI

public enum UpdatePromptMode: Identifiable, Equatable {
    case contentOTA(ContentManifest, downloadBytes: Int)
    case binaryApp(AppReleaseInfo)

    public var id: String {
        switch self {
        case .contentOTA(let manifest, _):
            return "ota-\(manifest.contentVersion)"
        case .binaryApp(let release):
            return "bin-\(release.tagName)"
        }
    }
}

public struct UpdatePromptSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    public let mode: UpdatePromptMode
    public let onUpdate: () -> Void
    public let onRemindLater: () -> Void
    public let onCancel: () -> Void

    @State private var hapticTrigger = 0

    public init(
        mode: UpdatePromptMode,
        onUpdate: @escaping () -> Void,
        onRemindLater: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.mode = mode
        self.onUpdate = onUpdate
        self.onRemindLater = onRemindLater
        self.onCancel = onCancel
    }

    public var body: some View {
        NavigationStack {
            promptScrollContent
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        closeButton
                    }
                }
                .applySoftScrollEdgeEffects()
                .applyBottomActionBar {
                    actionButtons
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.impact(weight: .light), trigger: hapticTrigger)
    }

    @ViewBuilder
    private var promptScrollContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection
                detailsCard
                if case .contentOTA = mode {
                    backgroundHintRow
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private var headerSection: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14))
                    .frame(width: 56, height: 56)

                Image(systemName: iconName)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(accentColor)
                    .symbolRenderingMode(.hierarchical)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(headerTitle)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                HStack(spacing: 8) {
                    Text(versionBadgeText)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(accentColor.opacity(colorScheme == .dark ? 0.20 : 0.12))
                        .clipShape(Capsule())

                    if let sizeLabel = formattedSize {
                        Text(sizeLabel)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(notesHeader, systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text(releaseNotesBody)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if case .binaryApp = mode {
                Divider()
                    .padding(.vertical, 2)
                Label(
                    L10n.string("This update includes native app changes and installs via App Store / SideStore.", locale: locale),
                    systemImage: "arrow.up.forward.app"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var backgroundHintRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "bolt.shield.fill")
                .font(.subheadline)
                .foregroundStyle(AppTheme.tealCyan)
            Text(L10n.string("Updates in the background — no reinstall required.", locale: locale))
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var closeButton: some View {
        if #available(iOS 26.0, *) {
            Button(role: .close) {
                hapticTrigger += 1
                onRemindLater()
                dismiss()
            }
        } else {
            Button {
                hapticTrigger += 1
                onRemindLater()
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .accessibilityLabel(L10n.string("Remind Later", locale: locale))
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        VStack(spacing: 10) {
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: 10) {
                    VStack(spacing: 10) {
                        Button {
                            hapticTrigger += 1
                            onUpdate()
                            dismiss()
                        } label: {
                            Label(primaryButtonTitle, systemImage: primaryButtonIcon)
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                        .tint(accentColor)

                        HStack(spacing: 10) {
                            Button {
                                hapticTrigger += 1
                                onCancel()
                                dismiss()
                            } label: {
                                Text(L10n.string("Cancel", locale: locale))
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.large)

                            Button {
                                hapticTrigger += 1
                                onRemindLater()
                                dismiss()
                            } label: {
                                Text(L10n.string("Remind Later", locale: locale))
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.large)
                        }
                    }
                }
            } else {
                Button {
                    hapticTrigger += 1
                    onUpdate()
                    dismiss()
                } label: {
                    Label(primaryButtonTitle, systemImage: primaryButtonIcon)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(accentColor)

                HStack(spacing: 10) {
                    Button {
                        hapticTrigger += 1
                        onCancel()
                        dismiss()
                    } label: {
                        Text(L10n.string("Cancel", locale: locale))
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Button {
                        hapticTrigger += 1
                        onRemindLater()
                        dismiss()
                    } label: {
                        Text(L10n.string("Remind Later", locale: locale))
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    // MARK: - Presentation Strings

    private var accentColor: Color {
        switch mode {
        case .contentOTA: return AppTheme.electricBlue
        case .binaryApp: return AppTheme.coralOrange
        }
    }

    private var iconName: String {
        switch mode {
        case .contentOTA: return "arrow.down.circle.fill"
        case .binaryApp: return "app.badge.fill"
        }
    }

    private var headerTitle: String {
        switch mode {
        case .contentOTA:
            return L10n.string("Content Update Available", locale: locale)
        case .binaryApp:
            return L10n.string("App Update Available", locale: locale)
        }
    }

    private var versionBadgeText: String {
        switch mode {
        case .contentOTA(let manifest, _):
            return L10n.format("Content v%lld", locale: locale, manifest.contentVersion)
        case .binaryApp(let release):
            return release.shortLabel
        }
    }

    private var notesHeader: String {
        switch mode {
        case .contentOTA(let manifest, _):
            let title = manifest.localizedTitle(locale: locale)
            return title.isEmpty ? L10n.string("What's New", locale: locale) : title
        case .binaryApp:
            return L10n.string("What's New", locale: locale)
        }
    }

    private var releaseNotesBody: String {
        switch mode {
        case .contentOTA(let manifest, _):
            let notes = manifest.localizedReleaseNotes(locale: locale)
            return notes.isEmpty
                ? L10n.string("Includes refreshed exercises, form guides, workout programs, or coach tuning.", locale: locale)
                : notes
        case .binaryApp(let release):
            return release.releaseNotes.isEmpty
                ? L10n.string("A new version of FitTrack is ready to install.", locale: locale)
                : release.releaseNotes
        }
    }

    private var formattedSize: String? {
        let bytes: Int?
        switch mode {
        case .contentOTA(_, let downloadBytes):
            bytes = downloadBytes > 0 ? downloadBytes : nil
        case .binaryApp(let release):
            bytes = release.assetSizeBytes
        }
        guard let bytes else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private var primaryButtonTitle: String {
        switch mode {
        case .contentOTA:
            return L10n.string("Update", locale: locale)
        case .binaryApp:
            return L10n.string("Update Now", locale: locale)
        }
    }

    private var primaryButtonIcon: String {
        switch mode {
        case .contentOTA: return "arrow.down.circle.fill"
        case .binaryApp: return "arrow.up.forward.app.fill"
        }
    }
}

private extension View {
    @ViewBuilder
    func applySoftScrollEdgeEffects() -> some View {
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        } else {
            self
        }
    }

    @ViewBuilder
    func applyBottomActionBar<BarContent: View>(@ViewBuilder _ content: () -> BarContent) -> some View {
        if #available(iOS 26.0, *) {
            self.safeAreaBar(edge: .bottom, spacing: 0) {
                content()
            }
        } else {
            self.safeAreaInset(edge: .bottom, spacing: 0) {
                content()
                    .background(.ultraThinMaterial)
            }
        }
    }
}
