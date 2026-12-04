import SwiftUI

public struct ConfettiOverlayView: View {
    private struct Piece: Identifiable {
        let id: Int
        let color: Color
        let startXFraction: Double
        let burstX: Double
        let burstY: Double
        let endX: Double
        let delay: Double
        let duration: Double
        let width: Double
        let height: Double
        let isRibbon: Bool
    }

    private static let palette: [Color] = [
        AppTheme.coralOrange,
        AppTheme.electricBlue,
        AppTheme.tealCyan,
        AppTheme.deepNavy,
        Color(hex: 0xF59E0B),
        AppTheme.skyAccent,
    ]

    private let pieces: [Piece] = (0..<42).map { idx in
        let angle = (Double(idx) / 42.0) * Double.pi * 2.0 + Double(idx % 3) * 0.18
        let spread = 70.0 + Double(idx % 7) * 24.0
        let burstX = cos(angle) * spread
        let burstY = -45.0 - abs(sin(angle)) * 85.0 - Double(idx % 4) * 18.0
        let drift = Double((idx % 5) - 2) * 30.0
        return Piece(
            id: idx,
            color: palette[idx % palette.count],
            startXFraction: 0.5 + Double((idx % 9) - 4) * 0.018,
            burstX: burstX,
            burstY: burstY,
            endX: burstX + drift,
            delay: Double(idx % 10) * 0.045,
            duration: 2.8 + Double(idx % 6) * 0.16,
            width: idx % 3 == 0 ? 6 : 9,
            height: idx % 2 == 0 ? 15 : 10,
            isRibbon: idx % 4 == 0
        )
    }

    @State private var startDate = Date()

    public init() {}

    public var body: some View {
        TimelineView(.animation) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startDate)

            Canvas { context, size in
                for piece in pieces {
                    let t = elapsed - piece.delay
                    guard t >= 0, t <= piece.duration else { continue }
                    let p = t / piece.duration
                    let startX = size.width * piece.startXFraction
                    let startY = size.height * 0.16

                    let x: Double
                    let y: Double
                    let opacity: Double
                    if p < 0.18 {
                        let sub = p / 0.18
                        x = startX + piece.burstX * sub
                        y = startY + piece.burstY * sub
                        opacity = sub
                    } else {
                        let sub = (p - 0.18) / 0.82
                        x = startX + piece.burstX + (piece.endX - piece.burstX) * sub
                        y = startY + piece.burstY + (size.height * 0.85) * sub * sub
                        opacity = 1.0 - sub
                    }

                    let rect = CGRect(x: x, y: y, width: piece.width, height: piece.height)
                    let path = Path(roundedRect: rect, cornerRadius: piece.isRibbon ? piece.width / 2 : 2)
                    context.fill(path, with: .color(piece.color.opacity(max(0, opacity))))
                }
            }
            .allowsHitTesting(false)
        }
        .onAppear {
            startDate = Date()
        }
    }
}
