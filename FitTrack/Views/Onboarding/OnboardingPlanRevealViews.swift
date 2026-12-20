import Charts
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Step 6: Building Your Plan Transition

struct OnboardingBuildingPlanView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Bindable var viewModel: OnboardingViewModel

    @State private var activeStage: Int = 0
    @State private var pulseScale: CGFloat = 0.94

    private let stageKeys = [
        "Tailoring your schedule & session length",
        "Applying joint-safe exercise checks",
        "Projecting your 8-week milestones",
    ]

    var body: some View {
        VStack(spacing: 26) {
            Spacer(minLength: 36)

            ZStack {
                Circle()
                    .fill(AppTheme.electricBlue.opacity(0.14))
                    .frame(width: 124, height: 124)
                    .scaleEffect(reduceMotion ? 1.0 : pulseScale)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [AppTheme.electricBlue, AppTheme.tealCyan],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 82, height: 82)
                    .shadow(color: AppTheme.electricBlue.opacity(0.3), radius: 16, x: 0, y: 6)

                Image(systemName: "sparkles")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 8) {
                Text("Building your plan...")
                    .font(.title.bold())
                    .multilineTextAlignment(.center)

                Text("Tailoring workouts and calorie targets to your profile")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(stageKeys.enumerated()), id: \.offset) { idx, key in
                    let completed = activeStage > idx
                    let current = activeStage == idx
                    HStack(spacing: 12) {
                        Group {
                            if completed {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(AppTheme.tealCyan)
                            } else if current {
                                ProgressView()
                                    .scaleEffect(0.85)
                            } else {
                                Image(systemName: "circle")
                                    .foregroundStyle(Color.secondary.opacity(0.4))
                            }
                        }
                        .frame(width: 22, height: 22)

                        Text(L10n.string(key, locale: store.resolvedLocale))
                            .font(.subheadline.weight(current || completed ? .semibold : .regular))
                            .foregroundStyle(completed || current ? .primary : .secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(AppTheme.cardBackground(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
            )

            Spacer(minLength: 36)
        }
        .task {
            _ = viewModel.prepareRecommendation()
            if reduceMotion {
                activeStage = 3
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                viewModel.goNext()
                return
            }

            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                pulseScale = 1.08
            }

            for stage in 1...3 {
                try? await Task.sleep(for: .milliseconds(420))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    activeStage = stage
                }
            }

            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                viewModel.goNext()
            }
        }
    }
}

// MARK: - Step 7: Personalized Plan Reveal

