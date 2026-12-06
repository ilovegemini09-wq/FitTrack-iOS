import SwiftUI

public struct ProfileAvatarView: View {
    public let config: AvatarConfig
    public let initials: String
    public var size: CGFloat = 56
    public var showEditBadge: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    public init(
        config: AvatarConfig,
        initials: String,
        size: CGFloat = 56,
        showEditBadge: Bool = false
    ) {
        self.config = config
        self.initials = initials
        self.size = size
        self.showEditBadge = showEditBadge
    }

    public var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: config.accentHex),
                            AppTheme.tealCyan,
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay {
                    avatarContent
                }
                .overlay(
                    Circle()
                        .strokeBorder(
                            Color.white.opacity(colorScheme == .dark ? 0.22 : 0.65),
                            lineWidth: 1.5
                        )
                )
                .shadow(color: Color(hex: config.accentHex).opacity(0.24), radius: 6, x: 0, y: 3)

            if showEditBadge {
                Image(systemName: "pencil.circle.fill")
                    .font(.system(size: max(16, size * 0.28)))
                    .foregroundStyle(.white, AppTheme.electricBlue)
                    .background(Circle().fill(AppTheme.cardBackground(for: colorScheme)))
                    .offset(x: 2, y: 2)
            }
        }
    }

    @ViewBuilder
    private var avatarContent: some View {
        switch config.style {
        case .initials, .customImage:
            // Future-ready: customImage will load generated/selected avatar file when added.
            Text(initials)
                .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        case .symbol:
            Image(systemName: config.symbolName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}
