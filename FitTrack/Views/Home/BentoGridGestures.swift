import SwiftUI
import UIKit

// MARK: - Non-Actor Shape & Jiggle Helpers (Swift 6 Safe)

public struct BentoResizeCornerArc: Shape, Sendable {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = min(rect.width, rect.height) * 0.72
        let center = CGPoint(x: rect.maxX - r * 0.55, y: rect.maxY - r * 0.55)
        path.addArc(
            center: center,
            radius: r,
            startAngle: .degrees(5),
            endAngle: .degrees(85),
            clockwise: false
        )
        return path
    }
}

public struct BentoJiggleModifier: ViewModifier {
    public let isEditing: Bool
    public let isDragging: Bool
    public let index: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wobblePhase: Bool = false

    public func body(content: Content) -> some View {
        let active = isEditing && !isDragging && !reduceMotion
        let angle: Double = active ? (wobblePhase ? 1.05 : -1.05) : 0
        let yShift: CGFloat = active ? (wobblePhase ? -0.6 : 0.6) : 0
        let delay = Double(index % 3) * 0.045

        content
            .rotationEffect(.degrees(angle))
            .offset(y: yShift)
            .onAppear {
                if active {
                    startWobble(delay: delay)
                }
            }
            .onChange(of: active) { _, newValue in
                if newValue {
                    startWobble(delay: delay)
                } else {
                    withAnimation(.easeOut(duration: 0.15)) {
                        wobblePhase = false
                    }
                }
            }
    }

    private func startWobble(delay: Double) {
        wobblePhase = false
        withAnimation(
            .easeInOut(duration: 0.14)
                .repeatForever(autoreverses: true)
                .delay(delay)
        ) {
            wobblePhase = true
        }
    }
}

public extension View {
    func bentoJiggle(isEditing: Bool, isDragging: Bool, index: Int) -> some View {
        modifier(BentoJiggleModifier(isEditing: isEditing, isDragging: isDragging, index: index))
    }
}

// MARK: - Scroll-Safe Hold-to-Drag Overlay (UIKit Gesture Recognizer)

public struct BentoHoldToDragOverlay: UIViewRepresentable {
    public let onBegan: () -> Void
    public let onChanged: (CGSize) -> Void
    public let onEnded: () -> Void

    public init(
        onBegan: @escaping () -> Void,
        onChanged: @escaping (CGSize) -> Void,
        onEnded: @escaping () -> Void
    ) {
        self.onBegan = onBegan
        self.onChanged = onChanged
        self.onEnded = onEnded
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(onBegan: onBegan, onChanged: onChanged, onEnded: onEnded)
    }

    public func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = true

        let recognizer = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleLongPress(_:))
        )
        recognizer.minimumPressDuration = 0.25
        recognizer.allowableMovement = 10
        recognizer.cancelsTouchesInView = true
        recognizer.delegate = context.coordinator
        view.addGestureRecognizer(recognizer)
        return view
    }

    public func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onBegan = onBegan
        context.coordinator.onChanged = onChanged
        context.coordinator.onEnded = onEnded
    }

    @MainActor
    public final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onBegan: () -> Void
        var onChanged: (CGSize) -> Void
        var onEnded: () -> Void

        private var startGlobalPoint: CGPoint = .zero
        private var isDragging = false

        init(
            onBegan: @escaping () -> Void,
            onChanged: @escaping (CGSize) -> Void,
            onEnded: @escaping () -> Void
        ) {
            self.onBegan = onBegan
            self.onChanged = onChanged
            self.onEnded = onEnded
        }

        @objc func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            let currentGlobal = recognizer.location(in: nil)
            switch recognizer.state {
            case .began:
                startGlobalPoint = currentGlobal
                isDragging = true
                onBegan()
            case .changed:
                guard isDragging else { return }
                let delta = CGSize(
                    width: currentGlobal.x - startGlobalPoint.x,
                    height: currentGlobal.y - startGlobalPoint.y
                )
                onChanged(delta)
            case .ended, .cancelled, .failed:
                guard isDragging else { return }
                isDragging = false
                onEnded()
            default:
                break
            }
        }
    }
}
