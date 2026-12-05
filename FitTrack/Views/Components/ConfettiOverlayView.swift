import SwiftUI

private struct ConfettiPiece: Identifiable, Sendable {
    enum ShapeKind: Sendable {
        case ribbon
        case rect
        case circle
        case diamond
    }

    let id: Int
    let colorHex: UInt32
    let startXFraction: Double
    let startYFraction: Double
    let burstX: Double
    let burstY: Double
    let endX: Double
    let swayAmplitude: Double
    let swayFrequency: Double
    let spinSpeed: Double
    let initialAngle: Double
    let delay: Double
    let duration: Double
    let width: Double
    let height: Double
    let shape: ShapeKind
}

private struct ConfettiRenderer: Sendable {
    static let paletteHex: [UInt32] = [
        0xFF5E2B, // coralOrange
        0x0066CC, // electricBlue
        0x00B4A6, // tealCyan
        0xF59E0B, // gold
        0x38BDF8, // skyAccent
        0xEC4899, // pinkAccent
    ]

    static let maxEndTime: Double = 3.9

    let pieces: [ConfettiPiece] = (0..<56).map { idx in
        let isSecondWave = idx >= 36
        let waveIdx = isSecondWave ? idx - 36 : idx
        let waveCount = isSecondWave ? 20.0 : 36.0
        let angle = (Double(waveIdx) / waveCount) * Double.pi * 2.0 + Double(idx % 3) * 0.21
        let spread = (isSecondWave ? 90.0 : 75.0) + Double(idx % 7) * 26.0
        let burstX = cos(angle) * spread
        let burstY = -55.0 - abs(sin(angle)) * 105.0 - Double(idx % 5) * 16.0
        let drift = Double((idx % 7) - 3) * 28.0
        let shape: ConfettiPiece.ShapeKind = switch idx % 4 {
        case 0: .ribbon
        case 1: .diamond
        case 2: .circle
        default: .rect
        }
        return ConfettiPiece(
            id: idx,
            colorHex: paletteHex[idx % paletteHex.count],
            startXFraction: 0.5 + Double((idx % 9) - 4) * 0.016,
            startYFraction: isSecondWave ? 0.12 : 0.16,
            burstX: burstX,
            burstY: burstY,
            endX: burstX + drift,
            swayAmplitude: 8.0 + Double(idx % 4) * 5.0,
            swayFrequency: 3.5 + Double(idx % 3) * 1.4,
            spinSpeed: (idx % 2 == 0 ? 1.0 : -1.0) * (4.0 + Double(idx % 5) * 1.6),
            initialAngle: Double(idx) * 0.5,
            delay: (isSecondWave ? 0.35 : 0.0) + Double(idx % 10) * 0.032,
            duration: 2.5 + Double(idx % 6) * 0.16,
            width: shape == .ribbon ? 5.5 : 8.5,
            height: shape == .ribbon ? 16.0 : 9.5,
            shape: shape
        )
    }

    func draw(in context: inout GraphicsContext, size: CGSize, elapsed: Double) {
        for piece in pieces {
            let t = elapsed - piece.delay
            guard t >= 0, t <= piece.duration else { continue }
            let p = t / piece.duration
            let startX = size.width * piece.startXFraction
            let startY = size.height * piece.startYFraction

            let x: Double
            let y: Double
            let opacity: Double
            if p < 0.18 {
                let sub = p / 0.18
                let easeOut = 1.0 - pow(1.0 - sub, 2.0)
                x = startX + piece.burstX * easeOut
                y = startY + piece.burstY * easeOut
                opacity = sub
            } else {
                let sub = (p - 0.18) / 0.82
                let sway = sin(t * piece.swayFrequency) * piece.swayAmplitude * sub
                x = startX + piece.burstX + (piece.endX - piece.burstX) * sub + sway
                y = startY + piece.burstY + (size.height * 0.85) * sub * sub
                opacity = sub > 0.72 ? max(0, (1.0 - sub) / 0.28) : 1.0
            }

            let angle = Angle(radians: piece.initialAngle + t * piece.spinSpeed)
            let tumbleScale = 0.45 + 0.55 * abs(cos(t * piece.spinSpeed * 0.7))

            var pieceContext = context
            pieceContext.translateBy(x: x, y: y)
            pieceContext.rotate(by: angle)
            pieceContext.scaleBy(x: 1.0, y: tumbleScale)

            let rect = CGRect(
                x: -piece.width / 2.0,
                y: -piece.height / 2.0,
                width: piece.width,
                height: piece.height
            )
            let path: Path
            switch piece.shape {
            case .ribbon:
                path = Path(roundedRect: rect, cornerRadius: piece.width / 2.0)
            case .rect:
                path = Path(roundedRect: rect, cornerRadius: 2.0)
            case .circle:
                path = Path(ellipseIn: CGRect(x: -4.0, y: -4.0, width: 8.0, height: 8.0))
            case .diamond:
                var d = Path()
                d.move(to: CGPoint(x: 0, y: -5.5))
                d.addLine(to: CGPoint(x: 4.5, y: 0))
                d.addLine(to: CGPoint(x: 0, y: 5.5))
                d.addLine(to: CGPoint(x: -4.5, y: 0))
                d.closeSubpath()
                path = d
            }

            let color = Color(hex: piece.colorHex, opacity: max(0, min(1, opacity)))
            pieceContext.fill(path, with: .color(color))
        }
    }
}

public struct ConfettiOverlayView: View {
    private let renderer = ConfettiRenderer()

    @State private var startDate = Date()
    @State private var isFinished = false

    public init() {}

    public var body: some View {
        TimelineView(.animation(paused: isFinished)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startDate)

            Canvas { context, size in
                renderer.draw(in: &context, size: size, elapsed: elapsed)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            startDate = Date()
            isFinished = false
        }
        .task {
            try? await Task.sleep(for: .seconds(ConfettiRenderer.maxEndTime))
            isFinished = true
        }
    }
}
