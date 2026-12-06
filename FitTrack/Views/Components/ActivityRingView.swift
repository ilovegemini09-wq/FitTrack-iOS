import SwiftUI

public struct ActivityRingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let percentage: Int
    public var size: CGFloat = 148
    public var lineWidth: CGFloat = 16
    public var activationToken: Int = 0

    @State private var animatedFraction: Double = 0
    @State private var animatedPercent: Double = 0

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
            replayRing(fromZero: true)
        }
        .onChange(of: activationToken) { _, _ in
            replayRing(fromZero: true)
        }
        .onChange(of: percentage) { _, _ in
            replayRing(fromZero: false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weekly activity goal \(percentage) percent")
    }

    private func replayRing(fromZero: Bool) {
        let targetFraction = clampedFraction
        let targetPct = Double(percentage)
        if reduceMotion {
            animatedFraction = targetFraction
            animatedPercent = targetPct
            return
        }
        if fromZero {
            animatedFraction = 0
            animatedPercent = 0
        }
        withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.78)) {
            animatedFraction = targetFraction
            animatedPercent = targetPct
        }
    }
}
