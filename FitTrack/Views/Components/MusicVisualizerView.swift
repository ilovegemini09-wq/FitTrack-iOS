import SwiftUI

public enum MusicVisualizerStyle: Sendable {
    case compact
    case expanded
}

public struct MusicVisualizerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let style: MusicVisualizerStyle
    public let timeline: PlaybackTimelineSnapshot
    public let beatProfile: TrackBeatProfile
    public let isPlaying: Bool
    public let accentColors: [Color]

    public init(
        style: MusicVisualizerStyle,
        timeline: PlaybackTimelineSnapshot,
        beatProfile: TrackBeatProfile,
        isPlaying: Bool,
        accentColors: [Color] = [AppTheme.electricBlue, AppTheme.tealCyan]
    ) {
        self.style = style
        self.timeline = timeline
        self.beatProfile = beatProfile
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
        style == .compact ? 22 : 38
    }

    public nonisolated static func beatPhase(elapsedSeconds: TimeInterval, bpm: Double) -> Double {
        guard elapsedSeconds.isFinite, elapsedSeconds >= 0, bpm.isFinite, bpm > 0 else {
            return 0
        }
        return elapsedSeconds * (bpm / 60.0)
    }

    public nonisolated static func songProgressEnergy(progress: Double) -> Double {
        let p = min(1.0, max(0.0, progress.isFinite ? progress : 0.5))
        if p < 0.08 {
            return 0.74 + (p / 0.08) * 0.26
        }
        if p > 0.90 {
            return 1.0 - ((p - 0.90) / 0.10) * 0.24
        }
        return 0.94 + 0.08 * sin(((p - 0.08) / 0.82) * .pi * 2.0)
    }

    public nonisolated static func barHeightFraction(
        barIndex: Int,
        barCount: Int,
        elapsedSeconds: TimeInterval,
        durationSeconds: TimeInterval,
        beatProfile: TrackBeatProfile,
        isPlaying: Bool,
        reduceMotion: Bool
    ) -> CGFloat {
        let count = max(1, barCount)
        let idx = max(0, min(count - 1, barIndex))
        let normalizedPos = count > 1 ? Double(idx) / Double(count - 1) : 0.5
        let envelope = 0.76 + 0.24 * sin(normalizedPos * .pi)

        if !isPlaying {
            let calm = 0.18 + 0.08 * sin(normalizedPos * .pi)
            return CGFloat(min(0.30, max(0.16, calm)))
        }

        if reduceMotion {
            let staticPattern = 0.38 + 0.48 * abs(sin(Double(idx + 1) * 1.37 + Double(beatProfile.trackSeed % 7)))
            return CGFloat(min(1.0, max(0.22, staticPattern * envelope)))
        }

        let phase = beatPhase(elapsedSeconds: elapsedSeconds, bpm: beatProfile.bpm)
        let beatFrac = phase - floor(phase)
        let beatKick = pow(1.0 - beatFrac, 2.2)
        let smoothKick = 0.85 * beatKick + 0.15 * (0.5 + 0.5 * cos(beatFrac * .pi * 2.0))

        let halfPhase = phase * 2.0
        let halfFrac = halfPhase - floor(halfPhase)
        let subBeat = pow(1.0 - halfFrac, 2.5)

        let downbeatBoost = (Int(floor(phase)) % 4 == 0) ? 1.12 : 1.0

        // Blend toward smooth flowing motion for calm/ballad or fallback-tempo songs
        var flowBlend = 0.0
        if beatProfile.source == .fallback {
            flowBlend = beatProfile.bpm < 95.0 ? 1.0 : 0.75
        } else if beatProfile.bpm < 95.0 {
            flowBlend = min(1.0, max(0.55, ((95.0 - beatProfile.bpm) / 25.0) + 0.55))
        } else if beatProfile.energy < 0.62 {
            flowBlend = min(0.75, ((0.62 - beatProfile.energy) / 0.27) * 0.75)
        }

        // Deterministic per-bar phase & band weighting seeded from the track
        let barHash = beatProfile.trackSeed &+ UInt64(idx + 1) &* 0x9E37_79B9_7F4A_7C15
        let seededPhase = Double(barHash % 360) * (.pi / 180.0)
        let bandGain = 0.86 + 0.30 * (Double((barHash >> 8) % 100) / 100.0)

        let centerDist = abs(normalizedPos - 0.5) * 2.0
        let bassWeight = max(0.0, 1.0 - centerDist * 0.85)
        let trebleWeight = centerDist
        let shimmer = 0.5 + 0.5 * sin(phase * .pi * 4.0 + seededPhase)
        let shimmerGain = 0.38 * (1.0 - flowBlend * 0.78)

        let snappyPulse =
            bassWeight * (smoothKick * downbeatBoost) +
            (1.0 - centerDist * 0.4) * 0.46 * subBeat +
            trebleWeight * (0.50 * subBeat + shimmerGain * shimmer)

        let breathWave = 0.5 - 0.5 * cos(phase * .pi * 2.0 + seededPhase * 0.35)
        let travelingWave = 0.5 + 0.5 * sin(phase * .pi - normalizedPos * .pi * 1.4 + seededPhase * 0.25)
        let smoothPulse = 0.58 * breathWave + 0.42 * travelingWave

        let blendedPulse = snappyPulse * (1.0 - flowBlend) + smoothPulse * flowBlend

        let progress = durationSeconds > 0 ? min(1.0, max(0.0, elapsedSeconds / durationSeconds)) : 0.5
        let progressScale = songProgressEnergy(progress: progress)
        let energyScale = min(1.0, max(0.35, beatProfile.energy))

        let scaledInput = max(0.0, blendedPulse * bandGain * 1.28)
        let compressed = pow(min(1.35, scaledInput) / 1.35, 0.74)
        let dynamicWeight = envelope * (0.86 + 0.14 * progressScale) * (0.82 + 0.18 * energyScale)
        let height = 0.16 + compressed * 0.84 * dynamicWeight
        return CGFloat(min(1.0, max(0.16, height)))
    }

    public var body: some View {
        TimelineView(.animation(paused: !isPlaying || reduceMotion)) { context in
            let elapsed = timeline.interpolatedPosition(at: context.date)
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
                        elapsedSeconds: elapsed,
                        durationSeconds: timeline.durationSec,
                        beatProfile: beatProfile,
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
        }
        .accessibilityHidden(true)
    }
}
