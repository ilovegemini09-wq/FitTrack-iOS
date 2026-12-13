import SwiftUI

public enum AppAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return L10n.string("System")
        case .light: return L10n.string("Light")
        case .dark: return L10n.string("Dark")
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

public enum AppTheme {
    // MARK: - Brand Palette
    public static let electricBlue = Color(hex: 0x0066CC)
    public static let skyAccent = Color(hex: 0x38BDF8)
    public static let tealCyan = Color(hex: 0x00B4A6)
    public static let coralOrange = Color(hex: 0xFF5E2B)
    public static let deepNavy = Color(hex: 0x071D49)

    // MARK: - Surfaces
    public static func canvasBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.black : Color(hex: 0xF2F2F7)
    }

    public static func cardBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x1C1C1E) : Color.white
    }

    public static func secondarySurface(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x2C2C2E) : Color(hex: 0xF2F2F7)
    }

    public static func cardBorder(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.04)
    }

    public static func adaptiveBlue(for scheme: ColorScheme) -> Color {
        scheme == .dark ? skyAccent : electricBlue
    }

    // MARK: - Muscle Group Colors (matching chartSetup.ts)
    public static func muscleColor(for muscle: MuscleGroup) -> Color {
        switch muscle {
        case .chest: return Color(hex: 0x0066CC)
        case .frontDelts: return Color(hex: 0xFF5E2B)
        case .middleDelts: return Color(hex: 0xF97316)
        case .rearDelts: return Color(hex: 0xEA580C)
        case .biceps: return Color(hex: 0x00B4A6)
        case .triceps: return Color(hex: 0x0D9488)
        case .forearms: return Color(hex: 0x2DD4BF)
        case .lats: return Color(hex: 0x071D49)
        case .upperBack: return Color(hex: 0x0284C7)
        case .lowerBack: return Color(hex: 0x0369A1)
        case .neck: return Color(hex: 0x64748B)
        case .abs: return Color(hex: 0xEC4899)
        case .glutes: return Color(hex: 0x00B4A6)
        case .hamstrings: return Color(hex: 0x0F766E)
        case .quadriceps: return Color(hex: 0x0066CC)
        case .abductors: return Color(hex: 0x38BDF8)
        case .adductors: return Color(hex: 0x5EEAD4)
        case .calves: return Color(hex: 0x047857)
        case .olympic: return Color(hex: 0xFF5E2B)
        case .fullBody: return Color(hex: 0xEA580C)
        case .other: return Color(hex: 0x94A3B8)
        case .cardio: return Color(hex: 0xFF5E2B)
        }
    }

    // MARK: - Typography Helpers
    public static func roundedFont(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

public struct FitTrackCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 22

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(AppTheme.cardBackground(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
            )
            .shadow(
                color: colorScheme == .dark ? .clear : Color.black.opacity(0.03),
                radius: 8,
                x: 0,
                y: 2
            )
    }
}

public extension View {
    func fitTrackCard(padding: CGFloat = 16, cornerRadius: CGFloat = 22) -> some View {
        modifier(FitTrackCardModifier(padding: padding, cornerRadius: cornerRadius))
    }

    func nativeNumeric(_ style: Font.TextStyle = .body, weight: Font.Weight = .semibold) -> some View {
        font(.system(style, design: .default, weight: weight))
            .monospacedDigit()
    }

    func roundedNumeric(size: CGFloat, weight: Font.Weight = .bold) -> some View {
        font(.system(size: size, weight: weight, design: .default))
            .monospacedDigit()
    }

    func liquidGlassCapsule() -> some View {
        modifier(LiquidGlassCapsuleModifier())
    }

    func liquidGlassRoundedRect(cornerRadius: CGFloat = 24, interactive: Bool = true) -> some View {
        modifier(LiquidGlassRoundedRectModifier(cornerRadius: cornerRadius, interactive: interactive))
    }
}

private struct TouchAbsorbingShapeView<S: Shape>: View {
    let shape: S

    var body: some View {
        shape
            .fill(Color.black.opacity(0.001))
            .contentShape(shape)
            .onTapGesture {}
            .gesture(DragGesture(minimumDistance: 0))
    }
}

public struct LiquidGlassRoundedRectModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    public let cornerRadius: CGFloat
    public let interactive: Bool

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            if interactive {
                content
                    .background { TouchAbsorbingShapeView(shape: shape) }
                    .contentShape(shape)
                    .glassEffect(.regular.interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            Group {
                if interactive {
                    content.background { TouchAbsorbingShapeView(shape: shape) }
                } else {
                    content
                }
            }
            .background(.ultraThinMaterial)
            .clipShape(shape)
            .contentShape(shape)
            .overlay(
                shape
                    .stroke(
                        colorScheme == .dark ? Color.white.opacity(0.14) : Color.primary.opacity(0.08),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.14), radius: 12, x: 0, y: 4)
        }
    }
}

public struct LiquidGlassCapsuleModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    public func body(content: Content) -> some View {
        let shape = Capsule()
        if #available(iOS 26.0, *) {
            content
                .background { TouchAbsorbingShapeView(shape: shape) }
                .contentShape(shape)
                .glassEffect(.regular.interactive(), in: shape)
        } else {
            content
                .background { TouchAbsorbingShapeView(shape: shape) }
                .background {
                    ZStack {
                        Capsule()
                            .fill(.ultraThinMaterial)
                        Capsule()
                            .fill(
                                colorScheme == .dark
                                    ? Color(hex: 0x1C1C1E).opacity(0.58)
                                    : Color.white.opacity(0.64)
                            )
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(colorScheme == .dark ? 0.14 : 0.48),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                    }
                }
                .clipShape(shape)
                .contentShape(shape)
                .overlay(
                    Capsule()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(colorScheme == .dark ? 0.30 : 0.95),
                                    Color.white.opacity(colorScheme == .dark ? 0.08 : 0.32),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.50 : 0.12),
                    radius: 18,
                    x: 0,
                    y: 7
                )
        }
    }
}
