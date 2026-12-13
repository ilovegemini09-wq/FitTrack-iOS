import SwiftUI

public struct ProgramLibrarySheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    private enum GoalFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case muscle = "Muscle"
        case glutes = "Glutes"
        case fatLoss = "Fat Loss"

        var id: String { rawValue }

        var programGoal: ProgramGoal? {
            switch self {
            case .all: return nil
            case .muscle: return .muscleBuilding
            case .glutes: return .glutesAndToning
            case .fatLoss: return .fatLossRecomp
            }
        }

        var localizedTitle: String {
            L10n.string(rawValue)
        }
    }

    @State private var selectedFilter: GoalFilter = .all
    @State private var showRetakeSurvey = false

    private var filteredPrograms: [WorkoutProgram] {
        ProgramCatalog.programs(for: selectedFilter.programGoal)
    }

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 14) {
                    Button {
                        showRetakeSurvey = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .background(AppTheme.electricBlue)
                                .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Find My Recommended Plan")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                Text("Take a quick survey to match your ideal split")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .liquidGlassRoundedRect(cornerRadius: 18, interactive: false)
                    }
                    .buttonStyle(.liquidGlassCard)

                    Picker("Goal", selection: $selectedFilter) {
                        ForEach(GoalFilter.allCases) { filter in
                            Text(filter.localizedTitle).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)

                    if layout.usesSideBySideDashboard {
                        let cols = Array(repeating: GridItem(.flexible(), spacing: 12), count: 2)
                        LazyVGrid(columns: cols, alignment: .leading, spacing: 12) {
                            ForEach(filteredPrograms) { program in
                                NavigationLink {
                                    ProgramDetailView(program: program) {
                                        dismiss()
                                    }
                                } label: {
                                    programRowCard(program)
                                }
                                .buttonStyle(.liquidGlassCard)
                            }
                        }
                    } else {
                        VStack(spacing: 12) {
                            ForEach(filteredPrograms) { program in
                                NavigationLink {
                                    ProgramDetailView(program: program) {
                                        dismiss()
                                    }
                                } label: {
                                    programRowCard(program)
                                }
                                .buttonStyle(.liquidGlassCard)
                            }
                        }
                    }
                }
                .responsivePageContainer(layout, topPadding: 12, bottomPadding: 28)
            }
            .softTopAndBottomScrollEdgeEffect()
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Programs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Close") { dismiss() }
                }
            }
            .sheet(isPresented: $showRetakeSurvey) {
                OnboardingFlowView(mode: .retake)
                    .environment(store)
                    .environment(\.locale, store.resolvedLocale)
            }
        }
    }

    private func programRowCard(_ program: WorkoutProgram) -> some View {
        let isPinned = store.activeProgramState?.programId == program.id
        let isImported = store.isProgramImported(program)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: program.iconName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(program.goal.accentColor)
                    .frame(width: 38, height: 38)
                    .background(program.goal.accentColor.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(program.goal.localizedTitle())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(program.goal.accentColor)
                    Text(program.localizedAudienceTag())
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isPinned {
                    statusBadge(text: "Active", color: program.goal.accentColor)
                } else if isImported {
                    statusBadge(text: "Imported", color: AppTheme.tealCyan)
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(program.localizedTitle())
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Text(program.localizedSubtitle())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }

            HStack(spacing: 8) {
                infoTag(program.localizedScheduleBadge())
                infoTag(program.level.localizedTitle())
                infoTag(L10n.format("~%lld min", program.minutesPerSession))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitTrackCard(padding: 16)
    }

    private func infoTag(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(AppTheme.secondarySurface(for: colorScheme))
            .clipShape(Capsule())
    }

    private func statusBadge(text: String, color: Color) -> some View {
        Text(L10n.string(text))
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }
}
