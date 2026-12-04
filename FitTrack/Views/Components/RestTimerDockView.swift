import SwiftUI

public struct RestTimerDockView: View {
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
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let remaining = restTimer.remainingSeconds(at: context.date)
            let progress = restTimer.progressFraction(at: context.date)

            if remaining > 0 {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(AppTheme.electricBlue.opacity(0.14))
                                .frame(width: 34, height: 34)
                            Image(systemName: "timer")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(AppTheme.electricBlue)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text("REST")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                            Text(DateKey.formatDurationMMSS(remaining))
                                .roundedNumeric(size: 20, weight: .bold)
                        }

                        Spacer()

                        HStack(spacing: 6) {
                            Button("-15s") { onAdjust(-15) }
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(Color.primary.opacity(0.08))
                                .clipShape(Capsule())

                            Button("+15s") { onAdjust(15) }
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(Color.primary.opacity(0.08))
                                .clipShape(Capsule())

                            Button("Skip") { onSkip() }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(AppTheme.electricBlue)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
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
                    .frame(height: 6)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.14), radius: 12, x: 0, y: 4)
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