struct OnboardingPlanRevealView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Bindable var viewModel: OnboardingViewModel
    let isRetake: Bool
    let previewNamespace: Namespace.ID
    let onPreviewProgram: (WorkoutProgram) -> Void

    @State private var chartRevealProgress: Double = 0

    init(
        viewModel: OnboardingViewModel,
        isRetake: Bool = false,
        previewNamespace: Namespace.ID,
        onPreviewProgram: @escaping (WorkoutProgram) -> Void
    ) {
        self.viewModel = viewModel
        self.isRetake = isRetake
        self.previewNamespace = previewNamespace
        self.onPreviewProgram = onPreviewProgram
    }

    var body: some View {
        let result = viewModel.recommendation ?? viewModel.prepareRecommendation()
        let selected = viewModel.selectedProgram ?? result.topProgram
        let isTopPick = (selected.id == result.topProgram.id)
        let alternateOptions = ([result.topProgram] + result.alternatePrograms).filter { $0.id != selected.id }
        let survey = viewModel.buildSurveyInput()
        let selectedAdaptation: AdaptedProgramResult = {
            if isTopPick {
                return result.adaptation
            }
            let rawSelected = ProgramCatalog.program(id: selected.id) ?? selected
            return ProgramPersonalizer.adapt(
                rawSelected,
                for: survey,
                injuryProfile: survey.injuryProfile
            )
        }()
        let projection = (selected.id == result.topProgram.id)
            ? result.projection
            : ProgramPersonalizer.buildEightWeekProjection(for: survey, adaptedProgram: selected)

        VStack(alignment: .leading, spacing: 20) {
            OnboardingStepHeader(
                title: "Your 8-Week Blueprint Is Ready",
                subtitle: "100% Free · Built for your exact schedule, equipment, and body."
            )

            if isRetake {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.tealCyan)
                    Text("Your workout history, weigh-ins, and custom exercises stay untouched.")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(AppTheme.tealCyan.opacity(colorScheme == .dark ? 0.14 : 0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            projectionCard(projection: projection, selected: selected)

            promiseMetricsStrip(projection: projection, selected: selected)

            heroProgramCard(selected: selected, result: result, adaptation: selectedAdaptation, isTopPick: isTopPick)

            dayBreakdownCard(selected: selected, adaptation: selectedAdaptation)

            if !alternateOptions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Other Strong Matches")
                        .font(.subheadline.weight(.bold))

                    ForEach(alternateOptions) { alt in
                        alternateProgramCard(alt, isOriginalTop: alt.id == result.topProgram.id)
                    }
                }
            }
        }
        .onAppear {
            if reduceMotion {
                chartRevealProgress = 1.0
            } else {
                chartRevealProgress = 0
                withAnimation(.easeOut(duration: 0.9)) {
                    chartRevealProgress = 1.0
                }
            }
        }
    }

    private func projectionCard(projection: PlanProjection, selected: WorkoutProgram) -> some View {
        let accent = selected.goal.accentColor
        let wUnit = viewModel.unitSystem.unitPreferences.weight
        let headline: String = {
            switch projection.mode {
            case .weightLoss, .leanGain:
                if let wk8 = projection.projectedWeek8WeightKg {
                    let displayVal = UnitConverter.formatWeightWithUnit(wk8, unit: wUnit)
                    if let date = projection.estimatedGoalDate {
                        let df = DateFormatter()
                        df.locale = store.resolvedLocale
                        df.setLocalizedDateFormatFromTemplate("MMM yyyy")
                        return L10n.format("Reach %@ · Goal by %@", locale: store.resolvedLocale, displayVal, df.string(from: date))
                    }
                    return L10n.format("Projected %@ in 8 Weeks", locale: store.resolvedLocale, displayVal)
                }
                return L10n.format("Projected +%lld%% Strength in 8 Weeks", locale: store.resolvedLocale, projection.projectedStrengthGainPercent)
            case .strengthAndConsistency:
                return L10n.format("Projected +%lld%% Strength in 8 Weeks", locale: store.resolvedLocale, projection.projectedStrengthGainPercent)
            }
        }()

        let values = projection.points.map { pointValue(for: $0, mode: projection.mode, unit: wUnit) }
        let minVal = (values.min() ?? 0)
        let maxVal = (values.max() ?? 100)
        let span = max(2.0, maxVal - minVal)
        let yLower = minVal - span * 0.25
        let yUpper = maxVal + span * 0.25

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .frame(width: 28, height: 28)
                    .background(accent.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text("8-Week Outlook")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accent)
                    Text(headline)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                }

                Spacer()

                Text(L10n.format("%lld sessions", locale: store.resolvedLocale, projection.totalEightWeekSessions))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppTheme.tealCyan)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppTheme.tealCyan.opacity(0.14))
                    .clipShape(Capsule())
            }

            Chart(projection.points) { pt in
                let baseY = pointValue(for: pt, mode: projection.mode, unit: wUnit)
                let firstY = pointValue(for: projection.points[0], mode: projection.mode, unit: wUnit)
                let animatedY = firstY + (baseY - firstY) * chartRevealProgress

                AreaMark(
                    x: .value("Week", L10n.format("W%lld", locale: store.resolvedLocale, pt.week)),
                    yStart: .value("Baseline", yLower),
                    yEnd: .value("Projection", animatedY)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [accent.opacity(0.28), accent.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Week", L10n.format("W%lld", locale: store.resolvedLocale, pt.week)),
                    y: .value("Projection", animatedY)
                )
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                .foregroundStyle(accent)

                PointMark(
                    x: .value("Week", L10n.format("W%lld", locale: store.resolvedLocale, pt.week)),
                    y: .value("Projection", animatedY)
                )
                .foregroundStyle(pt.week == 8 ? AppTheme.tealCyan : accent)
                .symbolSize(pt.week == 0 || pt.week == 8 ? 55 : 32)
            }
            .chartYScale(domain: yLower...yUpper)
            .chartYAxis(.hidden)
            .frame(height: 138)

            HStack(spacing: 6) {
                milestoneBadge(L10n.string("Wk 2: Momentum", locale: store.resolvedLocale))
                milestoneBadge(L10n.string("Wk 4: Visible Changes", locale: store.resolvedLocale))
                milestoneBadge(L10n.string("Wk 8: Goal Milestone", locale: store.resolvedLocale))
            }
        }
        .padding(16)
        .liquidGlassRoundedRect(cornerRadius: 24, interactive: false)
    }

    private func pointValue(for pt: ProjectionPoint, mode: PlanProjection.Mode, unit: WeightUnit) -> Double {
        switch mode {
        case .weightLoss, .leanGain:
            return UnitConverter.displayWeight(pt.value, unit: unit)
        case .strengthAndConsistency:
            return pt.value
        }
    }

    private func milestoneBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(AppTheme.secondarySurface(for: colorScheme))
            .clipShape(Capsule())
    }

    private func heroProgramCard(
        selected: WorkoutProgram,
        result: RecommendationResult,
        adaptation: AdaptedProgramResult,
        isTopPick: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: selected.iconName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(selected.goal.accentColor)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(isTopPick ? L10n.string("Best Match", locale: store.resolvedLocale) : L10n.string("Selected Plan", locale: store.resolvedLocale))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(selected.goal.accentColor)
                            .clipShape(Capsule())

                        if adaptation.hasInjuryAdaptations {
                            let badgeText = adaptation.swappedExercisesCount > 0
                                ? L10n.format("Joint-Safe · %lld swaps", locale: store.resolvedLocale, adaptation.swappedExercisesCount)
                                : L10n.string("Gentle Load", locale: store.resolvedLocale)
                            Label(badgeText, systemImage: "checkmark.shield.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(AppTheme.tealCyan)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(AppTheme.tealCyan.opacity(0.14))
                                .clipShape(Capsule())
                        }
                    }

                    Text(selected.localizedTitle(locale: store.resolvedLocale))
                        .font(.title3.weight(.bold))
                }

                Spacer()
            }

            Text(selected.localizedSubtitle(locale: store.resolvedLocale))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                metaBadge(icon: "calendar", text: selected.localizedScheduleBadge(locale: store.resolvedLocale))
                metaBadge(icon: "clock", text: L10n.format("~%lld min", locale: store.resolvedLocale, selected.minutesPerSession))
                metaBadge(icon: "dumbbell.fill", text: selected.requiredEquipment.localizedTitle(locale: store.resolvedLocale))
            }

            if isTopPick {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(result.localizedMatchReasons(locale: store.resolvedLocale).prefix(4).enumerated()), id: \.offset) { _, reason in
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(AppTheme.tealCyan)
                            Text(reason)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.primary)
                        }
                    }
                }
                .padding(.top, 2)
            }

            Button {
                onPreviewProgram(selected)
            } label: {
                Label("Preview Full Split & Exercises", systemImage: "eye.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selected.goal.accentColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(selected.goal.accentColor.opacity(0.12))
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
            .matchedZoomSourceIfAvailable(id: "onboarding-program-preview", in: previewNamespace)
        }
        .fitTrackCard(padding: 18)
    }

    private func promiseMetricsStrip(projection: PlanProjection, selected: WorkoutProgram) -> some View {
        let wUnit = viewModel.unitSystem.unitPreferences.weight
        let outcomeValue: String = {
            if let current = projection.currentWeightKg,
               let wk8 = projection.projectedWeek8WeightKg {
                let delta = UnitConverter.displayWeight(wk8, unit: wUnit) - UnitConverter.displayWeight(current, unit: wUnit)
                let sign = delta >= 0 ? "+" : ""
                return "\(sign)\(UnitConverter.formatNumber(delta)) \(wUnit.rawValue)"
            }
            return "+\(projection.projectedStrengthGainPercent)%"
        }()
        let outcomeSubtitle = (projection.mode == .strengthAndConsistency)
            ? L10n.string("strength boost", locale: store.resolvedLocale)
            : L10n.string("8-wk target", locale: store.resolvedLocale)

        return HStack(spacing: 10) {
            metricTile(
                title: "Your Pace",
                value: "\(selected.daysPerWeek)d · ~\(selected.minutesPerSession)m",
                unit: "exact match",
                accent: AppTheme.electricBlue
            )
            metricTile(
                title: "8-Week Outcome",
                value: outcomeValue,
                unit: outcomeSubtitle,
                accent: AppTheme.tealCyan
            )
            metricTile(
                title: "Weekly Burn",
                value: "~\(UnitConverter.formatInteger(Double(projection.estimatedWeeklyActiveKcal), locale: store.resolvedLocale))",
                unit: "kcal/wk",
                accent: AppTheme.coralOrange
            )
        }
    }

    private func metricTile(title: String, value: String, unit: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.string(title, locale: store.resolvedLocale))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .nativeNumeric(.title3, weight: .bold)
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            Text(L10n.string(unit, locale: store.resolvedLocale))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(AppTheme.cardBackground(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
        )
    }

    private func dayBreakdownCard(selected: WorkoutProgram, adaptation: AdaptedProgramResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weekly Split Breakdown")
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(Array(selected.days.enumerated()), id: \.element.id) { idx, day in
                    HStack(spacing: 12) {
                        Text("\(day.dayNumber)")
                            .nativeNumeric(.footnote, weight: .bold)
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(selected.goal.accentColor)
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(day.localizedTitle(locale: store.resolvedLocale))
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                if adaptation.swappedDayIDs.contains(day.id) {
                                    Image(systemName: "checkmark.shield.fill")
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.tealCyan)
                                }
                            }
                            Text(day.localizedFocus(locale: store.resolvedLocale))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Text("~\(day.estimatedMinutes)m · \(L10n.format("%lld lifts", locale: store.resolvedLocale, day.mainPrescriptions.count))")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AppTheme.secondarySurface(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .padding(.vertical, 10)

                    if idx < selected.days.count - 1 {
                        Divider().padding(.leading, 40)
                    }
                }
            }
        }
        .fitTrackCard(padding: 16)
    }

    private func alternateProgramCard(_ program: WorkoutProgram, isOriginalTop: Bool) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                viewModel.selectProgram(program)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: program.iconName)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(program.goal.accentColor)
                    .frame(width: 38, height: 38)
                    .background(program.goal.accentColor.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(program.localizedTitle(locale: store.resolvedLocale))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if isOriginalTop {
                            Text("Top Pick")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(program.goal.accentColor)
                        }
                    }

                    Text("\(program.localizedScheduleBadge(locale: store.resolvedLocale)) · \(program.requiredEquipment.localizedTitle(locale: store.resolvedLocale))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text("Switch")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppTheme.adaptiveBlue(for: colorScheme).opacity(0.12))
                    .clipShape(Capsule())
            }
            .padding(14)
            .background(AppTheme.cardBackground(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
            )
        }
        .buttonStyle(.liquidGlassCard)
    }

    private func metaBadge(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(AppTheme.secondarySurface(for: colorScheme))
            .clipShape(Capsule())
    }
}

