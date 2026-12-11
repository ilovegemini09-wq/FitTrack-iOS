import SwiftUI

public enum MusicVisualizerStyle: Sendable {
    case compact
    case expanded
}

public struct MusicVisualizerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let style: MusicVisualizerStyle
    public let isPlaying: Bool
    public let accentColors: [Color]

    public init(
        style: MusicVisualizerStyle,
        isPlaying: Bool,
        accentColors: [Color] = [AppTheme.electricBlue, AppTheme.tealCyan]
    ) {
        self.style = style
        self.isPlaying = isPlaying
        self.accentColors = accentColors
    }

    private var barCount: Int {
        style == .compact ? 5 : 14
    }

    private var barWidth: CGFloat {
        style == .compact ? 2.5 : 3.5
    }

    private var barSpacing: CGFloat {
        style == .compact ? 2.5 : 3.5
    }

    private var maxHeight: CGFloat {
        style == .compact ? 18 : 26
    }

    public nonisolated static func barHeightFraction(
        barIndex: Int,
        barCount: Int,
        time: TimeInterval,
        isPlaying: Bool,
        reduceMotion: Bool
    ) -> CGFloat {
        let count = max(1, barCount)
        let idx = max(0, min(count - 1, barIndex))
        let normalizedPos = count > 1 ? Double(idx) / Double(count - 1) : 0.5
        // Gentle bell curve so center bars rise slightly higher than outer bars
        let envelope = 0.68 + 0.32 * sin(normalizedPos * .pi)

        if !isPlaying {
            let calm = 0.20 + 0.06 * sin(normalizedPos * .pi)
            return CGFloat(min(0.30, max(0.16, calm)))
        }

        if reduceMotion {
            let staticPattern = 0.42 + 0.36 * abs(sin(Double(idx + 1) * 1.3))
            return CGFloat(min(1.0, max(0.22, staticPattern * envelope)))
        }

        let safeTime = time.isFinite ? time : 0
        let waveA = sin(safeTime * 6.2 + Double(idx) * 0.85)
        let waveB = sin(safeTime * 9.4 - Double(idx) * 1.15)
        let combined = (waveA * 0.55 + waveB * 0.45 + 1.0) * 0.5
        let height = 0.22 + combined * 0.78 * envelope
        return CGFloat(min(1.0, max(0.16, height)))
    }

    public var body: some View {
        TimelineView(.animation(paused: !isPlaying || reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let gradient = LinearGradient(
                colors: accentColors.isEmpty ? [AppTheme.electricBlue, AppTheme.tealCyan] : accentColors,
                startPoint: .bottom,
                endPoint: .top
            )

            HStack(alignment: .center, spacing: barSpacing) {
                ForEach(0..<barCount, id: \.self) { idx in
                    let fraction = Self.barHeightFraction(
                        barIndex: idx,
                        barCount: barCount,
                        time: time,
                        isPlaying: isPlaying,
                        reduceMotion: reduceMotion
                    )
                    Capsule()
                        .fill(gradient)
                        .opacity(isPlaying ? 0.95 : 0.42)
                        .frame(width: barWidth, height: max(3, maxHeight * fraction))
                }
            }
            .frame(height: maxHeight)
            .padding(.horizontal, style == .expanded ? 12 : 0)
            .padding(.vertical, style == .expanded ? 5 : 0)
            .background {
                if style == .expanded {
                    Capsule()
                        .fill(Color.primary.opacity(0.06))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
