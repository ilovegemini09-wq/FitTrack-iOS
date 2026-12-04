import SwiftUI

public struct ActivityRingView: View {
    public let percentage: Int
    public var size: CGFloat = 148
    public var lineWidth: CGFloat = 16

    public init(percentage: Int, size: CGFloat = 148, lineWidth: CGFloat = 16) {
        self.percentage = percentage
        self.size = size
        self.lineWidth = lineWidth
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
                .trim(from: 0, to: clampedFraction)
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
                .animation(.spring(response: 0.65, dampingFraction: 0.85), value: clampedFraction)

            VStack(spacing: 2) {
                if percentage >= 100 {
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(AppTheme.tealCyan)
                    Text("\(percentage)%")
                        .roundedNumeric(size: 15, weight: .bold)
                } else {
                    Text("\(percentage)%")
                        .roundedNumeric(size: 24, weight: .bold)
                    Text("Weekly Goal")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weekly activity goal \(percentage) percent")
    }
}
