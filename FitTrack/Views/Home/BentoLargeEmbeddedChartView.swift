import Charts
import SwiftUI

// MARK: - Embedded Swift Chart for Large (2x2) Bento Cards

struct BentoLargeEmbeddedChartView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let payload: HomeBlockDetailPayload
    let accentColor: Color
    let timeframeLabel: String
    let emptyMessage: String
    let animProgress: Double

    @State private var beaconPulse = false

    private var yBounds: ClosedRange<Double> {
        let values = payload.points.map(\.value)
        let ref = payload.referenceValue ?? 0
        if payload.chartStyle == .bar {
            let maxVal = max(1.0, max(values.max() ?? 1.0, ref))
            return 0...(maxVal * 1.12)
        } else {
            let minPoint = min(values.min() ?? 0, ref > 0 ? ref : (values.min() ?? 0))
            let maxPoint = max(values.max() ?? 1.0, ref)
            let span = max(1.0, maxPoint - minPoint)
            let lower = max(0, minPoint - span * 0.15)
            let upper = maxPoint + span * 0.15
            return lower...max(lower + 1.0, upper)
        }
    }

    var body: some View {
        let points = payload.points
        VStack(alignment: .trailing, spacing: 4) {
            Text(timeframeLabel)
                .font(.caption2.weight(.bold)).monospacedDigit()
                .foregroundStyle(accentColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(accentColor.opacity(0.12))
                .clipShape(Capsule())

            if points.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(emptyMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let chart = Chart {
                    ForEach(points) { pt in
                        if payload.chartStyle == .bar {
                            BarMark(
                                x: .value("Period", pt.id),
                                y: .value("Value", pt.value * animProgress)
                            )
                            .foregroundStyle(accentColor.gradient)
                            .cornerRadius(points.count <= 14 ? 4 : 2)
                        } else {
                            AreaMark(
                                x: .value("Period", pt.id),
                                y: .value("Value", pt.value)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [accentColor.opacity(0.26), accentColor.opacity(0.02)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .interpolationMethod(.catmullRom)

                            LineMark(
                                x: .value("Period", pt.id),
                                y: .value("Value", pt.value)
                            )
                            .foregroundStyle(accentColor)
                            .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                            .interpolationMethod(.catmullRom)

                            if let last = points.last, pt.id == last.id {
                                PointMark(
                                    x: .value("Period", pt.id),
                                    y: .value("Value", pt.value)
                                )
                                .foregroundStyle(accentColor.opacity(beaconPulse ? 0.16 : 0.42))
                                .symbolSize(beaconPulse ? 140 : 60)

                                PointMark(
                                    x: .value("Period", pt.id),
                                    y: .value("Value", pt.value)
                                )
                                .foregroundStyle(accentColor)
                                .symbolSize(36)
                            } else if points.count <= 16 {
                                PointMark(
                                    x: .value("Period", pt.id),
                                    y: .value("Value", pt.value)
                                )
                                .foregroundStyle(accentColor)
                                .symbolSize(18)
                            }
                        }
                    }

                    if let refVal = payload.referenceValue, refVal > 0 {
                        RuleMark(y: .value("Target", refVal))
                            .foregroundStyle(Color.secondary.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                }
                .chartYScale(domain: yBounds)
                .chartXAxis {
                    let strideCount = max(1, points.count / 4)
                    let visibleIDs = Set(
                        points.enumerated().compactMap { idx, pt in
                            (idx == 0 || idx == points.count - 1 || idx % strideCount == 0) ? pt.id : nil
                        }
                    )
                    AxisMarks(values: points.map(\.id)) { value in
                        if let id = value.as(String.self),
                           visibleIDs.contains(id),
                           let match = points.first(where: { $0.id == id }) {
                            AxisValueLabel {
                                Text(match.label)
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(Color.secondary.opacity(0.2))
                        AxisValueLabel()
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }

                if payload.chartStyle == .lineArea {
                    chart
                        .mask {
                            GeometryReader { geo in
                                Rectangle()
                                    .frame(width: max(0, geo.size.width * animProgress))
                            }
                        }
                        .onAppear {
                            if !reduceMotion && !beaconPulse {
                                withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) {
                                    beaconPulse = true
                                }
                            }
                        }
                } else {
                    chart
                }
            }
        }
        .allowsHitTesting(false)
    }
}
