import SwiftUI

// MARK: - Step 1: Welcome + Quick Setup

struct OnboardingWelcomeStepView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @Bindable var viewModel: OnboardingViewModel

    private var selectedLanguage: Binding<AppLanguage> {
        Binding(
            get: {
                if viewModel.language == .vietnamese { return .vietnamese }
                if viewModel.language == .english { return .english }
                return AppLocalization.effectiveLanguageCode(for: viewModel.language) == "vi" ? .vietnamese : .english
            },
            set: { next in
                viewModel.language = next
                store.appLanguage = next
            }
        )
    }

    private var selectedUnitSystem: Binding<OnboardingUnitSystem> {
        Binding(
            get: { viewModel.unitSystem },
            set: { next in
                viewModel.unitSystem = next
                store.updateUnitPreferences(next.unitPreferences)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [AppTheme.electricBlue, AppTheme.tealCyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 84, height: 84)
                        .shadow(color: AppTheme.electricBlue.opacity(0.32), radius: 18, x: 0, y: 8)

                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .padding(.top, 8)

                VStack(spacing: 8) {
                    Text("Welcome to FitTrack")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)

                    Text("Get a science-backed workout split and daily calorie baseline tailored to your body, equipment, and schedule.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Language", systemImage: "globe")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Picker("Language", selection: selectedLanguage) {
                        Text("English").tag(AppLanguage.english)
                        Text("Tiếng Việt").tag(AppLanguage.vietnamese)
                    }
                    .pickerStyle(.segmented)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("Units", systemImage: "scalemass.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Picker("Units", selection: selectedUnitSystem) {
                        ForEach(OnboardingUnitSystem.allCases) { sys in
                            Text(sys.localizedTitle(locale: store.resolvedLocale)).tag(sys)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .fitTrackCard(padding: 18)

            VStack(alignment: .leading, spacing: 10) {
                featureRow(
                    icon: "sparkles",
                    color: AppTheme.electricBlue,
                    title: "Smart Program Matching",
                    subtitle: "Gym, home dumbbells, or bodyweight calisthenics"
                )
                featureRow(
                    icon: "flame.fill",
                    color: AppTheme.coralOrange,
                    title: "Adaptive Calorie Baseline",
                    subtitle: "Mifflin-St Jeor BMR & TDEE synced with Apple Health"
                )
                featureRow(
                    icon: "lock.shield.fill",
                    color: AppTheme.tealCyan,
                    title: "Offline-First & Private",
                    subtitle: "Works instantly on-device with optional Cloud Sync"
                )
            }
            .padding(18)
            .background(AppTheme.cardBackground(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
            )
        }
    }

    private func featureRow(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.callout.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.14))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string(title, locale: store.resolvedLocale))
                    .font(.subheadline.weight(.semibold))
                Text(L10n.string(subtitle, locale: store.resolvedLocale))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Step 2: Gender / Training Profile

struct OnboardingGenderStepView: View {
    @Environment(DataStore.self) private var store
    @Bindable var viewModel: OnboardingViewModel

    private let options: [BiologicalSexOption] = [.male, .female, .other, .notSpecified]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            OnboardingStepHeader(
                title: "Your Training Profile",
                subtitle: "Helps tune starting calorie targets, suggested goals, and default metrics. Every program stays open to you."
            )

            VStack(spacing: 12) {
                ForEach(options) { option in
                    let isSelected = viewModel.gender == option
                    OnboardingSelectableCard(
                        icon: OnboardingPresentationHelper.genderIconName(for: option),
                        accent: AppTheme.electricBlue,
                        title: OnboardingPresentationHelper.genderOptionTitle(for: option, locale: store.resolvedLocale),
                        subtitle: OnboardingPresentationHelper.genderOptionSubtitle(for: option, locale: store.resolvedLocale),
                        isSelected: isSelected
                    ) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                            viewModel.selectGender(option)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Step 3: Primary Goal & Focus Zones

struct OnboardingGoalAndFocusStepView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var viewModel: OnboardingViewModel

    var body: some View {
        let orderedGoals = OnboardingPresentationHelper.orderedGoals(for: viewModel.gender)
        let focusMuscles = OnboardingPresentationHelper.orderedFocusMuscles(for: viewModel.gender)

        VStack(alignment: .leading, spacing: 22) {
            OnboardingStepHeader(
                title: "What's your main goal?",
                subtitle: "Choose the outcome you want to prioritize over the next 6–8 weeks."
            )

            VStack(spacing: 12) {
                ForEach(orderedGoals) { goal in
                    OnboardingSelectableCard(
                        icon: goal.iconName,
                        accent: goal.accentColor,
                        title: goal.localizedTitle(locale: store.resolvedLocale),
                        subtitle: OnboardingPresentationHelper.goalSubtitle(
                            for: goal,
                            gender: viewModel.gender,
                            locale: store.resolvedLocale
                        ),
                        isSelected: viewModel.primaryGoal == goal
                    ) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                            viewModel.selectGoal(goal)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Focus Areas (Optional)")
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    if !viewModel.selectedFocusMuscles.isEmpty {
                        Button("Clear") {
                            viewModel.selectedFocusMuscles.removeAll()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    }
                }

                Text("Pick any muscles you want emphasized in your plan recommendation.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 108), spacing: 8)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(focusMuscles) { muscle in
                        focusMuscleChip(muscle)
                    }
                }
            }
        }
    }

    private func focusMuscleChip(_ muscle: MuscleGroup) -> some View {
        let selected = viewModel.selectedFocusMuscles.contains(muscle)
        return Button {
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                viewModel.toggleFocusMuscle(muscle)
            }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(selected ? Color.white : AppTheme.muscleColor(for: muscle))
                    .frame(width: 7, height: 7)
                Text(muscle.localizedName(locale: store.resolvedLocale))
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? .white : .primary)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                selected
                    ? AnyShapeStyle(AppTheme.electricBlue)
                    : AnyShapeStyle(AppTheme.secondarySurface(for: colorScheme))
            )
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(
                        selected ? AppTheme.electricBlue : AppTheme.cardBorder(for: colorScheme),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.liquidGlassPill)
    }
}

// MARK: - Step 4: Experience, Weekly Schedule & Equipment

struct OnboardingTrainingProfileStepView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var viewModel: OnboardingViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            OnboardingStepHeader(
                title: "Experience & Setup",
                subtitle: "We'll match volume, weekly split, and exercise selection to what you actually have access to."
            )

            // Experience Level
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Experience Level")
                VStack(spacing: 10) {
                    ForEach(OnboardingExperienceTier.allCases) { tier in
                        OnboardingSelectableCard(
                            icon: tier.iconName,
                            accent: AppTheme.tealCyan,
                            title: tier.localizedTitle(locale: store.resolvedLocale),
                            subtitle: tier.localizedSubtitle(locale: store.resolvedLocale),
                            isSelected: viewModel.experienceTier == tier
                        ) {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                viewModel.selectExperienceTier(tier)
                            }
                        }
                    }
                }
            }

            // Weekly Schedule & Session Length
            VStack(alignment: .leading, spacing: 14) {
                sectionTitle("Weekly Schedule")

                HStack(spacing: 8) {
                    ForEach(OnboardingScheduleOption.allCases) { option in
                        pillChoiceButton(
                            title: option.localizedTitle(locale: store.resolvedLocale),
                            isSelected: viewModel.scheduleOption == option,
                            accent: AppTheme.electricBlue
                        ) {
                            UISelectionFeedbackGenerator().selectionChanged()
                            viewModel.scheduleOption = option
                        }
                    }
                }

                sectionTitle("Session Length")
                    .padding(.top, 4)

                HStack(spacing: 6) {
                    ForEach(OnboardingDurationOption.allCases) { option in
                        pillChoiceButton(
                            title: option.shortPillLabel(locale: store.resolvedLocale),
                            isSelected: viewModel.durationOption == option,
                            accent: AppTheme.electricBlue
                        ) {
                            viewModel.durationOption = option
                        }
                    }
                }
                .sensoryFeedback(.selection, trigger: viewModel.durationOption)

                Text("\(viewModel.durationOption.localizedTitle(locale: store.resolvedLocale)) · \(viewModel.durationOption.localizedSummary(includeMobility: viewModel.includeWarmupAndCooldown, locale: store.resolvedLocale))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())

                Toggle(isOn: $viewModel.includeWarmupAndCooldown) {
                    HStack(spacing: 12) {
                        Image(systemName: "figure.flexibility")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(AppTheme.tealCyan)
                            .frame(width: 34, height: 34)
                            .background(AppTheme.tealCyan.opacity(0.14))
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.string("Include Warm-Up & Cool-Down", locale: store.resolvedLocale))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(L10n.string("Adds muscle-matched dynamic drills at the start and stretches at the end", locale: store.resolvedLocale))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .tint(AppTheme.tealCyan)
                .padding(14)
                .background(AppTheme.cardBackground(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
                )
                .sensoryFeedback(.selection, trigger: viewModel.includeWarmupAndCooldown)
            }

            // Equipment Access
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Equipment Access")
                VStack(spacing: 10) {
                    ForEach(TrainingEnvironment.allCases) { env in
                        OnboardingSelectableCard(
                            icon: env.iconName,
                            accent: AppTheme.coralOrange,
                            title: env.localizedTitle(locale: store.resolvedLocale),
                            subtitle: env.localizedSubtitle(locale: store.resolvedLocale),
                            isSelected: viewModel.equipment == env
                        ) {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                viewModel.equipment = env
                            }
                        }
                    }
                }
            }
        }
    }

    private func sectionTitle(_ key: String) -> some View {
        Text(L10n.string(key, locale: store.resolvedLocale))
            .font(.headline)
            .foregroundStyle(.primary)
    }

    private func pillChoiceButton(
        title: String,
        isSelected: Bool,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? .white : .primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    isSelected
                        ? AnyShapeStyle(accent)
                        : AnyShapeStyle(AppTheme.secondarySurface(for: colorScheme))
                )
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(
                            isSelected ? accent : AppTheme.cardBorder(for: colorScheme),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.liquidGlassPill)
    }
}

