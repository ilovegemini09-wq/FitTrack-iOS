import SwiftUI

public struct ActivityRingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let percentage: Int
    public var size: CGFloat = 148
    public var lineWidth: CGFloat = 16
    public var activationToken: Int = 0

    @State private var animatedFraction: Double = 0
    @State private var animatedPercent: Double = 0
    @State private var hasAppeared = false
    @State private var lastAnimatedToken: Int = -1
    @State private var replayTask: Task<Void, Never>?

    public init(
        percentage: Int,
        size: CGFloat = 148,
        lineWidth: CGFloat = 16,
        activationToken: Int = 0
    ) {
        self.percentage = percentage
        self.size = size
        self.lineWidth = lineWidth
        self.activationToken = activationToken
    }

    private var clampedFraction: Double {
        Double(max(0, min(100, percentage))) / 100.0
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(
                    AppTheme.coralOrange.opacity(0.16),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )

            Circle()
                .trim(from: 0, to: animatedFraction)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [AppTheme.coralOrange, AppTheme.tealCyan]),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 2) {
                if percentage >= 100 {
                    Image(systemName: "checkmark")
                        .font(.system(size: size >= 100 ? 22 : 16, weight: .bold))
                        .foregroundStyle(AppTheme.tealCyan)
                        .symbolEffect(.bounce, value: activationToken)
                    CountingNumberText(value: animatedPercent) { val in
                        "\(Int(val.rounded()))%"
                    }
                    .roundedNumeric(size: size >= 100 ? 15 : 12, weight: .bold)
                } else {
                    CountingNumberText(value: animatedPercent) { val in
                        "\(Int(val.rounded()))%"
                    }
                    .roundedNumeric(size: size >= 100 ? 24 : 18, weight: .bold)
                    if size >= 80 {
                        Text("Weekly Goal")
                            .font(.system(size: size >= 100 ? 11 : 9, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            if !hasAppeared {
                hasAppeared = true
                lastAnimatedToken = activationToken
                replayRing(fromZero: true)
            } else if activationToken > 0 && activationToken != lastAnimatedToken {
                lastAnimatedToken = activationToken
                replayRing(fromZero: true)
            } else {
                animatedFraction = clampedFraction
                animatedPercent = Double(percentage)
            }
        }
        .onChange(of: activationToken) { _, newToken in
            guard newToken > 0, newToken != lastAnimatedToken else { return }
            lastAnimatedToken = newToken
            replayRing(fromZero: true)
        }
        .onChange(of: percentage) { _, _ in
            replayRing(fromZero: false)
        }
        .onDisappear {
            if replayTask != nil {
                replayTask?.cancel()
                replayTask = nil
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    animatedFraction = clampedFraction
                    animatedPercent = Double(percentage)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.format("Weekly activity goal %lld percent", percentage))
    }

    private func replayRing(fromZero: Bool) {
        replayTask?.cancel()
        replayTask = nil
        let targetFraction = clampedFraction
        let targetPct = Double(percentage)
        if reduceMotion {
            animatedFraction = targetFraction
            animatedPercent = targetPct
            return
        }
        if fromZero {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                animatedFraction = 0
                animatedPercent = 0
            }
            replayTask = Task { @MainActor in
                await Task.yield()
                try? await Task.sleep(for: .milliseconds(16))
                guard !Task.isCancelled else { return }
                withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.78)) {
                    animatedFraction = targetFraction
                    animatedPercent = targetPct
                }
                replayTask = nil
            }
        } else {
            withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.78)) {
                animatedFraction = targetFraction
                animatedPercent = targetPct
            }
        }
    }
}
