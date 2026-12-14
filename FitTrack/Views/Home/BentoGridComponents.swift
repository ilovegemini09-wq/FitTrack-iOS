import Charts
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

// MARK: - Adaptive Bento Block Card

public struct BentoBlockCardView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    public let item: HomeBentoItem
    public let isEditing: Bool
    public let isDragging: Bool
    public let isResizing: Bool
    public let animProgress: Double
    public let activationToken: Int
    public let onRemove: () -> Void
    public let onResizeDragChanged: (CGSize) -> Void
    public let onResizeDragEnded: () -> Void
    public let onHoldDragBegan: () -> Void
    public let onHoldDragChanged: (CGSize) -> Void
    public let onHoldDragEnded: () -> Void

    public init(
        item: HomeBentoItem,
        isEditing: Bool,
        isDragging: Bool,
        isResizing: Bool,
        animProgress: Double = 1.0,
        activationToken: Int = 0,
        onRemove: @escaping () -> Void,
        onResizeDragChanged: @escaping (CGSize) -> Void,
        onResizeDragEnded: @escaping () -> Void,
        onHoldDragBegan: @escaping () -> Void = {},
        onHoldDragChanged: @escaping (CGSize) -> Void = { _ in },
        onHoldDragEnded: @escaping () -> Void = {}
    ) {
        self.item = item
        self.isEditing = isEditing
        self.isDragging = isDragging
        self.isResizing = isResizing
        self.animProgress = animProgress
        self.activationToken = activationToken
        self.onRemove = onRemove
        self.onResizeDragChanged = onResizeDragChanged
        self.onResizeDragEnded = onResizeDragEnded
        self.onHoldDragBegan = onHoldDragBegan
        self.onHoldDragChanged = onHoldDragChanged
        self.onHoldDragEnded = onHoldDragEnded
    }

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }
    private var accentColor: Color { Color(hex: item.kind.accentHex) }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            cardContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .fitTrackCard(padding: item.size == .square ? 14 : 16, cornerRadius: 22)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(
                            isDragging || isResizing
                                ? AppTheme.adaptiveBlue(for: colorScheme)
                                : Color.clear,
                            lineWidth: 2
                        )
                )

            if isEditing {
                BentoHoldToDragOverlay(
                    onBegan: onHoldDragBegan,
                    onChanged: onHoldDragChanged,
                    onEnded: onHoldDragEnded
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                editModeChrome
            }
        }
        .scaleEffect(isDragging ? 1.04 : 1.0)
        .shadow(
            color: isDragging
                ? Color.black.opacity(colorScheme == .dark ? 0.55 : 0.18)
                : .clear,
            radius: isDragging ? 16 : 0,
            x: 0,
            y: isDragging ? 8 : 0
        )
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isDragging)
    }

    @ViewBuilder
    private var editModeChrome: some View {
        // Top-left '-' remove badge
        Button {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            onRemove()
        } label: {
            Image(systemName: "minus")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Color.red)
                .clipShape(Circle())
                .shadow(color: Color.black.opacity(0.22), radius: 3, x: 0, y: 1)
        }
        .buttonStyle(.plain)
        .offset(x: -6, y: -6)
        .accessibilityLabel(L10n.format("Remove %@", item.kind.title))

        // Bottom-right curved corner resize grip
        VStack {
            Spacer()
            HStack(alignment: .bottom, spacing: 6) {
                Spacer()

                BentoResizeCornerArc()
                    .stroke(
                        AppTheme.adaptiveBlue(for: colorScheme).opacity(0.85),
                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                    )
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle().size(width: 36, height: 36))
                    .gesture(
                        DragGesture(minimumDistance: 2, coordinateSpace: .global)
                            .onChanged { value in
                                onResizeDragChanged(value.translation)
                            }
                            .onEnded { _ in
                                onResizeDragEnded()
                            }
                    )
                    .accessibilityLabel(L10n.format("Drag to resize %@", item.kind.title))
            }
            .padding(.trailing, 6)
            .padding(.bottom, 6)
        }
    }

    @ViewBuilder
    private var cardContent: some View {
        switch item.kind {
        case .activityRing:
            activityRingContent
        case .volume:
            volumeContent
        case .targetWeight:
            targetWeightContent
        case .steps:
            stepsContent
        case .distance:
            distanceContent
        case .caloriesBurned:
            caloriesContent
        case .workoutStreak:
            streakContent
        case .exercise1RM:
            exercise1RMContent
        case .muscleGroupSplit:
            muscleSplitContent
        case .sessionDuration:
            sessionDurationContent
        }
    }

    // MARK: - Card Header Helper

    private func cardHeader(title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
            if !isEditing {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Circle())
            }
        }
    }

    // MARK: - 1. Activity Ring

    @ViewBuilder
    private var activityRingContent: some View {
        let progress = AnalyticsEngine.computeGoalProgress(
            workouts: store.appData.workouts,
            bodyweight: store.appData.bodyweight,
            goals: store.appData.goals,
            exercises: store.appData.exercises
        )
        let streaks = AnalyticsEngine.computeCalendarAnalytics(
            workouts: store.appData.workouts,
            exercises: store.appData.exercises,
            weeklyWorkoutGoal: store.appData.goals.weeklyWorkouts
        )

        VStack(alignment: .leading, spacing: item.size == .square ? 8 : 14) {
            cardHeader(title: L10n.string("Activity Ring"), icon: item.kind.iconName, tint: AppTheme.coralOrange)

            if item.size == .square {
                HStack(spacing: 10) {
                    ActivityRingView(percentage: progress.weekSessionsPct, size: 74, lineWidth: 9, activationToken: activationToken)
                    VStack(alignment: .leading, spacing: 2) {
                        let targetSessions = progress.weekSessionsTarget
                        CountingNumberText(value: Double(progress.weekSessionsDone) * animProgress) { val in
                            "\(Int(val.rounded()))/\(targetSessions)"
                        }
                        .roundedNumeric(size: 20, weight: .bold)
                        .foregroundStyle(AppTheme.coralOrange)
                        Text("SESSIONS")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            } else {
                let ringSize: CGFloat = item.size == .large ? 88 : 86
                let lineW: CGFloat = item.size == .large ? 11 : 10
                let unit = wUnit

                HStack(spacing: item.size == .large ? 20 : 16) {
                    ActivityRingView(percentage: progress.weekSessionsPct, size: ringSize, lineWidth: lineW, activationToken: activationToken)

                    VStack(alignment: .leading, spacing: item.size == .large ? 12 : 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Workouts")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                let targetSessions = progress.weekSessionsTarget
                                CountingNumberText(value: Double(progress.weekSessionsDone) * animProgress) { val in
                                    "\(Int(val.rounded()))/\(targetSessions)"
                                }
                                .roundedNumeric(size: item.size == .large ? 26 : 22, weight: .bold)
                                .foregroundStyle(AppTheme.coralOrange)
                                Text("SESSIONS")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(AppTheme.coralOrange)
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Weekly Volume")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                let displayVol = UnitConverter.displayVolume(progress.weekVolumeKg, unit: unit)
                                CountingNumberText(value: displayVol * animProgress) { val in
                                    UnitConverter.formatInteger(val)
                                }
                                .roundedNumeric(size: item.size == .large ? 22 : 18, weight: .bold)
                                .foregroundStyle(AppTheme.tealCyan)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                Text(unit.rawValue.uppercased())
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(AppTheme.tealCyan)
                            }
                            if item.size == .large {
                                Text("Target: \(UnitConverter.formatInteger(UnitConverter.displayVolume(progress.weekVolumeTargetKg, unit: wUnit))) \(wUnit.rawValue) (\(progress.weekVolumePct)%)")
                                    .font(.caption2.weight(.medium)).monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if item.size == .large {
                    let chartPayload = largeChartPayload(for: .activityRing, timeframe: .threeMonths)
                    BentoLargeEmbeddedChartView(
                        payload: chartPayload,
                        accentColor: AppTheme.coralOrange,
                        timeframeLabel: L10n.string("3M"),
                        emptyMessage: L10n.string("Log workouts to see weekly trend"),
                        animProgress: animProgress
                    )
                    .frame(maxHeight: .infinity)

                    Divider()
                    HStack {
                        Label("\(streaks.activeWeekStreak)w active streak", systemImage: "flame.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.coralOrange)
                        Spacer()
                        Label("\(streaks.goalWeekStreak)w goal streak", systemImage: "trophy.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.tealCyan)
                    }
                }
            }
        }
    }

    // MARK: - 2. Volume

    @ViewBuilder
    private var volumeContent: some View {
        let progress = AnalyticsEngine.computeGoalProgress(
            workouts: store.appData.workouts,
            bodyweight: store.appData.bodyweight,
            goals: store.appData.goals,
            exercises: store.appData.exercises
        )
        let monday = DateKey.mondayStartDate(for: Date())
        let labels = AppLocalization.isVietnamese()
            ? ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]
            : ["M", "T", "W", "T", "F", "S", "S"]
        let todayISO = DateKey.format(Date())
        let days: [(label: String, iso: String, val: Double)] = (0..<7).map { i in
            let iso = DateKey.format(DateKey.addDays(i, to: monday))
            let vol = store.appData.workouts
                .filter { $0.date == iso }
                .reduce(0.0) { $0 + AnalyticsEngine.computeWorkoutVolume($1, exercises: store.appData.exercises) }
            return (labels[i], iso, vol)
        }
        let maxVol = max(1.0, days.map(\.val).max() ?? 1.0)

        VStack(alignment: .leading, spacing: 8) {
            cardHeader(title: L10n.string("Volume"), icon: item.kind.iconName, tint: AppTheme.tealCyan)

            VStack(alignment: .leading, spacing: 2) {
                Text("This Week")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    let displayVol = UnitConverter.displayVolume(progress.weekVolumeKg, unit: wUnit)
                    CountingNumberText(value: displayVol * animProgress) { val in
                        UnitConverter.formatInteger(val)
                    }
                    .roundedNumeric(size: item.size == .large ? 28 : 22, weight: .bold)
                    .foregroundStyle(AppTheme.tealCyan)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    Text(wUnit.rawValue.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppTheme.tealCyan)
                }
            }

            if item.size == .large {
                let chartPayload = largeChartPayload(for: .volume, timeframe: .sevenDays)
                BentoLargeEmbeddedChartView(
                    payload: chartPayload,
                    accentColor: AppTheme.tealCyan,
                    timeframeLabel: L10n.string("7D"),
                    emptyMessage: L10n.string("Log workouts to see 7-day volume"),
                    animProgress: animProgress
                )
                .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
                miniBarSparkline(days: days, maxValue: maxVol, todayISO: todayISO, tint: AppTheme.tealCyan, barHeight: 40)
            }
        }
    }

    // MARK: - 3. Target Weight

    @ViewBuilder
    private var targetWeightContent: some View {
        let progress = AnalyticsEngine.computeGoalProgress(
            workouts: store.appData.workouts,
            bodyweight: store.appData.bodyweight,
            goals: store.appData.goals,
            exercises: store.appData.exercises
        )
        let blue = AppTheme.adaptiveBlue(for: colorScheme)

        VStack(alignment: .leading, spacing: 8) {
            cardHeader(title: L10n.string("Target Weight"), icon: item.kind.iconName, tint: blue)

            VStack(alignment: .leading, spacing: 2) {
                Text("Goal")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    let unit = wUnit
                    let targetDisp = UnitConverter.displayWeight(progress.targetBodyweightKg, unit: unit)
                    CountingNumberText(value: targetDisp * animProgress) { val in
                        UnitConverter.formatNumber(val)
                    }
                    .roundedNumeric(size: item.size == .large ? 28 : 22, weight: .bold)
                    .foregroundStyle(blue)
                    Text(unit.rawValue.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(blue)
                }
            }

            if item.size == .large {
                let chartPayload = largeChartPayload(for: .targetWeight, timeframe: .oneMonth)
                BentoLargeEmbeddedChartView(
                    payload: chartPayload,
                    accentColor: blue,
                    timeframeLabel: L10n.string("1M"),
                    emptyMessage: L10n.string("Log weigh-ins to see trend"),
                    animProgress: animProgress
                )
                .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(
                        progress.currentBodyweightKg.map {
                            "Now \(UnitConverter.formatWeightWithUnit($0, unit: wUnit))"
                        } ?? "Start \(UnitConverter.formatWeightWithUnit(store.appData.goals.startBodyweightKg, unit: wUnit))"
                    )
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    Spacer()
                    Text("\(progress.bodyweightPct)%")
                        .font(.caption2.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(blue)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [AppTheme.electricBlue, AppTheme.tealCyan],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(0, geo.size.width * max(0.06, min(1.0, (Double(progress.bodyweightPct) / 100.0) * animProgress))))
                    }
                }
                .frame(height: 8)

                if item.size != .square {
                    Text("Start: \(UnitConverter.formatWeightWithUnit(store.appData.goals.startBodyweightKg, unit: wUnit)) · Target: \(UnitConverter.formatWeightWithUnit(progress.targetBodyweightKg, unit: wUnit))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: - 4. Steps

    @ViewBuilder
    private var stepsContent: some View {
        let todaySnap = store.resolvedTodayActivitySnapshot()
        let todaySteps = todaySnap.steps ?? 0
        let todayFloors = todaySnap.floorsAscended ?? 0
        let todayTreadmillSteps = todaySnap.treadmillSteps ?? 0
        let days = last7DaysHealthSeries { $0?.steps ?? 0 }
        let maxSteps = max(1000.0, days.map(\.val).max() ?? 10000.0)
        let pct = min(1.0, todaySteps / 10000.0)

        VStack(alignment: .leading, spacing: 8) {
            cardHeader(title: L10n.string("Steps"), icon: item.kind.iconName, tint: AppTheme.skyAccent)

            VStack(alignment: .leading, spacing: 2) {
                if todayFloors > 0 {
                    HStack(spacing: 4) {
                        Text("Today")
                        Text("·")
                        Image(systemName: "figure.stairs")
                            .font(.system(size: 10, weight: .semibold))
                        Text(L10n.format("%lld floors", todayFloors))
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                } else if todayTreadmillSteps > 0 {
                    Text(L10n.format("Today · +%@ treadmill", UnitConverter.formatInteger(todayTreadmillSteps)))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    Text("Today")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    CountingNumberText(value: todaySteps * animProgress) { val in
                        UnitConverter.formatInteger(val)
                    }
                    .roundedNumeric(size: item.size == .large ? 28 : 22, weight: .bold)
                    .foregroundStyle(AppTheme.skyAccent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    Text("STEPS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppTheme.skyAccent)
                }
            }

            if item.size == .square {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(Int((pct * 100).rounded()))% of 10k goal")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    progressCapsule(fraction: pct, tint: AppTheme.skyAccent)
                }
            } else if item.size == .large {
                let chartPayload = largeChartPayload(for: .steps, timeframe: .sevenDays)
                BentoLargeEmbeddedChartView(
                    payload: chartPayload,
                    accentColor: AppTheme.skyAccent,
                    timeframeLabel: L10n.string("7D"),
                    emptyMessage: L10n.string("Enable Motion & Steps or Apple Health"),
                    animProgress: animProgress
                )
                .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
                miniBarSparkline(days: days, maxValue: maxSteps, todayISO: DateKey.format(Date()), tint: AppTheme.skyAccent, barHeight: 42)
            }
        }
    }

    // MARK: - 5. Distance

    @ViewBuilder
    private var distanceContent: some View {
        let todayKm = store.resolvedTodayActivitySnapshot().walkingRunningDistanceKm ?? 0
        let todayDisplay = UnitConverter.displayDistance(todayKm, unit: dUnit)
        let days = last7DaysHealthSeries { UnitConverter.displayDistance($0?.walkingRunningDistanceKm ?? 0, unit: dUnit) }
        let maxDist = max(1.0, days.map(\.val).max() ?? 5.0)
        let weeklyTotal = days.reduce(0.0) { $0 + $1.val }

        VStack(alignment: .leading, spacing: 8) {
            cardHeader(title: L10n.string("Distance"), icon: item.kind.iconName, tint: AppTheme.tealCyan)

            VStack(alignment: .leading, spacing: 2) {
                Text("Today")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    CountingNumberText(value: todayDisplay * animProgress) { val in
                        UnitConverter.formatNumber(val)
                    }
                    .roundedNumeric(size: item.size == .large ? 28 : 22, weight: .bold)
                    .foregroundStyle(AppTheme.tealCyan)
                    Text(dUnit.rawValue.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppTheme.tealCyan)
                }
            }

            if item.size == .square {
                Spacer(minLength: 0)
                Text("7D Total: \(UnitConverter.formatNumber(weeklyTotal)) \(dUnit.rawValue)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if item.size == .large {
                let chartPayload = largeChartPayload(for: .distance, timeframe: .sevenDays)
                BentoLargeEmbeddedChartView(
                    payload: chartPayload,
                    accentColor: AppTheme.tealCyan,
                    timeframeLabel: L10n.string("7D"),
                    emptyMessage: L10n.string("No distance logged this week"),
                    animProgress: animProgress
                )
                .frame(maxHeight: .infinity)
                Text("7D Total: \(UnitConverter.formatNumber(weeklyTotal)) \(dUnit.rawValue)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Spacer(minLength: 0)
                miniBarSparkline(days: days, maxValue: maxDist, todayISO: DateKey.format(Date()), tint: AppTheme.tealCyan, barHeight: 42)
            }
        }
    }

    // MARK: - 6. Calories Burned (3-Tier)

    @ViewBuilder
    private var caloriesContent: some View {
        let summary = store.todayCalorieSummary()
        let days = last7DaysCalorieSeries()
        let maxCal = max(100.0, days.map(\.val).max() ?? 500.0)

        VStack(alignment: .leading, spacing: 8) {
            cardHeader(title: L10n.string("Calories"), icon: item.kind.iconName, tint: AppTheme.coralOrange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Active Burn · \(summary.tier.badgeLabel)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    CountingNumberText(value: summary.activeKcal * animProgress) { val in
                        UnitConverter.formatInteger(val)
                    }
                    .roundedNumeric(size: item.size == .large ? 28 : 22, weight: .bold)
                    .foregroundStyle(AppTheme.coralOrange)
                    Text("KCAL")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppTheme.coralOrange)
                }
            }

            if item.size == .square {
                Spacer(minLength: 0)
                Text("BMR \(Int(summary.bmrKcal)) · TDEE \(Int(summary.tdeeKcal))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if item.size == .large {
                let chartPayload = largeChartPayload(for: .caloriesBurned, timeframe: .sevenDays)
                BentoLargeEmbeddedChartView(
                    payload: chartPayload,
                    accentColor: AppTheme.coralOrange,
                    timeframeLabel: L10n.string("7D"),
                    emptyMessage: L10n.string("Log workouts or sync Health for burn trend"),
                    animProgress: animProgress
                )
                .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
                miniBarSparkline(days: days, maxValue: maxCal, todayISO: DateKey.format(Date()), tint: AppTheme.coralOrange, barHeight: 40)
            }
        }
    }

    // MARK: - 7. Workout Streak

    @ViewBuilder
    private var streakContent: some View {
        let calData = AnalyticsEngine.computeCalendarAnalytics(
            workouts: store.appData.workouts,
            exercises: store.appData.exercises,
            weeklyWorkoutGoal: store.appData.goals.weeklyWorkouts
        )
        let amber = Color(hex: 0xF59E0B)

        VStack(alignment: .leading, spacing: 8) {
            cardHeader(title: L10n.string("Streak"), icon: item.kind.iconName, tint: amber)

            VStack(alignment: .leading, spacing: 2) {
                Text("Active Streak")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    CountingNumberText(value: Double(calData.activeWeekStreak) * animProgress) { val in
                        "\(Int(val.rounded()))"
                    }
                    .roundedNumeric(size: item.size == .large ? 28 : 22, weight: .bold)
                    .foregroundStyle(amber)
                    Text("WEEKS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(amber)
                }
            }

            if item.size == .large {
                let chartPayload = largeChartPayload(for: .workoutStreak, timeframe: .threeMonths)
                BentoLargeEmbeddedChartView(
                    payload: chartPayload,
                    accentColor: amber,
                    timeframeLabel: L10n.string("3M"),
                    emptyMessage: L10n.string("Complete workouts to build your streak"),
                    animProgress: animProgress
                )
                .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
            }

            HStack {
                Text("Daily: \(calData.currentDailyStreak)d")
                Spacer()
                Text("Best: \(calData.bestActiveWeekStreak)w")
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - 8. Exercise 1RM

    @ViewBuilder
    private var exercise1RMContent: some View {
        let exId = item.exerciseId ?? store.appData.workouts.first?.exercises.first?.exerciseId ?? "bench-press-barbell"
        let exDef = store.appData.exercises.first(where: { $0.id == exId })
        let exName = exDef.map { ExerciseLocalization.localizedName(for: $0) } ?? L10n.string("Exercise 1RM")
        let series = AnalyticsEngine.computeExerciseProgressSeries(
            store.appData.workouts,
            exerciseId: exId,
            exercises: store.appData.exercises,
            window: StatsTimeframe.standard(.threeMonths).resolve()
        )
        let latest1RM = series.last?.estimated1RM ?? 0
        let best1RM = series.map(\.estimated1RM).max() ?? 0
        let blue = AppTheme.adaptiveBlue(for: colorScheme)

        VStack(alignment: .leading, spacing: 8) {
            cardHeader(title: exName, icon: item.kind.iconName, tint: blue)

            VStack(alignment: .leading, spacing: 2) {
                Text("Est. 1RM")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    let unit = wUnit
                    let disp1RM = UnitConverter.displayWeight(latest1RM, unit: unit)
                    CountingNumberText(value: disp1RM * animProgress) { val in
                        UnitConverter.formatNumber(val)
                    }
                    .roundedNumeric(size: item.size == .large ? 28 : 22, weight: .bold)
                    .foregroundStyle(blue)
                    Text(unit.rawValue.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(blue)
                }
            }

            if item.size == .large {
                let chartPayload = largeChartPayload(for: .exercise1RM, timeframe: .threeMonths, exerciseId: exId)
                BentoLargeEmbeddedChartView(
                    payload: chartPayload,
                    accentColor: blue,
                    timeframeLabel: L10n.string("3M"),
                    emptyMessage: L10n.format("Log sets for %@ to chart 1RM", exName),
                    animProgress: animProgress
                )
                .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
            }

            Text("3M Peak: \(UnitConverter.formatWeightWithUnit(best1RM, unit: wUnit))")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    // MARK: - 9. Muscle Split

    @ViewBuilder
    private var muscleSplitContent: some View {
        let split = AnalyticsEngine.computeMuscleGroupSplit(
            store.appData.workouts,
            exercises: store.appData.exercises,
            window: StatsTimeframe.quick(.oneWeek).resolve()
        )
        let topList = Array(split.prefix(item.size == .large ? 5 : 3))

        VStack(alignment: .leading, spacing: 8) {
            cardHeader(title: L10n.string("Muscle Split"), icon: item.kind.iconName, tint: accentColor)

            if topList.isEmpty {
                Spacer(minLength: 0)
                Text("Log a workout to see muscle distribution")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else if item.size == .large {
                let chartPayload = largeChartPayload(for: .muscleGroupSplit, timeframe: .sevenDays)
                BentoLargeEmbeddedChartView(
                    payload: chartPayload,
                    accentColor: accentColor,
                    timeframeLabel: L10n.string("7D"),
                    emptyMessage: L10n.string("Log a workout to see muscle distribution"),
                    animProgress: animProgress
                )
                .frame(maxHeight: .infinity)

                if let top = topList.first {
                    Text("Top: \(top.muscleGroup.localizedName) (\(top.sets) sets · \(Int(top.percentage.rounded()))%)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else {
                VStack(spacing: 6) {
                    ForEach(topList) { muscleItem in
                        HStack(spacing: 8) {
                            Text(muscleItem.muscleGroup.localizedName)
                                .font(.system(size: 11, weight: .semibold))
                                .frame(width: 82, alignment: .leading)
                                .lineLimit(1)
                            progressCapsule(fraction: muscleItem.percentage / 100.0, tint: AppTheme.muscleColor(for: muscleItem.muscleGroup))
                            Text("\(muscleItem.sets)s")
                                .roundedNumeric(size: 11, weight: .bold)
                                .foregroundStyle(.secondary)
                                .frame(width: 28, alignment: .trailing)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - 10. Session Duration

    @ViewBuilder
    private var sessionDurationContent: some View {
        let recent = Array(store.appData.workouts.sorted { $0.date > $1.date }.prefix(7).reversed())
        let avgMin = recent.isEmpty ? 0 : recent.map { max(1, $0.durationSec / 60) }.reduce(0, +) / recent.count
        let lastMin = recent.last.map { max(1, $0.durationSec / 60) } ?? 0

        VStack(alignment: .leading, spacing: 8) {
            cardHeader(title: L10n.string("Duration"), icon: item.kind.iconName, tint: accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text("Avg Session")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    CountingNumberText(value: Double(avgMin) * animProgress) { val in
                        "\(Int(val.rounded()))"
                    }
                    .roundedNumeric(size: item.size == .large ? 28 : 22, weight: .bold)
                    .foregroundStyle(accentColor)
                    Text("MIN")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accentColor)
                }
            }

            if item.size == .large {
                let chartPayload = largeChartPayload(for: .sessionDuration, timeframe: .oneMonth)
                BentoLargeEmbeddedChartView(
                    payload: chartPayload,
                    accentColor: accentColor,
                    timeframeLabel: L10n.string("1M"),
                    emptyMessage: L10n.string("Log workouts to chart session duration"),
                    animProgress: animProgress
                )
                .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
            }

            Text("Last session: \(lastMin) min")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func largeChartPayload(
        for kind: HomeBlockKind,
        timeframe: DetailChartTimeframe,
        exerciseId: String? = nil
    ) -> HomeBlockDetailPayload {
        HomeDetailAnalytics.buildPayload(
            for: kind,
            timeframe: timeframe,
            appData: store.appData,
            userProfile: store.userProfile,
            healthKitDaily: store.resolvedDailyActivityHistory,
            healthKitWorkouts: store.healthKit.workoutMetricsByID,
            bodyMeasurements: store.healthKit.bodyMeasurements,
            units: store.unitPreferences,
            exerciseId: exerciseId
        )
    }

    // MARK: - Shared Sparkline & Progress Helpers

    private func progressCapsule(fraction: Double, tint: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, geo.size.width * max(0.05, min(1.0, fraction * animProgress))))
            }
        }
        .frame(height: 7)
    }

    private func miniBarSparkline(
        days: [(label: String, iso: String, val: Double)],
        maxValue: Double,
        todayISO: String,
        tint: Color,
        barHeight: CGFloat
    ) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(days, id: \.iso) { day in
                    let pct = day.val > 0 ? max(0.18, min(1.0, day.val / maxValue)) : 0.10
                    let isToday = day.iso == todayISO
                    GeometryReader { geo in
                        ZStack(alignment: .bottom) {
                            Capsule().fill(Color.primary.opacity(0.05))
                            Capsule()
                                .fill(day.val > 0 ? tint : (isToday ? tint.opacity(0.35) : Color.clear))
                                .frame(height: geo.size.height * pct * animProgress)
                        }
                    }
                    .frame(height: barHeight)
                }
            }

            HStack(spacing: 6) {
                ForEach(days, id: \.iso) { day in
                    Text(day.label)
                        .font(.caption2.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(day.iso == todayISO ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func compactWeekdayLabel(for date: Date, calendar: Calendar) -> String {
        if AppLocalization.isVietnamese() {
            let weekday = calendar.component(.weekday, from: date) // 1=Sun, 2=Mon...7=Sat
            switch weekday {
            case 2: return "T2"
            case 3: return "T3"
            case 4: return "T4"
            case 5: return "T5"
            case 6: return "T6"
            case 7: return "T7"
            default: return "CN"
            }
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEEEE"
        return formatter.string(from: date)
    }

    private func last7DaysHealthSeries(
        extract: (HealthKitDailySnapshot?) -> Double
    ) -> [(label: String, iso: String, val: Double)] {
        let cal = Calendar(identifier: .gregorian)
        let today = Date()
        let todayISO = DateKey.format(today)
        let history = store.resolvedDailyActivityHistory
        let todaySnap = store.resolvedTodayActivitySnapshot(now: today)

        return (-6...0).map { offset in
            let d = cal.date(byAdding: .day, value: offset, to: today) ?? today
            let iso = DateKey.format(d)
            let snap = history[iso] ?? (iso == todayISO ? todaySnap : nil)
            return (compactWeekdayLabel(for: d, calendar: cal), iso, extract(snap))
        }
    }

    private func last7DaysCalorieSeries() -> [(label: String, iso: String, val: Double)] {
        let cal = Calendar(identifier: .gregorian)
        let today = Date()
        let biometrics = store.resolvedBiometrics(asOf: today)
        let history = store.resolvedDailyActivityHistory

        return (-6...0).map { offset in
            let d = cal.date(byAdding: .day, value: offset, to: today) ?? today
            let iso = DateKey.format(d)
            let snap = history[iso] ?? HealthKitDailySnapshot(dateKey: iso, source: .none)
            let summary = CalorieEngine.computeDailySummary(
                dateKey: iso,
                workouts: store.appData.workouts,
                exercises: store.appData.exercises,
                biometrics: biometrics,
                dailySnapshot: snap,
                workoutMetricsByID: store.healthKit.workoutMetricsByID
            )
            return (compactWeekdayLabel(for: d, calendar: cal), iso, summary.activeKcal)
        }
    }
}

// MARK: - Embedded Swift Chart for Large (2x2) Bento Cards

private struct BentoLargeEmbeddedChartView: View {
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