// MARK: - Step 4: Injuries & Joint Sensitivity (Optional)

struct OnboardingInjuriesStepView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var viewModel: OnboardingViewModel

    var body: some View {
        let noInjuriesSelected = viewModel.selectedInjuryAreas.isEmpty

        VStack(alignment: .leading, spacing: 20) {
            OnboardingStepHeader(
                title: "Any Injuries or Sensitive Areas?",
                subtitle: "We'll automatically swap aggravating moves or lighten loads while you recover."
            )

            // Default "No injuries" card
            OnboardingSelectableCard(
                icon: "checkmark.shield.fill",
                accent: AppTheme.tealCyan,
                title: L10n.string("No injuries — all clear", locale: store.resolvedLocale),
                subtitle: L10n.string("Keep full exercise variety with zero restrictions", locale: store.resolvedLocale),
                isSelected: noInjuriesSelected
            ) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    viewModel.clearInjuries()
                }
            }

            // 7 expandable anatomical cards
            VStack(spacing: 10) {
                ForEach(InjuryArea.allCases) { area in
                    injuryAreaCard(area)
                }
            }

            // Sensitivity toggle & recovery timeline when any injury is active
            if !noInjuriesSelected {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("How should we adapt your workouts?")
                            .font(.subheadline.weight(.bold))

                        Picker("Sensitivity Mode", selection: $viewModel.injurySensitivityMode) {
                            ForEach(InjurySensitivityMode.allCases) { mode in
                                Text(mode.localizedTitle(locale: store.resolvedLocale)).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(viewModel.injurySensitivityMode.localizedDescription(locale: store.resolvedLocale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Estimated recovery timeline")
                            .font(.subheadline.weight(.bold))

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 130), spacing: 8)],
                            alignment: .leading,
                            spacing: 8
                        ) {
                            ForEach(InjuryRecoveryTimeline.allCases) { timeline in
                                let isSelected = viewModel.injuryRecoveryTimeline == timeline
                                Button {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    viewModel.injuryRecoveryTimeline = timeline
                                } label: {
                                    Text(timeline.localizedTitle(locale: store.resolvedLocale))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(isSelected ? .white : .primary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .padding(.horizontal, 10)
                                        .background(
                                            isSelected
                                                ? AnyShapeStyle(AppTheme.electricBlue)
                                                : AnyShapeStyle(AppTheme.secondarySurface(for: colorScheme))
                                        )
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.liquidGlassPill)
                            }
                        }

                        Text("We'll use this timeline to keep your plan safe during recovery and check in when you're ready to return.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .liquidGlassRoundedRect(cornerRadius: 22, interactive: false)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func injuryAreaCard(_ area: InjuryArea) -> some View {
        let isSelected = viewModel.selectedInjuryAreas.contains(area)

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    viewModel.toggleInjuryArea(area)
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: area.iconName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : area.accentColor)
                        .frame(width: 38, height: 38)
                        .background(isSelected ? area.accentColor : area.accentColor.opacity(0.14))
                        .clipShape(Circle())

                    Text(area.localizedTitle(locale: store.resolvedLocale))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)

                    Spacer()

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? area.accentColor : Color.secondary.opacity(0.35))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isSelected {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 125), spacing: 6)],
                    alignment: .leading,
                    spacing: 6
                ) {
                    ForEach(area.conditionKeys, id: \.self) { condKey in
                        let condSelected = viewModel.selectedInjuryConditions.contains(condKey)
                        Button {
                            UISelectionFeedbackGenerator().selectionChanged()
                            viewModel.toggleInjuryCondition(condKey)
                        } label: {
                            Text(L10n.string(condKey, locale: store.resolvedLocale))
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                                .foregroundStyle(condSelected ? .white : .primary)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(condSelected ? area.accentColor : AppTheme.secondarySurface(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.liquidGlassPill)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .background(
            isSelected
                ? area.accentColor.opacity(colorScheme == .dark ? 0.14 : 0.08)
                : AppTheme.cardBackground(for: colorScheme)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    isSelected ? area.accentColor : AppTheme.cardBorder(for: colorScheme),
                    lineWidth: isSelected ? 1.5 : 1
                )
        )
    }
}

// MARK: - Step 5: Apple Health Quick-Fill + Biometrics

struct OnboardingBiometricsStepView: View {
    private enum ActiveBiometricWheel: Hashable {
        case age
        case height
        case currentWeight
        case targetWeight
    }

    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var viewModel: OnboardingViewModel

    @State private var expandedWheel: ActiveBiometricWheel?

    private var isImperial: Bool {
        viewModel.unitSystem == .imperial
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            OnboardingStepHeader(
                title: "Body Metrics & Baseline",
                subtitle: "Used by FitTrack's Mifflin-St Jeor CalorieEngine to estimate your daily BMR & TDEE."
            )

            if store.healthKit.isHealthDataAvailable {
                appleHealthCard
            }

            VStack(spacing: 0) {
                ageOrDobRow
                Divider().padding(.leading, 16)
                heightRow
                Divider().padding(.leading, 16)
                currentWeightRow
                Divider().padding(.leading, 16)
                targetWeightRow
                Divider().padding(.leading, 16)
                activityLevelRow
            }
            .background(AppTheme.cardBackground(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
            )

            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Estimates stay private on-device and can be edited anytime in Profile.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        }
    }

    private var appleHealthCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "heart.fill")
                    .font(.headline)
                    .foregroundStyle(AppTheme.coralOrange)
                    .frame(width: 40, height: 40)
                    .background(AppTheme.coralOrange.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Sync Apple Health")
                        .font(.headline)
                    Text(healthSyncSubtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if viewModel.healthSyncState == .syncing {
                    ProgressView()
                } else if viewModel.healthSyncState == .synced {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(AppTheme.tealCyan)
                } else {
                    Button {
                        Task { await viewModel.syncAppleHealth(using: store) }
                    } label: {
                        Text("Sync")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(AppTheme.coralOrange)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.liquidGlassPill)
                }
            }
        }
        .fitTrackCard(padding: 16)
    }

    private var healthSyncSubtitle: String {
        switch viewModel.healthSyncState {
        case .idle:
            return L10n.string("Pre-fill age, height, and weight without changing your Step 2 profile", locale: store.resolvedLocale)
        case .syncing:
            return L10n.string("Syncing Apple Health...", locale: store.resolvedLocale)
        case .synced:
            return L10n.string("Pre-filled available metrics from Apple Health", locale: store.resolvedLocale)
        case .needsPermission:
            return L10n.string("Grant Health access in iOS Settings > Health > FitTrack", locale: store.resolvedLocale)
        case .missingEntitlement:
            return L10n.string("Apple Health capability is unavailable in this build", locale: store.resolvedLocale)
        case .unavailable:
            return L10n.string("Apple Health is not available on this device", locale: store.resolvedLocale)
        case .failed(let message):
            return message
        }
    }

    private var ageOrDobRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Use Date of Birth")
                    .font(.body)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { viewModel.useDateOfBirth },
                    set: { next in
                        viewModel.useDateOfBirth = next
                        viewModel.didEditBiometrics = true
                        viewModel.skippedBiometrics = false
                        if next {
                            expandedWheel = nil
                        }
                    }
                ))
                .labelsHidden()
            }

            if viewModel.useDateOfBirth {
                DatePicker(
                    "Date of Birth",
                    selection: Binding(
                        get: { viewModel.dateOfBirth },
                        set: { next in
                            viewModel.dateOfBirth = next
                            viewModel.didEditBiometrics = true
                            viewModel.skippedBiometrics = false
                            let years = Calendar(identifier: .gregorian).dateComponents([.year], from: next, to: Date()).year ?? viewModel.ageYears
                            viewModel.ageYears = max(14, min(90, years))
                        }
                    ),
                    in: ...Date(),
                    displayedComponents: .date
                )
                .font(.subheadline)
            } else {
                HStack(spacing: 12) {
                    Button {
                        toggleWheel(.age)
                    } label: {
                        HStack {
                            Text("Age")
                                .font(.body)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(L10n.format("%lld yrs", locale: store.resolvedLocale, viewModel.ageYears))
                                .nativeNumeric(.body, weight: .semibold)
                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Stepper(
                        "",
                        value: Binding(
                            get: { viewModel.ageYears },
                            set: { next in
                                viewModel.ageYears = next
                                viewModel.didEditBiometrics = true
                                viewModel.skippedBiometrics = false
                            }
                        ),
                        in: 14...90
                    )
                    .labelsHidden()
                }

                if expandedWheel == .age {
                    Picker("Age", selection: Binding(
                        get: { viewModel.ageYears },
                        set: { next in
                            viewModel.ageYears = next
                            viewModel.didEditBiometrics = true
                            viewModel.skippedBiometrics = false
                        }
                    )) {
                        ForEach(14...90, id: \.self) { yrs in
                            Text(L10n.format("%lld yrs", locale: store.resolvedLocale, yrs)).tag(yrs)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 120)
                }
            }
        }
        .padding(16)
    }

    private var heightRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button {
                    toggleWheel(.height)
                } label: {
                    HStack {
                        Text("Height")
                            .font(.body)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(UnitConverter.formatHeight(viewModel.heightCm, unit: isImperial ? .in : .cm))
                            .nativeNumeric(.body, weight: .semibold)
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Stepper(
                    "",
                    value: Binding(
                        get: { Int(viewModel.heightCm.rounded()) },
                        set: { next in
                            viewModel.heightCm = Double(next)
                            viewModel.didEditBiometrics = true
                            viewModel.skippedBiometrics = false
                        }
                    ),
                    in: 120...230
                )
                .labelsHidden()
            }

            if expandedWheel == .height {
                if isImperial {
                    let currentFI = UnitConverter.heightToFeetInches(viewModel.heightCm)
                    HStack(spacing: 0) {
                        Picker("Feet", selection: Binding(
                            get: { max(4, min(7, currentFI.feet)) },
                            set: { newFt in
                                viewModel.heightCm = UnitConverter.feetInchesToCm(feet: newFt, inches: currentFI.inches)
                                viewModel.didEditBiometrics = true
                                viewModel.skippedBiometrics = false
                            }
                        )) {
                            ForEach(4...7, id: \.self) { ft in
                                Text("\(ft) ft").tag(ft)
                            }
                        }
                        .pickerStyle(.wheel)

                        Picker("Inches", selection: Binding(
                            get: { max(0, min(11, currentFI.inches)) },
                            set: { newIn in
                                viewModel.heightCm = UnitConverter.feetInchesToCm(feet: currentFI.feet, inches: newIn)
                                viewModel.didEditBiometrics = true
                                viewModel.skippedBiometrics = false
                            }
                        )) {
                            ForEach(0...11, id: \.self) { inch in
                                Text("\(inch) in").tag(inch)
                            }
                        }
                        .pickerStyle(.wheel)
                    }
                    .frame(height: 120)
                } else {
                    Picker("Height", selection: Binding(
                        get: { max(120, min(230, Int(viewModel.heightCm.rounded()))) },
                        set: { newCm in
                            viewModel.heightCm = Double(newCm)
                            viewModel.didEditBiometrics = true
                            viewModel.skippedBiometrics = false
                        }
                    )) {
                        ForEach(120...230, id: \.self) { cm in
                            Text("\(cm) cm").tag(cm)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 120)
                }
            }
        }
        .padding(16)
    }

    private var currentWeightRow: some View {
        weightRow(
            title: "Current Weight",
            wheel: .currentWeight,
            weightKg: Binding(
                get: { viewModel.currentWeightKg },
                set: { next in
                    viewModel.currentWeightKg = next
                    viewModel.didEditBiometrics = true
                    viewModel.skippedBiometrics = false
                }
            )
        )
    }

    private var targetWeightRow: some View {
        weightRow(
            title: "Target Weight",
            wheel: .targetWeight,
            weightKg: Binding(
                get: { viewModel.targetWeightKg },
                set: { next in
                    viewModel.targetWeightKg = next
                    viewModel.didEditBiometrics = true
                    viewModel.skippedBiometrics = false
                }
            )
        )
    }

    private func weightRow(
        title: String,
        wheel: ActiveBiometricWheel,
        weightKg: Binding<Double>
    ) -> some View {
        let unit: WeightUnit = isImperial ? .lbs : .kg
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button {
                    toggleWheel(wheel)
                } label: {
                    HStack {
                        Text(L10n.string(title, locale: store.resolvedLocale))
                            .font(.body)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(UnitConverter.formatWeightWithUnit(weightKg.wrappedValue, unit: unit))
                            .nativeNumeric(.body, weight: .semibold)
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isImperial {
                    Stepper(
                        "",
                        value: Binding(
                            get: { max(70, min(450, Int(UnitConverter.displayWeight(weightKg.wrappedValue, unit: .lbs).rounded()))) },
                            set: { lbs in
                                weightKg.wrappedValue = UnitConverter.canonicalWeight(Double(lbs), unit: .lbs)
                            }
                        ),
                        in: 70...450
                    )
                    .labelsHidden()
                } else {
                    Stepper(
                        "",
                        value: Binding(
                            get: { max(60, min(400, Int((weightKg.wrappedValue * 2.0).rounded()))) },
                            set: { halfKg in
                                weightKg.wrappedValue = Double(halfKg) / 2.0
                            }
                        ),
                        in: 60...400
                    )
                    .labelsHidden()
                }
            }

            if expandedWheel == wheel {
                if isImperial {
                    Picker(title, selection: Binding(
                        get: { max(70, min(450, Int(UnitConverter.displayWeight(weightKg.wrappedValue, unit: .lbs).rounded()))) },
                        set: { lbs in
                            weightKg.wrappedValue = UnitConverter.canonicalWeight(Double(lbs), unit: .lbs)
                        }
                    )) {
                        ForEach(70...450, id: \.self) { lbs in
                            Text("\(lbs) lbs").tag(lbs)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 120)
                } else {
                    Picker(title, selection: Binding(
                        get: { max(60, min(400, Int((weightKg.wrappedValue * 2.0).rounded()))) },
                        set: { halfKg in
                            weightKg.wrappedValue = Double(halfKg) / 2.0
                        }
                    )) {
                        ForEach(60...400, id: \.self) { halfKg in
                            Text("\(UnitConverter.formatNumber(Double(halfKg) / 2.0)) kg").tag(halfKg)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 120)
                }
            }
        }
        .padding(16)
    }

    private var activityLevelRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Activity Level")
                    .font(.body)
                Spacer()
                Picker("Activity Level", selection: Binding(
                    get: { viewModel.activityLevel },
                    set: { next in
                        viewModel.activityLevel = next
                        viewModel.skippedBiometrics = false
                    }
                )) {
                    ForEach(ActivityLevel.allCases) { level in
                        Text(level.displayName).tag(level)
                    }
                }
                .pickerStyle(.menu)
            }

            Text(viewModel.activityLevel.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
    }

    private func toggleWheel(_ wheel: ActiveBiometricWheel) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
            expandedWheel = (expandedWheel == wheel) ? nil : wheel
        }
    }
}

// MARK: - Shared Step Components

struct OnboardingStepHeader: View {
    @Environment(DataStore.self) private var store

    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.string(title, locale: store.resolvedLocale))
                .font(.title.bold())
            Text(L10n.string(subtitle, locale: store.resolvedLocale))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

struct OnboardingSelectableCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let icon: String
    let accent: Color
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isSelected ? .white : accent)
                    .frame(width: 42, height: 42)
                    .background(isSelected ? accent : accent.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)

                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? accent : Color.secondary.opacity(0.45))
            }
            .padding(15)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        isSelected
                            ? accent.opacity(colorScheme == .dark ? 0.16 : 0.08)
                            : AppTheme.cardBackground(for: colorScheme)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        isSelected ? accent.opacity(0.85) : AppTheme.cardBorder(for: colorScheme),
                        lineWidth: isSelected ? 1.8 : 1
                    )
            )
        }
        .buttonStyle(.liquidGlassCard)
    }
}