// MARK: - Returning User Sign In / Restore Backup Sheet

struct OnboardingRestoreSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var email: String = ""
    @State private var password: String = ""
    @State private var authBusy: Bool = false
    @State private var showFileImporter: Bool = false
    @State private var showPasteEditor: Bool = false
    @State private var pasteText: String = ""
    @State private var feedback: (isError: Bool, text: String)?

    var body: some View {
        NavigationStack {
            List {
                if let feedback {
                    Section {
                        HStack(spacing: 8) {
                            Image(systemName: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .foregroundStyle(feedback.isError ? .red : AppTheme.tealCyan)
                            Text(feedback.text)
                                .font(.caption.weight(.semibold))
                        }
                    }
                }

                Section {
                    if !store.isFirebaseConfigured {
                        Text("Cloud Sync is not configured in this build. You can restore from a JSON backup below.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let signedInEmail = store.cloudUserEmail {
                        HStack(spacing: 10) {
                            Image(systemName: "icloud.fill")
                                .foregroundStyle(AppTheme.tealCyan)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Signed in as \(signedInEmail)")
                                    .font(.subheadline.weight(.semibold))
                                Text("Syncing any existing cloud workouts automatically.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Button {
                            store.markOnboardingCompleted()
                            dismiss()
                        } label: {
                            Text("Continue into FitTrack")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(AppTheme.electricBlue)
                        }
                    } else {
                        TextField("Email address", text: $email)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        SecureField("Password (min 6 chars)", text: $password)

                        Button {
                            Task { await performSignIn() }
                        } label: {
                            HStack {
                                Spacer()
                                if authBusy {
                                    ProgressView()
                                } else {
                                    Text("Sign In & Sync")
                                        .fontWeight(.semibold)
                                }
                                Spacer()
                            }
                        }
                        .disabled(authBusy || email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.count < 6)
                    }
                } header: {
                    Text("Cloud Sync Account")
                }

                Section {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Import JSON File", systemImage: "square.and.arrow.down")
                    }

                    DisclosureGroup("Paste Backup JSON", isExpanded: $showPasteEditor) {
                        TextEditor(text: $pasteText)
                            .font(.system(.caption, design: .monospaced))
                            .frame(minHeight: 130)

                        Button("Restore Backup") {
                            restoreFromJSON(pasteText)
                        }
                        .fontWeight(.semibold)
                        .disabled(pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } header: {
                    Text("On-Device JSON Backup")
                } footer: {
                    Text("Restores your workouts, exercise library, weigh-ins, and measurements from a FitTrack backup.")
                }
            }
            .navigationTitle("Sign In / Restore Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Close") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
        }
    }

    private func performSignIn() async {
        authBusy = true
        defer { authBusy = false }
        do {
            try await store.signIn(email: email, password: password)
            password = ""
            feedback = (false, L10n.format("Signed in as %@. Cloud sync active.", locale: store.resolvedLocale, email.trimmingCharacters(in: .whitespacesAndNewlines)))
            if !store.needsOnboarding {
                dismiss()
            }
        } catch {
            feedback = (true, FirebaseSyncService.friendlyAuthError(error))
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let raw = try String(contentsOf: url, encoding: .utf8)
                restoreFromJSON(raw)
            } catch {
                feedback = (true, L10n.string("Failed to read selected JSON file.", locale: store.resolvedLocale))
            }
        case .failure(let err):
            feedback = (true, err.localizedDescription)
        }
    }

    private func restoreFromJSON(_ raw: String) {
        switch AppDataValidator.validateAndParse(raw) {
        case .success(let parsed):
            store.importAppData(parsed)
            store.markOnboardingCompleted()
            dismiss()
        case .failure(let err):
            feedback = (true, err.localizedDescription)
        }
    }
}
