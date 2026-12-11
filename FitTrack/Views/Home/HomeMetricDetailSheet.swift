import Charts
import SwiftUI
import UIKit

public struct HomeMetricDetailSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    public let item: HomeBentoItem

    @State private var timeframe: DetailChartTimeframe = .sevenDays
    @State private var selectedPointID: String?
    @State private var showGoalEditor = false
    @State private var showMotionPermissionAlert = false
    @State private var selectedExerciseID: String = ""

    public init(item: HomeBentoItem) {
        self.item = item
    }

    private var accentColor: Color { Color(hex: item.kind.accentHex) }

    private var shouldShowMotionBanner: Bool {
        (item.kind == .steps || item.kind == .distance)
            && !store.isHealthKitActivelyAuthorized
            && store.pedometer.authorizationStatus != .authorized
            && store.pedometer.isStepCountingAvailable
    }

    private var payload: HomeBlockDetailPayload {
        let exId = item.kind == .exercise1RM
            ? (selectedExerciseID.isEmpty ? item.exerciseId : selectedExerciseID)
            : item.exerciseId

        return HomeDetailAnalytics.buildPayload(
            for: item.kind,
            timeframe: timeframe,
            appData: store.appData,
            userProfile: store.userProfile,
            healthKitDaily: store.resolvedDailyActivityHistory,
            healthKitWorkouts: store.healthKit.workoutMetricsByID,
            bodyMeasurements: store.healthKit.bodyMeasurements,
            units: store.unitPreferences,
            exerciseId: exId
        )
    }

    private var selectedPoint: MetricChartPoint? {
        guard let selectedPointID else { return nil }
        return payload.points.first { $0.id == selectedPointID }
    }

    public var body: some View {
        let currentPayload = payload

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    durationPills

                    heroHeader(payload: currentPayload)

                    if shouldShowMotionBanner {
                        motionEnableBanner
                    }

                    if item.kind == .exercise1RM {
                        exercisePickerRow
                    }

                    chartCard(payload: currentPayload)

                    summaryStrip(summary: currentPayload.summary)

                    contributingLogsSection(logs: currentPayload.logs)
                }
                .padding(16)
            }
            .modifier(ActivityDetailRefreshModifier(
                isEnabled: item.kind == .steps || item.kind == .distance || item.kind == .caloriesBurned,
                onRefresh: { [store] in
                    await store.refreshActivitySourcesOnLaunchOrForeground()
                }
            ))
            .softTopScrollEdgeEffect()
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationTitle(currentPayload.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if item.kind == .activityRing || item.kind == .targetWeight {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Edit Goals") {
                            showGoalEditor = true
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ModalCloseButton("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showGoalEditor) {
                GoalEditorSheet()
            }
            .onAppear {
                if selectedExerciseID.isEmpty {
                    selectedExerciseID = item.exerciseId
                        ?? store.appData.workouts.first?.exercises.first?.exerciseId
                        ?? store.appData.exercises.first?.id
                        ?? "bench-press-barbell"
                }
            }
            .task(id: timeframe) {
                if item.kind == .steps || item.kind == .distance || item.kind == .caloriesBurned {
                    await store.ensureDailyActivityHistory(daysBack: timeframe.daysBack)
                }
            }
            .alert("Motion & Fitness Access Needed", isPresented: $showMotionPermissionAlert) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Allow Motion & Fitness access in Settings → Privacy & Security → Motion & Fitness → FitTrack to track steps, distance, and floors climbed.")
            }
            .onChange(of: timeframe) { _, _ in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                selectedPointID = nil
            }
            .onChange(of: selectedPointID) { oldVal, newVal in
                if newVal != nil && newVal != oldVal {
                    UISelectionFeedbackGenerator().selectionChanged()
                }
            }
        }
    }

    // MARK: - Segmented Duration Pills

    private var durationPills: some View {
        Picker("Timeframe", selection: $timeframe) {
            ForEach(DetailChartTimeframe.allCases) { preset in
                Text(preset.displayLabel).tag(preset)
            }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Hero Header

    private func heroHeader(payload: HomeBlockDetailPayload) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(payload.subtitle)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(payload.heroValue)
                    .roundedNumeric(size: 34, weight: .bold)
                    .foregroundStyle(accentColor)
                Text(payload.heroUnit)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accentColor)
            }

            if let floorsBadgeText = payload.floorsBadgeText {
                HStack(spacing: 5) {
                    Image(systemName: "figure.stairs")
                        .font(.caption2.weight(.bold))
                    Text(floorsBadgeText)
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(accentColor.opacity(0.12))
                .clipShape(Capsule())
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitTrackCard(padding: 16)
    }

    @ViewBuilder
    private var motionEnableBanner: some View {
        let isDenied = store.pedometer.authorizationStatus == .denied
            || store.pedometer.authorizationStatus == .restricted
        let isSyncing = store.pedometer.isSyncing

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "figure.walk.motion")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(accentColor)
                    .frame(width: 34, height: 34)
                    .background(accentColor.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(isDenied ? "Motion & Fitness Access Needed" : "Enable Motion & Steps")
                        .font(.subheadline.weight(.bold))
                    Text("Track daily steps, walking distance, and floors climbed directly from iPhone sensors—no Apple Health entitlement required.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            motionBannerActionButton(isDenied: isDenied, isSyncing: isSyncing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitTrackCard(padding: 14)
    }

    @ViewBuilder
    private func motionBannerActionButton(isDenied: Bool, isSyncing: Bool) -> some View {
        let actionLabel = HStack(spacing: 6) {
            if isSyncing {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: isDenied ? "gearshape.fill" : "figure.walk")
            }
            Text(
                isSyncing
                    ? L10n.string("Syncing Motion & Steps...")
                    : (isDenied ? L10n.string("Open Settings") : L10n.string("Enable Motion & Steps"))
            )
            .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity)

        if #available(iOS 26.0, *) {
            Button {
                handleMotionBannerTap(isDenied: isDenied)
            } label: {
                actionLabel
            }
            .buttonStyle(.glassProminent)
            .tint(accentColor)
            .disabled(isSyncing)
        } else {
            Button {
                handleMotionBannerTap(isDenied: isDenied)
            } label: {
                actionLabel
            }
            .buttonStyle(.borderedProminent)
            .tint(accentColor)
            .disabled(isSyncing)
        }
    }

    private func handleMotionBannerTap(isDenied: Bool) {
        if isDenied {
            showMotionPermissionAlert = true
            return
        }
        Task {
            let result = await store.syncFromPedometer()
            if result == .needsSettingsPermission {
                showMotionPermissionAlert = true
            }
        }
    }

    // MARK: - Exercise Picker (for Exercise 1RM)

    private var exercisePickerRow: some View {
        let strengthExercises = store.appData.exercises.filter { $0.kind == .strength }
        let currentName = strengthExercises.first(where: { $0.id == selectedExerciseID }).map {
            ExerciseLocalization.localizedName(for: $0)
        } ?? L10n.string("Select Exercise")

        return Menu {
            ForEach(strengthExercises) { ex in
                Button(ExerciseLocalization.localizedName(for: ex)) {
                    selectedExerciseID = ex.id
                    store.updateExercise1RMBlock(id: item.id, exerciseId: ex.id)
                }
            }
        } label: {
            HStack {
                Label("Exercise", systemImage: "dumbbell.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text(currentName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accentColor)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .fitTrackCard(padding: 14)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Native Swift Charts Card with Touch Scrubbing

    @ViewBuilder
    private func chartCard(payload: HomeBlockDetailPayload) -> some View {
        let points = payload.points

        VStack(alignment: .leading, spacing: 10) {
            if points.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("No data recorded in this timeframe yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 200)
            } else {
                Chart {
                    ForEach(points) { pt in
                        if payload.chartStyle == .bar {
                            BarMark(
                                x: .value("Period", pt.id),
                                y: .value("Value", pt.value)
                            )
                            .foregroundStyle(
                                selectedPointID == nil || selectedPointID == pt.id
                                    ? accentColor
                                    : accentColor.opacity(0.32)
                            )
                            .cornerRadius(points.count <= 14 ? 5 : 2)
                        } else {
                            AreaMark(
                                x: .value("Period", pt.id),
                                y: .value("Value", pt.value)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [accentColor.opacity(0.28), accentColor.opacity(0.02)],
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
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .interpolationMethod(.catmullRom)

                            if points.count <= 20 || selectedPointID == pt.id {
                                PointMark(
                                    x: .value("Period", pt.id),
                                    y: .value("Value", pt.value)
                                )
                                .foregroundStyle(accentColor)
                                .symbolSize(selectedPointID == pt.id ? 64 : 26)
                            }
                        }
                    }

                    if let refVal = payload.referenceValue, refVal > 0 {
                        RuleMark(y: .value("Target", refVal))
                            .foregroundStyle(Color.secondary.opacity(0.55))
                            .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                            .annotation(position: .top, alignment: .trailing) {
                                if let refLabel = payload.referenceLabel {
                                    Text(refLabel)
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                    }

                    if let activePt = selectedPoint {
                        RuleMark(x: .value("Selected", activePt.id))
                            .foregroundStyle(Color.primary.opacity(0.28))
                            .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                            .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                scrubCalloutPill(for: activePt)
                            }
                    }
                }
                .chartXSelection(value: $selectedPointID)
                .chartXAxis {
                    let strideCount = max(1, points.count / 5)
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
                                    .font(.system(size: 10, weight: .medium))
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(Color.secondary.opacity(0.22))
                        AxisValueLabel()
                            .font(.system(size: 10, weight: .medium))
                    }
                }
                .frame(height: 220)
                .animation(.easeInOut(duration: 0.25), value: timeframe)
            }
        }
        .fitTrackCard(padding: 16)
    }

    private func scrubCalloutPill(for point: MetricChartPoint) -> some View {
        VStack(spacing: 2) {
            Text(point.label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(point.detail.isEmpty ? UnitConverter.formatNumber(point.value) : point.detail)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(AppTheme.cardBackground(for: colorScheme))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(accentColor.opacity(0.45), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.14), radius: 6, x: 0, y: 2)
    }

    // MARK: - 3-Metric Summary Strip

    private func summaryStrip(summary: MetricSummaryStats) -> some View {
        HStack(spacing: 10) {
            summaryTile(title: L10n.string("AVERAGE"), value: summary.averageLabel, tint: .primary)
            summaryTile(title: L10n.string("PEAK / BEST"), value: summary.peakLabel, tint: accentColor)
            summaryTile(
                title: L10n.string("VS PREV PERIOD"),
                value: summary.changePercentText,
                tint: {
                    switch summary.changeIsPositive {
                    case .some(true): return AppTheme.tealCyan
                    case .some(false): return AppTheme.coralOrange
                    case .none: return .secondary
                    }
                }()
            )
        }
    }

    private func summaryTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .roundedNumeric(size: 15, weight: .bold)
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitTrackCard(padding: 12, cornerRadius: 16)
    }

    // MARK: - Recent Contributing Logs

    @ViewBuilder
    private func contributingLogsSection(logs: [MetricContributingLog]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("RECENT LOGS")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            if logs.isEmpty {
                Text("No contributing entries in this period.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
                    .fitTrackCard(padding: 14)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(logs.enumerated()), id: \.element.id) { idx, log in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(log.title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                Text(log.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            Text(log.valueLabel)
                                .roundedNumeric(size: 14, weight: .bold)
                                .foregroundStyle(accentColor)
                        }
                        .padding(14)

                        if idx < logs.count - 1 {
                            Divider().padding(.horizontal, 14)
                        }
                    }
                }
                .fitTrackCard(padding: 0)
            }
        }
    }
}

private struct ActivityDetailRefreshModifier: ViewModifier {
    let isEnabled: Bool
    let onRefresh: @MainActor @Sendable () async -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content.refreshable {
                await onRefresh()
            }
        } else {
            content
        }
    }
}
