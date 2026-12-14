import SwiftUI

public struct RestTimerDockView: View {
    @Environment(\.responsiveLayout) private var layout

    public let restTimer: RestTimerManager
    public let onAdjust: (Int) -> Void
    public let onSkip: () -> Void

    public init(
        restTimer: RestTimerManager,
        onAdjust: @escaping (Int) -> Void,
        onSkip: @escaping () -> Void
    ) {
        self.restTimer = restTimer
        self.onAdjust = onAdjust
        self.onSkip = onSkip
    }

    public var body: some View {
        let compact = layout.isCompactHeight

        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let remaining = restTimer.remainingSeconds(at: context.date)
            let progress = restTimer.progressFraction(at: context.date)

            if remaining > 0 {
                VStack(spacing: compact ? 6 : 10) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(AppTheme.electricBlue.opacity(0.14))
                                .frame(width: compact ? 28 : 34, height: compact ? 28 : 34)
                            Image(systemName: "timer")
                                .font(.system(size: compact ? 13 : 15, weight: .semibold))
                                .foregroundStyle(AppTheme.electricBlue)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text("REST")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                            Text(DateKey.formatDurationMMSS(remaining))
                                .roundedNumeric(size: compact ? 18 : 20, weight: .bold)
                                .foregroundStyle(remaining <= 5 ? AppTheme.coralOrange : Color.primary)
                                .contentTransition(.numericText(countsDown: true))
                        }

                        Spacer()

                        if #available(iOS 26.0, *) {
                            GlassEffectContainer(spacing: 6) {
                                HStack(spacing: 6) {
                                    Button("-15s") { onAdjust(-15) }
                                        .nativeNumeric(.caption, weight: .semibold)
                                        .buttonStyle(.glass)
                                        .tint(.primary)

                                    Button("+15s") { onAdjust(15) }
                                        .nativeNumeric(.caption, weight: .semibold)
                                        .buttonStyle(.glass)
                                        .tint(.primary)

                                    Button("Skip") { onSkip() }
                                        .font(.caption.weight(.semibold))
                                        .buttonStyle(.glassProminent)
                                        .tint(AppTheme.electricBlue)
                                }
                            }
                        } else {
                            HStack(spacing: 6) {
                                Button("-15s") { onAdjust(-15) }
                                    .nativeNumeric(.caption, weight: .semibold)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, compact ? 5 : 7)
                                    .background(Color.primary.opacity(0.08))
                                    .clipShape(Capsule())
                                    .buttonStyle(.liquidGlassPill)

                                Button("+15s") { onAdjust(15) }
                                    .nativeNumeric(.caption, weight: .semibold)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, compact ? 5 : 7)
                                    .background(Color.primary.opacity(0.08))
                                    .clipShape(Capsule())
                                    .buttonStyle(.liquidGlassPill)

                                Button("Skip") { onSkip() }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, compact ? 5 : 7)
                                    .background(AppTheme.electricBlue)
                                    .clipShape(Capsule())
                                    .buttonStyle(.liquidGlassPill)
                            }
                        }
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [AppTheme.electricBlue, AppTheme.tealCyan],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(0, geo.size.width * progress))
                        }
                    }
                    .frame(height: compact ? 5 : 6)
                }
                .padding(.horizontal, compact ? 14 : 16)
                .padding(.vertical, compact ? 8 : 12)
                .liquidGlassRoundedRect(cornerRadius: 24, interactive: true)
                .onChange(of: remaining) { _, newValue in
                    if newValue <= 0 {
                        restTimer.checkExpiration(at: context.date, playAlertIfExpired: true)
                    }
                }
            } else {
                Color.clear
                    .frame(height: 0)
                    .onAppear {
                        restTimer.checkExpiration(at: context.date, playAlertIfExpired: true)
                    }
            }
        }
    }
}
