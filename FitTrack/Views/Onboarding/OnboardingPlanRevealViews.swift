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
        "Analyzing your schedule & equipment",
        "Calculating your daily BMR & TDEE",
        "Matching your ideal workout split",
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
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 8) {
                Text("Building your plan...")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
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

    @Bindable var viewModel: OnboardingViewModel
    let isRetake: Bool
    let previewNamespace: Namespace.ID
    let onPreviewProgram: (WorkoutProgram) -> Void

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

        VStack(alignment: .leading, spacing: 20) {
            OnboardingStepHeader(
                title: "Your Personalized Plan",
                subtitle: "Matched to your schedule, equipment, and goal—ready to start right away."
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

            heroProgramCard(selected: selected, result: result, isTopPick: isTopPick)

            baselineMetricsStrip(result: result, selected: selected)

            dayBreakdownCard(selected: selected)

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
    }

    private func heroProgramCard(
        selected: WorkoutProgram,
        result: RecommendationResult,
        isTopPick: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: selected.iconName)
                    .font(.system(size: 20, weight: .bold))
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

                        Text(selected.requiredEquipment.localizedTitle(locale: store.resolvedLocale))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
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
                metaBadge(icon: "chart.bar.fill", text: selected.level.localizedTitle(locale: store.resolvedLocale))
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
        .padding(18)
        .liquidGlassRoundedRect(cornerRadius: 24, interactive: false)
    }

    private func baselineMetricsStrip(result: RecommendationResult, selected: WorkoutProgram) -> some View {
        HStack(spacing: 10) {
            metricTile(
                title: "Est. BMR",
                value: UnitConverter.formatInteger(result.estimatedBMR, locale: store.resolvedLocale),
                unit: "kcal/day",
                accent: AppTheme.electricBlue
            )
            metricTile(
                title: "Est. TDEE",
                value: UnitConverter.formatInteger(result.estimatedTDEE, locale: store.resolvedLocale),
                unit: "kcal/day",
                accent: AppTheme.coralOrange
            )
            metricTile(
                title: "Weekly Goal",
                value: "\(selected.daysPerWeek)",
                unit: "workouts",
                accent: AppTheme.tealCyan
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
                .roundedNumeric(size: 20, weight: .bold)
                .foregroundStyle(accent)
                .lineLimit(1)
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

    private func dayBreakdownCard(selected: WorkoutProgram) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weekly Split Breakdown")
                .font(.subheadline.weight(.bold))

            VStack(spacing: 0) {
                ForEach(Array(selected.days.enumerated()), id: \.element.id) { idx, day in
                    HStack(spacing: 12) {
                        Text("\(day.dayNumber)")
                            .roundedNumeric(size: 13, weight: .bold)
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(selected.goal.accentColor)
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text(day.localizedTitle(locale: store.resolvedLocale))
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(day.localizedFocus(locale: store.resolvedLocale))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Text(L10n.format("%lld ex", locale: store.resolvedLocale, day.prescriptions.count))
                            .font(.caption2.weight(.bold))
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
                    .font(.system(size: 16, weight: .semibold))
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
