import Charts
import SwiftUI

public struct ExerciseDetailSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    public let exercise: ExerciseDefinition

    private enum DetailTab: String, CaseIterable, Identifiable {
        case summary = "Summary"
        case history = "History"
        case howTo = "How to"
        public var id: String { rawValue }
    }

    private enum StrengthMetric: String, CaseIterable, Identifiable {
        case heaviest = "Heaviest Weight"
        case estimated1RM = "Estimated 1RM"
        case bestSetVolume = "Best Set Volume"
        public var id: String { rawValue }
    }

    @State private var activeTab: DetailTab = .summary
    @State private var metric: StrengthMetric = .heaviest
    @State private var youtubeInput: String
    @State private var urlSaved = false
    @State private var urlError: String?

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }

    public init(exercise: ExerciseDefinition) {
        self.exercise = exercise
        _youtubeInput = State(initialValue: exercise.youtubeUrl ?? "")
    }

    private var progressSeries: [ExerciseProgressPoint] {
        AnalyticsEngine.computeExerciseProgressSeries(
            store.appData.workouts,
            exerciseId: exercise.id,
            exercises: store.appData.exercises,
            window: StatsTimeframe.standard(.all).resolve()
        )
    }

    private var historySessions: [(workout: WorkoutSession, sets: [WorkoutSet], note: String?)] {
        store.appData.workouts
            .sorted { $0.date > $1.date }
            .compactMap { w in
                let logs = w.exercises.filter { $0.exerciseId == exercise.id }
                let completed = logs.flatMap { $0.sets.filter(\.completed) }
                guard !completed.isEmpty else { return nil }
                return (w, completed, logs.compactMap(\.note).first)
            }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Section", selection: $activeTab) {
                        ForEach(DetailTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)

                    switch activeTab {
                    case .summary:
                        summarySection
                    case .history:
                        historySection
                    case .howTo:
                        howToSection
                    }
                }
                .padding(16)
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        // Target Muscles Visual
        VStack(alignment: .leading, spacing: 10) {
            Text("Target Muscles")
                .font(.headline)
            Text("Primary: \(exercise.muscleGroup.rawValue)\(exercise.secondaryMuscles.map { " · Secondary: \($0.map(\.rawValue).joined(separator: ", "))" } ?? "")")
                .font(.caption)
                .foregroundStyle(.secondary)
            MuscleAnatomyView(
                primary: exercise.muscleGroup,
                secondary: exercise.secondaryMuscles ?? []
            )
        }
        .fitTrackCard(padding: 16)

        // Progress Chart
        VStack(alignment: .leading, spacing: 12) {
            Text("Progression")
                .font(.headline)

            if exercise.kind == .strength {
                Picker("Metric", selection: $metric) {
                    ForEach(StrengthMetric.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
            }

            if progressSeries.isEmpty {
                Text("Log at least one completed set to see your progression chart.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                Chart(progressSeries) { point in
                    let yVal = chartValue(for: point)
                    AreaMark(
                        x: .value("Date", point.label),
                        y: .value("Value", yVal)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [AppTheme.electricBlue.opacity(0.25), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Date", point.label),
                        y: .value("Value", yVal)
                    )
                    .foregroundStyle(AppTheme.electricBlue)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    PointMark(
                        x: .value("Date", point.label),
                        y: .value("Value", yVal)
                    )
                    .foregroundStyle(AppTheme.electricBlue)
                }
                .frame(height: 190)
            }
        }
        .fitTrackCard(padding: 16)
    }

    @ViewBuilder
    private var historySection: some View {
        if historySessions.isEmpty {
            ContentUnavailableView(
                "No History Yet",
                systemImage: "clock",
                description: Text("Complete a workout with \(exercise.name) to see your past sets here.")
            )
        } else {
            ForEach(historySessions, id: \.workout.id) { item in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(item.workout.title)
                            .font(.subheadline.weight(.bold))
                        Spacer()
                        Text(DateKey.formatFull(item.workout.date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let note = item.note, !note.isEmpty {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(item.sets.enumerated()), id: \.element.id) { idx, s in
                        HStack {
                            Text("Set \(idx + 1)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            if let badge = s.setType?.badgeText {
                                Text(badge)
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(AppTheme.coralOrange.opacity(0.15))
                                    .foregroundStyle(AppTheme.coralOrange)
                                    .clipShape(Capsule())
                            }
                            Spacer()
                            Text(formatSet(s))
                                .roundedNumeric(size: 13, weight: .semibold)
                        }
                    }
                }
                .fitTrackCard(padding: 14)
            }
        }
    }

    @ViewBuilder
    private var howToSection: some View {
        let steps = ExerciseGuides.instructions(for: exercise)
        VStack(alignment: .leading, spacing: 12) {
            Text("Form & Technique")
                .font(.headline)

            ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(idx + 1)")
                        .roundedNumeric(size: 12, weight: .bold)
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(AppTheme.electricBlue)
                        .clipShape(Circle())
                    Text(step)
                        .font(.subheadline)
                }
            }
        }
        .fitTrackCard(padding: 16)

        VStack(alignment: .leading, spacing: 10) {
            Text("Video Reference")
                .font(.headline)

            HStack {
                TextField("Paste YouTube URL...", text: $youtubeInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.caption)
                    .padding(10)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                Button("Save") {
                    let trimmed = youtubeInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        var updated = exercise
                        updated.youtubeUrl = nil
                        store.updateExercise(updated)
                        urlError = nil
                        urlSaved = true
                    } else if ExerciseGuides.extractYouTubeVideoID(from: trimmed) != nil {
                        var updated = exercise
                        updated.youtubeUrl = trimmed
                        store.updateExercise(updated)
                        urlError = nil
                        urlSaved = true
                    } else {
                        urlError = "Please enter a valid YouTube URL."
                        urlSaved = false
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(AppTheme.electricBlue)
                .clipShape(Capsule())
            }

            if let urlError {
                Text(urlError).font(.caption).foregroundStyle(.red)
            } else if urlSaved {
                Text("Saved video link.").font(.caption).foregroundStyle(AppTheme.tealCyan)
            }

            if let vid = ExerciseGuides.extractYouTubeVideoID(from: exercise.youtubeUrl),
               let watchURL = ExerciseGuides.youtubeWatchURL(videoID: vid) {
                Link(destination: watchURL) {
                    Label("Watch Saved Video on YouTube", systemImage: "play.rectangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)
                }
            }

            if let searchURL = ExerciseGuides.youtubeSearchURL(for: exercise.name) {
                Link(destination: searchURL) {
                    Label("Search Form Tutorials on YouTube", systemImage: "magnifyingglass")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                }
            }
        }
        .fitTrackCard(padding: 16)
    }

    private func chartValue(for p: ExerciseProgressPoint) -> Double {
        switch exercise.kind {
        case .cardio:
            return UnitConverter.displayDistance(p.distanceKm, unit: dUnit)
        case .reps:
            return Double(p.maxReps)
        case .strength:
            switch metric {
            case .heaviest: return UnitConverter.displayWeight(p.heaviestWeight, unit: wUnit)
            case .estimated1RM: return UnitConverter.displayWeight(p.estimated1RM, unit: wUnit)
            case .bestSetVolume: return UnitConverter.displayVolume(p.bestSetVolume, unit: wUnit)
            }
        }
    }

    private func formatSet(_ s: WorkoutSet) -> String {
        switch exercise.kind {
        case .cardio:
            return "\(UnitConverter.formatDistanceWithUnit(s.distanceKm ?? 0, unit: dUnit)) · \(DateKey.formatDurationMMSS(s.durationSec ?? 0))"
        case .reps:
            return "\(s.reps) reps"
        case .strength:
            return "\(UnitConverter.formatWeightWithUnit(s.weightKg, unit: wUnit)) × \(s.reps)"
        }
    }
}
