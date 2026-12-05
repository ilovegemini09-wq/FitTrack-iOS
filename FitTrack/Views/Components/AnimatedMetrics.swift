import SwiftUI

/// Animatable numeric text that smoothly interpolates its displayed value
/// whenever driven by a SwiftUI animation.
public struct CountingNumberText: View, @preconcurrency Animatable {
    public var value: Double
    private let formatter: @Sendable (Double) -> String

    public var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    public init(value: Double, formatter: @escaping @Sendable (Double) -> String) {
        self.value = value
        self.formatter = formatter
    }

    public var body: some View {
        Text(formatter(value))
    }
}
