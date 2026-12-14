import SwiftUI

public struct InjuryRecoverySheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    @State private var selectedAreas: Set<InjuryArea> = []
    @State private var selectedConditions: Set<String> = []
    @State private var sensitivityMode: InjurySensitivityMode = .avoidAggravating
    @State private var timeline: InjuryRecoveryTimeline = .threeToFourWeeks
    @State private var didBootstrap = false

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 18) {
                    if store.injuryProfile.isActive {
                        Button {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            store.markInjuryHealed()
                            dismiss()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.title3)
                                    .foregroundStyle(.white)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("I'm Healed — Restore Full Plan")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                    Text("Removes all injury restrictions and restores your original exercises.")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.88))
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                            }
                            .padding(14)
                            .background(AppTheme.tealCyan)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.liquidGlassCard)
                    }

                    Text("Select any areas currently sensitive or recovering. FitTrack will adapt your active plan automatically.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    // No injuries option
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            selectedAreas.removeAll()
                            selectedConditions.removeAll()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.shield.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(selectedAreas.isEmpty ? .white : AppTheme.tealCyan)
                                .frame(width: 36, height: 36)
                                .background(selectedAreas.isEmpty ? AppTheme.tealCyan : AppTheme.tealCyan.opacity(0.14))
                                .clipShape(Circle())

                            Text("No injuries — all clear")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)

                            Spacer()

                            Image(systemName: selectedAreas.isEmpty ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(selectedAreas.isEmpty ? AppTheme.tealCyan : Color.secondary.opacity(0.35))
                        }
                        .padding(14)
                        .background(
                            selectedAreas.isEmpty
                                ? AppTheme.tealCyan.opacity(colorScheme == .dark ? 0.16 : 0.08)
                                : AppTheme.cardBackground(for: colorScheme)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(
                                    selectedAreas.isEmpty ? AppTheme.tealCyan : AppTheme.cardBorder(for: colorScheme),
                                    lineWidth: selectedAreas.isEmpty ? 1.5 : 1
                                )
                        )
                    }
                    .buttonStyle(.plain)

                    VStack(spacing: 10) {
                        ForEach(InjuryArea.allCases) { area in
                            areaCard(area)
                        }
                    }

                    if !selectedAreas.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("How should we adapt your workouts?")
                                    .font(.subheadline.weight(.bold))

                                Picker("Sensitivity Mode", selection: $sensitivityMode) {
                                    ForEach(InjurySensitivityMode.allCases) { mode in
                                        Text(mode.localizedTitle(locale: store.resolvedLocale)).tag(mode)
                                    }
                                }
                                .pickerStyle(.segmented)

                                Text(sensitivityMode.localizedDescription(locale: store.resolvedLocale))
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
                                    ForEach(InjuryRecoveryTimeline.allCases) { option in
                                        let isSelected = timeline == option
                                        Button {
                                            UISelectionFeedbackGenerator().selectionChanged()
                                            timeline = option
                                        } label: {
                                            Text(option.localizedTitle(locale: store.resolvedLocale))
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
                            }
                        }
                        .padding(16)
                        .liquidGlassRoundedRect(cornerRadius: 22, interactive: false)
                    }
                }
                .responsivePageContainer(layout, topPadding: 12, bottomPadding: 24)
            }
            .softTopAndBottomScrollEdgeEffect()
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Injuries & Recovery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ModalConfirmButton("Save") {
                        saveChanges()
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !didBootstrap else { return }
                didBootstrap = true
                let current = store.injuryProfile
                selectedAreas = Set(current.activeAreas)
                selectedConditions = Set(current.selectedConditions)
                sensitivityMode = current.sensitivityMode
                timeline = current.timeline
            }
        }
    }

    private func areaCard(_ area: InjuryArea) -> some View {
        let isSelected = selectedAreas.contains(area)

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    if isSelected {
                        selectedAreas.remove(area)
                        for cond in area.conditionKeys {
                            selectedConditions.remove(cond)
                        }
                    } else {
                        selectedAreas.insert(area)
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: area.iconName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : area.accentColor)
                        .frame(width: 36, height: 36)
                        .background(isSelected ? area.accentColor : area.accentColor.opacity(0.14))
                        .clipShape(Circle())

                    Text(area.localizedTitle(locale: store.resolvedLocale))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)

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
                        let condSelected = selectedConditions.contains(condKey)
                        Button {
                            UISelectionFeedbackGenerator().selectionChanged()
                            if condSelected {
                                selectedConditions.remove(condKey)
                            } else {
                                selectedConditions.insert(condKey)
                            }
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

    private func saveChanges() {
        let orderedAreas = InjuryArea.allCases.filter { selectedAreas.contains($0) }
        let next = InjuryProfile.make(
            areas: orderedAreas,
            conditions: selectedConditions.sorted(),
            mode: sensitivityMode,
            timeline: timeline
        )
        store.updateInjuryProfile(next)
    }
}
