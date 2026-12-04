import SwiftUI

// MARK: - Full Front + Back Anatomical Body Diagram

public struct MuscleAnatomyView: View {
    public let primary: MuscleGroup
    public let secondary: [MuscleGroup]

    public init(primary: MuscleGroup, secondary: [MuscleGroup] = []) {
        self.primary = primary
        self.secondary = secondary
    }

    private var isFullBodyPrimary: Bool {
        [.fullBody, .olympic, .cardio].contains(primary)
    }

    private var isFullBodySecondary: Bool {
        secondary.contains { [.fullBody, .olympic, .cardio].contains($0) }
    }

    private func style(for groups: MuscleGroup..., defaultOpacityScale: Double = 1.0) -> (Color, Double) {
        if isFullBodyPrimary || groups.contains(primary) {
            return (AppTheme.electricBlue, 0.95 * defaultOpacityScale)
        }
        if isFullBodySecondary || groups.contains(where: { secondary.contains($0) }) {
            return (AppTheme.skyAccent, 0.6 * defaultOpacityScale)
        }
        if primary == .other {
            return (Color.secondary, 0.24 * defaultOpacityScale)
        }
        return (Color.secondary, 0.18 * defaultOpacityScale)
    }

    public var body: some View {
        HStack(spacing: 28) {
            VStack(spacing: 6) {
                Canvas { context, size in
                    let sx = size.width / 110.0
                    let sy = size.height / 185.0
                    var scale = CGAffineTransform(scaleX: sx, y: sy)

                    func fill(_ path: Path, _ groups: MuscleGroup..., scaleOpacity: Double = 1.0) {
                        let (color, op) = style(for: groups.first ?? .other, defaultOpacityScale: scaleOpacity)
                        let resolved: (Color, Double)
                        if groups.count > 1 {
                            if isFullBodyPrimary || groups.contains(primary) {
                                resolved = (AppTheme.electricBlue, 0.95 * scaleOpacity)
                            } else if isFullBodySecondary || groups.contains(where: { secondary.contains($0) }) {
                                resolved = (AppTheme.skyAccent, 0.6 * scaleOpacity)
                            } else {
                                resolved = (Color.secondary, (primary == .other ? 0.24 : 0.18) * scaleOpacity)
                            }
                        } else {
                            resolved = (color, op)
                        }
                        context.fill(path.applying(scale), with: .color(resolved.0.opacity(resolved.1)))
                    }

                    // Head
                    let head = Path(ellipseIn: CGRect(x: 45.5, y: 5, width: 19, height: 22))
                    context.fill(head.applying(scale), with: .color(Color.secondary.opacity(0.22)))

                    // Neck
                    var neck = Path()
                    neck.move(to: CGPoint(x: 49, y: 27))
                    neck.addLine(to: CGPoint(x: 61, y: 27))
                    neck.addLine(to: CGPoint(x: 63, y: 34))
                    neck.addLine(to: CGPoint(x: 47, y: 34))
                    neck.closeSubpath()
                    fill(neck, .neck)

                    // Middle Delts
                    var mDeltL = Path()
                    mDeltL.move(to: CGPoint(x: 27, y: 36))
                    mDeltL.addQuadCurve(to: CGPoint(x: 24, y: 46), control: CGPoint(x: 23, y: 40))
                    mDeltL.addLine(to: CGPoint(x: 28, y: 46))
                    mDeltL.addLine(to: CGPoint(x: 30, y: 37))
                    mDeltL.closeSubpath()
                    fill(mDeltL, .middleDelts)

                    var mDeltR = Path()
                    mDeltR.move(to: CGPoint(x: 83, y: 36))
                    mDeltR.addQuadCurve(to: CGPoint(x: 86, y: 46), control: CGPoint(x: 87, y: 40))
                    mDeltR.addLine(to: CGPoint(x: 82, y: 46))
                    mDeltR.addLine(to: CGPoint(x: 80, y: 37))
                    mDeltR.closeSubpath()
                    fill(mDeltR, .middleDelts)

                    // Front Delts
                    var fDeltL = Path()
                    fDeltL.addLines([CGPoint(x: 30, y: 36), CGPoint(x: 37, y: 36), CGPoint(x: 36, y: 47), CGPoint(x: 28, y: 46)])
                    fDeltL.closeSubpath()
                    fill(fDeltL, .frontDelts)

                    var fDeltR = Path()
                    fDeltR.addLines([CGPoint(x: 80, y: 36), CGPoint(x: 73, y: 36), CGPoint(x: 74, y: 47), CGPoint(x: 82, y: 46)])
                    fDeltR.closeSubpath()
                    fill(fDeltR, .frontDelts)

                    // Chest
                    var pecL = Path()
                    pecL.move(to: CGPoint(x: 38, y: 36))
                    pecL.addLine(to: CGPoint(x: 54, y: 36))
                    pecL.addLine(to: CGPoint(x: 54, y: 53))
                    pecL.addQuadCurve(to: CGPoint(x: 37, y: 50), control: CGPoint(x: 44, y: 55))
                    pecL.closeSubpath()
                    fill(pecL, .chest)

                    var pecR = Path()
                    pecR.move(to: CGPoint(x: 72, y: 36))
                    pecR.addLine(to: CGPoint(x: 56, y: 36))
                    pecR.addLine(to: CGPoint(x: 56, y: 53))
                    pecR.addQuadCurve(to: CGPoint(x: 73, y: 50), control: CGPoint(x: 66, y: 55))
                    pecR.closeSubpath()
                    fill(pecR, .chest)

                    // Abs
                    let absPath = Path(roundedRect: CGRect(x: 43, y: 56, width: 24, height: 31), cornerRadius: 5)
                    fill(absPath, .abs)

                    // Biceps
                    fill(Path(roundedRect: CGRect(x: 22, y: 48, width: 9, height: 19), cornerRadius: 4.5), .biceps)
                    fill(Path(roundedRect: CGRect(x: 79, y: 48, width: 9, height: 19), cornerRadius: 4.5), .biceps)

                    // Forearms
                    fill(Path(roundedRect: CGRect(x: 20, y: 69, width: 8, height: 21), cornerRadius: 4), .forearms)
                    fill(Path(roundedRect: CGRect(x: 82, y: 69, width: 8, height: 21), cornerRadius: 4), .forearms)

                    // Abductors
                    var abdL = Path()
                    abdL.addLines([CGPoint(x: 37, y: 87), CGPoint(x: 41, y: 89), CGPoint(x: 39, y: 109), CGPoint(x: 35, y: 105)])
                    abdL.closeSubpath()
                    fill(abdL, .abductors)

                    var abdR = Path()
                    abdR.addLines([CGPoint(x: 73, y: 87), CGPoint(x: 69, y: 89), CGPoint(x: 71, y: 109), CGPoint(x: 75, y: 105)])
                    abdR.closeSubpath()
                    fill(abdR, .abductors)

                    // Quadriceps
                    fill(Path(roundedRect: CGRect(x: 40, y: 90, width: 11, height: 43), cornerRadius: 5), .quadriceps)
                    fill(Path(roundedRect: CGRect(x: 59, y: 90, width: 11, height: 43), cornerRadius: 5), .quadriceps)

                    // Adductors
                    var addL = Path()
                    addL.addLines([CGPoint(x: 51, y: 91), CGPoint(x: 54.5, y: 91), CGPoint(x: 53.5, y: 123), CGPoint(x: 51, y: 123)])
                    addL.closeSubpath()
                    fill(addL, .adductors)

                    var addR = Path()
                    addR.addLines([CGPoint(x: 59, y: 91), CGPoint(x: 55.5, y: 91), CGPoint(x: 56.5, y: 123), CGPoint(x: 59, y: 123)])
                    addR.closeSubpath()
                    fill(addR, .adductors)

                    // Calves (front)
                    fill(Path(roundedRect: CGRect(x: 41, y: 136, width: 10, height: 35), cornerRadius: 4.5), .calves, scaleOpacity: 0.85)
                    fill(Path(roundedRect: CGRect(x: 59, y: 136, width: 10, height: 35), cornerRadius: 4.5), .calves, scaleOpacity: 0.85)
                    _ = scale
                }
                .frame(width: 88, height: 148)

                Text("FRONT")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 6) {
                Canvas { context, size in
                    let sx = size.width / 110.0
                    let sy = size.height / 185.0
                    let scale = CGAffineTransform(scaleX: sx, y: sy)

                    func fill(_ path: Path, _ group: MuscleGroup) {
                        let (color, op) = style(for: group)
                        context.fill(path.applying(scale), with: .color(color.opacity(op)))
                    }

                    // Head
                    context.fill(Path(ellipseIn: CGRect(x: 45.5, y: 5, width: 19, height: 22)).applying(scale), with: .color(Color.secondary.opacity(0.22)))

                    // Neck
                    var neck = Path()
                    neck.addLines([CGPoint(x: 49, y: 27), CGPoint(x: 61, y: 27), CGPoint(x: 63, y: 33), CGPoint(x: 47, y: 33)])
                    neck.closeSubpath()
                    fill(neck, .neck)

                    // Middle Delts
                    var mDeltL = Path()
                    mDeltL.move(to: CGPoint(x: 27, y: 36))
                    mDeltL.addQuadCurve(to: CGPoint(x: 24, y: 46), control: CGPoint(x: 23, y: 40))
                    mDeltL.addLine(to: CGPoint(x: 28, y: 46))
                    mDeltL.addLine(to: CGPoint(x: 30, y: 37))
                    mDeltL.closeSubpath()
                    fill(mDeltL, .middleDelts)

                    var mDeltR = Path()
                    mDeltR.move(to: CGPoint(x: 83, y: 36))
                    mDeltR.addQuadCurve(to: CGPoint(x: 86, y: 46), control: CGPoint(x: 87, y: 40))
                    mDeltR.addLine(to: CGPoint(x: 82, y: 46))
                    mDeltR.addLine(to: CGPoint(x: 80, y: 37))
                    mDeltR.closeSubpath()
                    fill(mDeltR, .middleDelts)

                    // Rear Delts
                    var rDeltL = Path()
                    rDeltL.addLines([CGPoint(x: 30, y: 36), CGPoint(x: 37, y: 36), CGPoint(x: 36, y: 47), CGPoint(x: 28, y: 46)])
                    rDeltL.closeSubpath()
                    fill(rDeltL, .rearDelts)

                    var rDeltR = Path()
                    rDeltR.addLines([CGPoint(x: 80, y: 36), CGPoint(x: 73, y: 36), CGPoint(x: 74, y: 47), CGPoint(x: 82, y: 46)])
                    rDeltR.closeSubpath()
                    fill(rDeltR, .rearDelts)

                    // Upper Back
                    var uBack = Path()
                    uBack.addLines([CGPoint(x: 46, y: 33), CGPoint(x: 64, y: 33), CGPoint(x: 72, y: 41), CGPoint(x: 55, y: 57), CGPoint(x: 38, y: 41)])
                    uBack.closeSubpath()
                    fill(uBack, .upperBack)

                    // Lats
                    var latL = Path()
                    latL.addLines([CGPoint(x: 38, y: 43), CGPoint(x: 52, y: 57), CGPoint(x: 48, y: 73), CGPoint(x: 40, y: 65)])
                    latL.closeSubpath()
                    fill(latL, .lats)

                    var latR = Path()
                    latR.addLines([CGPoint(x: 72, y: 43), CGPoint(x: 58, y: 57), CGPoint(x: 62, y: 73), CGPoint(x: 70, y: 65)])
                    latR.closeSubpath()
                    fill(latR, .lats)

                    // Lower Back
                    var lBack = Path()
                    lBack.addLines([CGPoint(x: 49, y: 59), CGPoint(x: 61, y: 59), CGPoint(x: 63, y: 81), CGPoint(x: 55, y: 84), CGPoint(x: 47, y: 81)])
                    lBack.closeSubpath()
                    fill(lBack, .lowerBack)

                    // Triceps & Forearms
                    fill(Path(roundedRect: CGRect(x: 22, y: 48, width: 9, height: 19), cornerRadius: 4.5), .triceps)
                    fill(Path(roundedRect: CGRect(x: 79, y: 48, width: 9, height: 19), cornerRadius: 4.5), .triceps)
                    fill(Path(roundedRect: CGRect(x: 20, y: 69, width: 8, height: 21), cornerRadius: 4), .forearms)
                    fill(Path(roundedRect: CGRect(x: 82, y: 69, width: 8, height: 21), cornerRadius: 4), .forearms)

                    // Glutes
                    var gluteL = Path()
                    gluteL.move(to: CGPoint(x: 40, y: 84))
                    gluteL.addLine(to: CGPoint(x: 54.5, y: 84))
                    gluteL.addLine(to: CGPoint(x: 54.5, y: 101))
                    gluteL.addQuadCurve(to: CGPoint(x: 39, y: 97), control: CGPoint(x: 45, y: 103))
                    gluteL.closeSubpath()
                    fill(gluteL, .glutes)

                    var gluteR = Path()
                    gluteR.move(to: CGPoint(x: 70, y: 84))
                    gluteR.addLine(to: CGPoint(x: 55.5, y: 84))
                    gluteR.addLine(to: CGPoint(x: 55.5, y: 101))
                    gluteR.addQuadCurve(to: CGPoint(x: 71, y: 97), control: CGPoint(x: 65, y: 103))
                    gluteR.closeSubpath()
                    fill(gluteR, .glutes)

                    // Abductors
                    var abdL = Path()
                    abdL.addLines([CGPoint(x: 37, y: 88), CGPoint(x: 40, y: 90), CGPoint(x: 39, y: 109), CGPoint(x: 35, y: 105)])
                    abdL.closeSubpath()
                    fill(abdL, .abductors)

                    var abdR = Path()
                    abdR.addLines([CGPoint(x: 73, y: 88), CGPoint(x: 70, y: 90), CGPoint(x: 71, y: 109), CGPoint(x: 75, y: 105)])
                    abdR.closeSubpath()
                    fill(abdR, .abductors)

                    // Hamstrings
                    fill(Path(roundedRect: CGRect(x: 40, y: 103, width: 11, height: 30), cornerRadius: 5), .hamstrings)
                    fill(Path(roundedRect: CGRect(x: 59, y: 103, width: 11, height: 30), cornerRadius: 5), .hamstrings)

                    // Adductors
                    var addL = Path()
                    addL.addLines([CGPoint(x: 51, y: 103), CGPoint(x: 54.5, y: 103), CGPoint(x: 53.5, y: 125), CGPoint(x: 51, y: 125)])
                    addL.closeSubpath()
                    fill(addL, .adductors)

                    var addR = Path()
                    addR.addLines([CGPoint(x: 59, y: 103), CGPoint(x: 55.5, y: 103), CGPoint(x: 56.5, y: 125), CGPoint(x: 59, y: 125)])
                    addR.closeSubpath()
                    fill(addR, .adductors)

                    // Calves
                    fill(Path(roundedRect: CGRect(x: 41, y: 136, width: 10, height: 35), cornerRadius: 4.5), .calves)
                    fill(Path(roundedRect: CGRect(x: 59, y: 136, width: 10, height: 35), cornerRadius: 4.5), .calves)
                }
                .frame(width: 88, height: 148)

                Text("BACK")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

// MARK: - Compact 44x44 Muscle Thumbnail (for Custom Exercise Creator)

public struct MuscleThumbnailView: View {
    public let muscle: MuscleGroup

    public init(muscle: MuscleGroup) {
        self.muscle = muscle
    }

    private let mutedFill = Color(hex: 0x1E293B)
    private let strokeColor = Color(hex: 0x64748B)
    private let highlight = Color(hex: 0xF97316)

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(hex: 0x0F172A))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color(hex: 0x334155).opacity(0.7), lineWidth: 1)
                )

            if muscle == .other {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle().fill(Color(hex: 0x94A3B8)).frame(width: 5, height: 5)
                    }
                }
            } else {
                Canvas { context, size in
                    let scale = CGAffineTransform(scaleX: size.width / 48.0, y: size.height / 48.0)

                    func draw(_ path: Path, active: Bool) {
                        let p = path.applying(scale)
                        context.fill(p, with: .color(active ? highlight : mutedFill))
                        context.stroke(p, with: .color(strokeColor), lineWidth: 1)
                    }

                    switch muscle {
                    case .chest, .abs, .neck:
                        draw(Path(ellipseIn: CGRect(x: 20, y: 1.5, width: 8, height: 9)), active: false)
                        var neck = Path()
                        neck.addLines([CGPoint(x: 21, y: 10), CGPoint(x: 27, y: 10), CGPoint(x: 29, y: 14), CGPoint(x: 19, y: 14)])
                        neck.closeSubpath()
                        draw(neck, active: muscle == .neck)

                        var pecL = Path()
                        pecL.move(to: CGPoint(x: 15, y: 14))
                        pecL.addLine(to: CGPoint(x: 23.5, y: 14))
                        pecL.addLine(to: CGPoint(x: 23.5, y: 21))
                        pecL.addQuadCurve(to: CGPoint(x: 14.5, y: 19), control: CGPoint(x: 18, y: 22))
                        pecL.closeSubpath()
                        draw(pecL, active: muscle == .chest)

                        var pecR = Path()
                        pecR.move(to: CGPoint(x: 33, y: 14))
                        pecR.addLine(to: CGPoint(x: 24.5, y: 14))
                        pecR.addLine(to: CGPoint(x: 24.5, y: 21))
                        pecR.addQuadCurve(to: CGPoint(x: 33.5, y: 19), control: CGPoint(x: 30, y: 22))
                        pecR.closeSubpath()
                        draw(pecR, active: muscle == .chest)

                        draw(Path(roundedRect: CGRect(x: 19.5, y: 22.5, width: 4, height: 4.5), cornerRadius: 1), active: muscle == .abs)
                        draw(Path(roundedRect: CGRect(x: 24.5, y: 22.5, width: 4, height: 4.5), cornerRadius: 1), active: muscle == .abs)
                        draw(Path(roundedRect: CGRect(x: 19.5, y: 28, width: 4, height: 4.5), cornerRadius: 1), active: muscle == .abs)
                        draw(Path(roundedRect: CGRect(x: 24.5, y: 28, width: 4, height: 4.5), cornerRadius: 1), active: muscle == .abs)
                        draw(Path(roundedRect: CGRect(x: 20, y: 34, width: 8, height: 6), cornerRadius: 2), active: muscle == .abs)

                    case .frontDelts, .middleDelts, .rearDelts:
                        draw(Path(CGRect(x: 14, y: 14, width: 18, height: 24)), active: false)
                        var front = Path()
                        front.addLines([CGPoint(x: 25, y: 13), CGPoint(x: 32, y: 14), CGPoint(x: 32, y: 21), CGPoint(x: 26, y: 22)])
                        front.closeSubpath()
                        draw(front, active: muscle == .frontDelts)

                        var mid = Path()
                        mid.addLines([CGPoint(x: 20, y: 13), CGPoint(x: 26, y: 13), CGPoint(x: 26, y: 22), CGPoint(x: 20, y: 22)])
                        mid.closeSubpath()
                        draw(mid, active: muscle == .middleDelts)

                        var rear = Path()
                        rear.addLines([CGPoint(x: 15, y: 14), CGPoint(x: 20, y: 13), CGPoint(x: 20, y: 22), CGPoint(x: 15, y: 21)])
                        rear.closeSubpath()
                        draw(rear, active: muscle == .rearDelts)

                    case .biceps, .triceps, .forearms:
                        draw(Path(CGRect(x: 15, y: 10, width: 18, height: 26)), active: false)
                        draw(Path(roundedRect: CGRect(x: 9, y: 13, width: 5, height: 12), cornerRadius: 2.5), active: muscle == .biceps || muscle == .triceps)
                        draw(Path(roundedRect: CGRect(x: 34, y: 13, width: 5, height: 12), cornerRadius: 2.5), active: muscle == .biceps || muscle == .triceps)
                        draw(Path(roundedRect: CGRect(x: 8, y: 26, width: 5, height: 13), cornerRadius: 2), active: muscle == .forearms)
                        draw(Path(roundedRect: CGRect(x: 35, y: 26, width: 5, height: 13), cornerRadius: 2), active: muscle == .forearms)

                    case .lats, .upperBack, .lowerBack:
                        draw(Path(ellipseIn: CGRect(x: 20, y: 2, width: 8, height: 8)), active: false)
                        var traps = Path()
                        traps.addLines([CGPoint(x: 21, y: 10), CGPoint(x: 27, y: 10), CGPoint(x: 34, y: 16), CGPoint(x: 24, y: 23), CGPoint(x: 14, y: 16)])
                        traps.closeSubpath()
                        draw(traps, active: muscle == .upperBack)

                        var latL = Path()
                        latL.addLines([CGPoint(x: 14, y: 17), CGPoint(x: 22, y: 23), CGPoint(x: 20, y: 33), CGPoint(x: 15, y: 27)])
                        latL.closeSubpath()
                        draw(latL, active: muscle == .lats)

                        var latR = Path()
                        latR.addLines([CGPoint(x: 34, y: 17), CGPoint(x: 26, y: 23), CGPoint(x: 28, y: 33), CGPoint(x: 33, y: 27)])
                        latR.closeSubpath()
                        draw(latR, active: muscle == .lats)

                        var low = Path()
                        low.addLines([CGPoint(x: 21, y: 24), CGPoint(x: 27, y: 24), CGPoint(x: 28, y: 36), CGPoint(x: 24, y: 38), CGPoint(x: 20, y: 36)])
                        low.closeSubpath()
                        draw(low, active: muscle == .lowerBack)

                    case .glutes, .hamstrings, .quadriceps, .abductors, .adductors:
                        draw(Path(roundedRect: CGRect(x: 15, y: 8, width: 8.5, height: 10), cornerRadius: 3), active: muscle == .glutes)
                        draw(Path(roundedRect: CGRect(x: 24.5, y: 8, width: 8.5, height: 10), cornerRadius: 3), active: muscle == .glutes)
                        draw(Path(roundedRect: CGRect(x: 13, y: 17, width: 3.5, height: 16), cornerRadius: 1.5), active: muscle == .abductors)
                        draw(Path(roundedRect: CGRect(x: 31.5, y: 17, width: 3.5, height: 16), cornerRadius: 1.5), active: muscle == .abductors)
                        draw(Path(roundedRect: CGRect(x: 16.5, y: 18, width: 5, height: 20), cornerRadius: 2), active: muscle == .quadriceps || muscle == .hamstrings)
                        draw(Path(roundedRect: CGRect(x: 26.5, y: 18, width: 5, height: 20), cornerRadius: 2), active: muscle == .quadriceps || muscle == .hamstrings)
                        draw(Path(roundedRect: CGRect(x: 21.5, y: 19, width: 2.2, height: 15), cornerRadius: 1), active: muscle == .adductors)
                        draw(Path(roundedRect: CGRect(x: 24.3, y: 19, width: 2.2, height: 15), cornerRadius: 1), active: muscle == .adductors)

                    case .calves:
                        draw(Path(CGRect(x: 15, y: 4, width: 7, height: 12)), active: false)
                        draw(Path(CGRect(x: 26, y: 4, width: 7, height: 12)), active: false)
                        draw(Path(roundedRect: CGRect(x: 14, y: 18, width: 7, height: 16), cornerRadius: 3), active: true)
                        draw(Path(roundedRect: CGRect(x: 27, y: 18, width: 7, height: 16), cornerRadius: 3), active: true)

                    case .olympic, .fullBody, .cardio:
                        draw(Path(ellipseIn: CGRect(x: 20.5, y: 2.5, width: 7, height: 7)), active: false)
                        draw(Path(roundedRect: CGRect(x: 17, y: 11, width: 14, height: 14), cornerRadius: 2), active: true)
                        draw(Path(roundedRect: CGRect(x: 12, y: 12, width: 4, height: 13), cornerRadius: 2), active: true)
                        draw(Path(roundedRect: CGRect(x: 32, y: 12, width: 4, height: 13), cornerRadius: 2), active: true)
                        draw(Path(roundedRect: CGRect(x: 18.5, y: 25, width: 4.5, height: 18), cornerRadius: 2), active: true)
                        draw(Path(roundedRect: CGRect(x: 25, y: 25, width: 4.5, height: 18), cornerRadius: 2), active: true)

                    case .other:
                        break
                    }
                }
                .frame(width: 40, height: 40)
            }
        }
        .frame(width: 44, height: 44)
    }
}
