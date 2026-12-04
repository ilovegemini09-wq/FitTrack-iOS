import Charts
import SwiftUI

public struct WorkoutCelebrationSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    public let session: WorkoutSession
    public let onDone: () -> Void

    @State private var weightText: String = ""

    private var wUnit: WeightUnit { store.unitPreferences.weight }

    private var insights: CelebrationInsights {
        AnalyticsEngine.computeCelebrationInsights(
            session: session,
            previousWorkouts: store.appData.workouts.filter { $0.id != session.id },
            exercises: store.appData.exercises,
            goals: store.appData.goals
        )
    }

    public init(session: WorkoutSession, onDone: @escaping () -> Void) {
        self.session = session
        self.onDone = onDone
    }

    public var body: some View {
        let data = insights

        NavigationStack {
            ZStack {
                ScrollView {
                    VStack(spacing: 16) {
                        // Hero Header
                        VStack(spacing: 8) {
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 36, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 72, height: 72)
                                .background(
                                    LinearGradient(
                                        colors: [AppTheme.coralOrange, AppTheme.electricBlue],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .clipShape(Circle())
                                .shadow(color: AppTheme.coralOrange.opacity(0.35), radius: 12, x: 0, y: 4)

                            Text("Workout Complete!")
                                .font(.title2.weight(.bold))
                            Text("\(session.title) · \(DateKey.formatDurationMMSS(session.durationSec))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 8)

                        // Key Totals
                        HStack(spacing: 10) {
                            statPill(
                                label: "Volume",
                                value: "\(UnitConverter.formatInteger(UnitConverter.displayVolume(data.totalVolumeKg, unit: wUnit))) \(wUnit.rawValue)",
                                color: AppTheme.tealCyan
                            )
                            statPill(
                                label: "Working Sets",
                                value: "\(data.workingSetsCount)",
                                color: AppTheme.electricBlue
                            )
                            statPill(
                                label: "Streak",
                                value: "\(data.currentStreakDays)d",
                                color: AppTheme.coralOrange
                            )
                        }

                        // Effort & Recovery Rating
                        VStack(alignment: .leading, spacing: 4) {
                            Text(data.effortRating.title)
                                .font(.subheadline.weight(.bold))
                            Text(data.effortRating.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fitTrackCard(padding: 14)

                        // Broken PRs
                        if !data.brokenPRs.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("New Personal Records", systemImage: "flame.fill")
                                    .font(.headline)
                                    .foregroundStyle(AppTheme.coralOrange)

                                ForEach(data.brokenPRs) { pr in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(pr.exerciseName)
                                                .font(.subheadline.weight(.bold))
                                            Text(pr.badges.joined(separator: " · "))
                                                .font(.caption)
                                                .foregroundStyle(AppTheme.coralOrange)
                                        }
                                        Spacer()
                                        Text("\(UnitConverter.formatWeightValue(pr.weightKg, unit: wUnit)) \(wUnit.rawValue) × \(pr.reps)")
                                            .roundedNumeric(size: 14, weight: .bold)
                                    }
                                    .padding(10)
                                    .background(AppTheme.coralOrange.opacity(0.08))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                            .fitTrackCard(padding: 16)
                        }

                        // Featured Lift Sparkline
                        if !data.sparklinePoints.isEmpty, let name = data.featuredExerciseName {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("\(name) · Est. 1RM Trend")
                                    .font(.headline)
                                Chart(data.sparklinePoints) { pt in
                                    let val = UnitConverter.displayWeight(pt.estimated1RM, unit: wUnit)
                                    LineMark(
                                        x: .value("Session", pt.label),
                                        y: .value("1RM", val)
                                    )
                                    .foregroundStyle(AppTheme.electricBlue)
                                    PointMark(
                                        x: .value("Session", pt.label),
                                        y: .value("1RM", val)
                                    )
                                    .foregroundStyle(pt.isToday ? AppTheme.coralOrange : AppTheme.electricBlue)
                                }
                                .frame(height: 140)
                            }
                            .fitTrackCard(padding: 16)
                        }

                        // Overload Recommendations
                        if !data.overloadTips.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Next Session Targets", systemImage: "arrow.up.right.circle.fill")
                                    .font(.headline)
                                    .foregroundStyle(AppTheme.tealCyan)
                                ForEach(data.overloadTips) { tip in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(tip.exerciseName)
                                            .font(.caption.weight(.bold))
                                        Text(tip.tip)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fitTrackCard(padding: 16)
                        }

                        // Quick Post-Workout Bodyweight
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Log Today's Bodyweight (\(wUnit.rawValue))")
                                .font(.headline)
                            HStack(spacing: 10) {
                                Button("-0.5") { adjustWeight(-0.5) }
                                    .buttonStyle(.bordered)
                                TextField("75.0", text: $weightText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.center)
                                    .roundedNumeric(size: 18, weight: .bold)
                                    .frame(height: 40)
                                    .background(AppTheme.secondarySurface(for: colorScheme))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                Button("+0.5") { adjustWeight(0.5) }
                                    .buttonStyle(.bordered)
                            }
                        }
                        .fitTrackCard(padding: 16)

                        Button("Done") {
                            commitWeightIfValid()
                            onDone()
                        }
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(AppTheme.electricBlue)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                }

                ConfettiOverlayView()
                    .ignoresSafeArea()
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                let latestKg = store.appData.bodyweight.first?.weightKg ?? 75.0
                weightText = UnitConverter.formatWeightValue(latestKg, unit: wUnit)
            }
        }
    }

    private func statPill(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .roundedNumeric(size: 16, weight: .bold)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .fitTrackCard(padding: 12, cornerRadius: 16)
    }

    private func adjustWeight(_ deltaDisplay: Double) {
        let current = Double(weightText.replacingOccurrences(of: ",", with: ".")) ?? 75.0
        let next = max(20.0, min(500.0, ((current + deltaDisplay) * 10.0).rounded() / 10.0))
        weightText = UnitConverter.formatNumber(next)
    }

    private func commitWeightIfValid() {
        guard let val = Double(weightText.replacingOccurrences(of: ",", with: ".")), val >= 20, val <= 500 else {
            return
        }
        let canonicalKg = UnitConverter.canonicalWeight(val, unit: wUnit)
        store.addBodyweight(
            BodyweightEntry(
                id: "bw_\(Int(Date().timeIntervalSince1970 * 1000))",
                date: DateKey.format(Date()),
                weightKg: canonicalKg
            )
        )
    }
}
