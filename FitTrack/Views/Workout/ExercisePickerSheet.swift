import SwiftUI

public struct ExercisePickerSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchText = ""
    @State private var selectedFilter: MuscleGroup?
    @State private var selectedRoleFilter: ExerciseRole?
    @State private var jointSafeOnly = false
    @State private var showCreateCustom = false
    @State private var inspectingExercise: ExerciseDefinition?
    @Namespace private var pickerDetailNamespace

    public let title: String
    public let selectionActionTitle: String
    public let onSelect: (ExerciseDefinition) -> Void

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }

    public init(
        title: String = "Add Exercise",
        initialFilter: MuscleGroup? = nil,
        selectionActionTitle: String? = nil,
        onSelect: @escaping (ExerciseDefinition) -> Void
    ) {
        self.title = title
        self.selectionActionTitle = selectionActionTitle ?? (title == "Replace Exercise" ? "Replace Exercise" : "Add Exercise")
        _selectedFilter = State(initialValue: initialFilter)
        self.onSelect = onSelect
    }

    private var filteredExercises: [ExerciseDefinition] {
        store.appData.exercises.filter { ex in
            if jointSafeOnly && store.injuryProfile.isActive {
                if InjurySafetyEngine.assess(ex, against: store.injuryProfile).riskLevel == .avoid {
                    return false
                }
            }
            if let selectedRoleFilter {
                guard ex.resolvedRole == selectedRoleFilter else { return false }
            } else if let selectedFilter, ex.muscleGroup != selectedFilter {
                return false
            }
            return ExerciseLocalization.matchesSearch(ex, query: searchText)
        }
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if store.injuryProfile.isActive {
                            Button {
                                jointSafeOnly.toggle()
                            } label: {
                                Label(L10n.string("Joint-Safe", locale: store.resolvedLocale), systemImage: jointSafeOnly ? "checkmark.shield.fill" : "shield")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(jointSafeOnly ? .white : AppTheme.tealCyan)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(jointSafeOnly ? AppTheme.tealCyan : AppTheme.tealCyan.opacity(0.14))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        filterPill(title: L10n.string("All"), isSelected: selectedFilter == nil && selectedRoleFilter == nil) {
                            selectedFilter = nil
                            selectedRoleFilter = nil
                        }
                        filterPill(title: L10n.string("Warm-Up"), isSelected: selectedRoleFilter == .warmup) {
                            selectedFilter = nil
                            selectedRoleFilter = .warmup
                        }
                        filterPill(title: L10n.string("Stretching"), isSelected: selectedRoleFilter == .stretch) {
                            selectedFilter = nil
                            selectedRoleFilter = .stretch
                        }
                        ForEach(MuscleGroup.allFilterGroups) { group in
                            filterPill(title: group.localizedName, isSelected: selectedRoleFilter == nil && selectedFilter == group) {
                                selectedRoleFilter = nil
                                selectedFilter = group
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                Divider()

                if filteredExercises.isEmpty {
                    ContentUnavailableView(
                        "No matching exercises",
                        systemImage: "magnifyingglass",
                        description: Text("Try a different search or create a custom exercise below.")
                    )
                } else {
                    List(filteredExercises) { ex in
                        let prev = AnalyticsEngine.getLastExerciseSets(workouts: store.appData.workouts, exerciseId: ex.id)
                        HStack(spacing: 4) {
                            Button {
                                onSelect(ex)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(ExerciseLocalization.localizedName(for: ex))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(2)
                                        if ex.isUnilateral == true {
                                            Text("×2 vol")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(AppTheme.electricBlue.opacity(0.12))
                                                .clipShape(Capsule())
                                        }
                                        if store.injuryProfile.isActive {
                                            let assessment = InjurySafetyEngine.assess(ex, against: store.injuryProfile)
                                            if assessment.riskLevel != .safe {
                                                let badgeColor: Color = assessment.riskLevel == .avoid ? Color(hex: 0xEF4444) : Color(hex: 0xF59E0B)
                                                Text(assessment.riskLevel == .avoid ? L10n.string("Avoid", locale: store.resolvedLocale) : L10n.string("Caution", locale: store.resolvedLocale))
                                                    .font(.caption2.weight(.bold))
                                                    .foregroundStyle(badgeColor)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(badgeColor.opacity(0.14))
                                                    .clipShape(Capsule())
                                            }
                                        }
                                    }
                                    HStack(spacing: 5) {
                                        Text("\(ex.muscleGroup.localizedName) · \(ExerciseLocalization.localizedEquipment(ex.equipment))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                        Text("·")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                        Text(lastTag(for: ex, prev: prev))
                                            .nativeNumeric(.caption, weight: .semibold)
                                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                            .lineLimit(1)
                                    }
                                    if store.injuryProfile.isActive {
                                        let assessment = InjurySafetyEngine.assess(ex, against: store.injuryProfile)
                                        if let reason = assessment.localizedReason(locale: store.resolvedLocale) {
                                            Text(reason)
                                                .font(.caption2)
                                                .foregroundStyle(assessment.riskLevel == .avoid ? Color(hex: 0xEF4444) : Color(hex: 0xF59E0B))
                                                .lineLimit(1)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                inspectingExercise = ex
                            } label: {
                                Image(systemName: "info.circle")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme).opacity(0.85))
                                    .frame(width: 30, height: 30)
                                    .background(AppTheme.electricBlue.opacity(colorScheme == .dark ? 0.14 : 0.08))
                                    .clipShape(Circle())
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .matchedZoomSourceIfAvailable(id: ex.id, in: pickerDetailNamespace)
                            .accessibilityLabel(L10n.format("Info for %@", ExerciseLocalization.localizedName(for: ex)))
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 8))
                    }
                    .listStyle(.plain)
                    .softTopAndBottomScrollEdgeEffect()
                }
            }
            .modifier(
                ExercisePickerBottomCTA(onTapCreateCustom: {
                    showCreateCustom = true
                })
            )
            .searchable(text: $searchText, prompt: "Search exercises...")
            .navigationTitle(L10n.string(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Close") { dismiss() }
                }
            }
            .sensoryFeedback(.selection, trigger: inspectingExercise?.id)
            .sheet(item: $inspectingExercise) { ex in
                ExerciseDetailSheet(
                    exercise: ex,
                    primaryActionTitle: selectionActionTitle,
                    onPrimaryAction: {
                        onSelect(ex)
                        dismiss()
                    }
                )
                .zoomSheetTransitionIfAvailable(sourceID: ex.id, in: pickerDetailNamespace)
            }
            .sheet(isPresented: $showCreateCustom) {
                CustomExerciseSheet { created in
                    store.createExercise(created)
                    onSelect(created)
                    dismiss()
                }
            }
        }
    }

    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? AppTheme.electricBlue : AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func lastTag(for ex: ExerciseDefinition, prev: [WorkoutSet]) -> String {
        guard let first = prev.first else { return L10n.string("New") }
        switch ex.kind {
        case .cardio:
            return L10n.format("Last: %@", UnitConverter.formatDistanceWithUnit(first.distanceKm ?? 0, unit: dUnit))
        case .reps:
            return L10n.format("Last: %lld reps", first.reps)
        case .strength:
            return L10n.format("Last: %@ %@ × %lld", UnitConverter.formatWeightValue(first.weightKg, unit: wUnit), wUnit.rawValue, first.reps)
        }
    }
}

private struct ExercisePickerBottomCTA: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let onTapCreateCustom: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.safeAreaBar(edge: .bottom, spacing: 0) {
                Button(action: onTapCreateCustom) {
                    Label("Create Custom Exercise", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                }
                .buttonStyle(.glassProminent)
                .tint(AppTheme.electricBlue)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        } else {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    Button(action: onTapCreateCustom) {
                        Label("Create Custom Exercise", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(AppTheme.secondarySurface(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .padding(16)
                    .buttonStyle(.plain)
                }
                .background(.ultraThinMaterial)
            }
        }
    }
}
