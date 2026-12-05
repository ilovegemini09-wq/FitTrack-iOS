import SwiftUI

public enum AppAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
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

    // MARK: - Responsive Breakpoints
    public static let wideSetRowThreshold: CGFloat = 620
    public static let wideGridThreshold: CGFloat = 640
    public static let workoutMaxWidth: CGFloat = 760
    public static let dashboardMaxWidth: CGFloat = 960

    // MARK: - Typography Helpers
    public static func roundedFont(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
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

    func roundedNumeric(size: CGFloat, weight: Font.Weight = .bold) -> some View {
        font(.system(size: size, weight: weight, design: .rounded))
            .monospacedDigit()
    }

    func responsiveCentered(maxWidth: CGFloat = AppTheme.dashboardMaxWidth) -> some View {
        frame(maxWidth: maxWidth)
            .containerRelativeFrame(.horizontal, alignment: .center)
    }

    func liquidGlassCapsule() -> some View {
        modifier(LiquidGlassCapsuleModifier())
    }
}

public struct LiquidGlassCapsuleModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    public func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Capsule()
                        .fill(.ultraThinMaterial)
                    Capsule()
                        .fill(
                            colorScheme == .dark
                                ? Color(hex: 0x1C1C1E).opacity(0.55)
                                : Color.white.opacity(0.58)
                        )
                }
            }
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.24 : 0.90),
                                Color.white.opacity(colorScheme == .dark ? 0.06 : 0.28),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.10),
                radius: 16,
                x: 0,
                y: 6
            )
    }
}

public struct WidthReaderModifier: ViewModifier {
    @Binding var width: CGFloat

    public func body(content: Content) -> some View {
        content.background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { width = geo.size.width }
                    .onChange(of: geo.size.width, initial: true) { _, newValue in
                        if abs(width - newValue) > 0.5 {
                            width = newValue
                        }
                    }
            }
        )
    }
}

public extension View {
    func measureWidth(_ width: Binding<CGFloat>) -> some View {
        modifier(WidthReaderModifier(width: width))
    }
}
