import SwiftUI

public struct OnboardingFlowView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let mode: OnboardingFlowMode
    public var onCompleted: (() -> Void)?

    @State private var viewModel: OnboardingViewModel
    @State private var didBootstrapPreferences = false
    @State private var showRestoreSheet = false
    @State private var previewProgram: WorkoutProgram?

    @Namespace private var ctaNamespace
    @Namespace private var previewNamespace

    public init(mode: OnboardingFlowMode = .firstLaunch, onCompleted: (() -> Void)? = nil) {
        self.mode = mode
        self.onCompleted = onCompleted
        self._viewModel = State(initialValue: OnboardingViewModel(mode: mode))
    }

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                stepContent
                    .padding(.horizontal, layout.horizontalPadding)
                    .padding(.top, layout.isCompactHeight ? 8 : 16)
                    .padding(.bottom, layout.isCompactHeight ? 24 : 32)
                    .frame(maxWidth: 560, alignment: .topLeading)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .softTopAndBottomScrollEdgeEffect()
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if mode == .retake && viewModel.step == .gender {
                    ToolbarItem(placement: .cancellationAction) {
                        ModalCloseButton("Cancel") {
                            dismiss()
                        }
                    }
                } else if viewModel.step != .welcome && viewModel.step != .buildingPlan {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(stepAnimation) {
                                viewModel.goBack()
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.body.weight(.semibold))
                        }
                        .tint(.primary)
                        .accessibilityLabel(L10n.string("Back", locale: store.resolvedLocale))
                    }
                }

                if let progress = viewModel.step.progressFraction,
                   let stepNum = viewModel.step.surveyStepIndex {
                    ToolbarItem(placement: .principal) {
                        OnboardingProgressPill(
                            stepNumber: stepNum,
                            totalSteps: 5,
                            progress: progress
                        )
                    }
                    .hideSharedBackgroundIfAvailable()
                }

                if viewModel.step == .biometrics {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(stepAnimation) {
                                viewModel.skipBiometricsAndBuildPlan()
                            }
                        } label: {
                            Text("Skip")
                                .font(.subheadline.weight(.semibold))
                        }
                        .tint(.secondary)
                    }
                }
            }
            .modifier(
                OnboardingBottomCTABar(
                    step: viewModel.step,
                    isRetake: mode == .retake,
                    selectedAccent: viewModel.selectedProgram?.goal.accentColor ?? AppTheme.electricBlue,
                    locale: store.resolvedLocale,
                    namespace: ctaNamespace,
                    onContinue: {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(stepAnimation) {
                            viewModel.goNext()
                        }
                    },
                    onRestoreBackup: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showRestoreSheet = true
                    },
                    onSampleData: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        store.loadDemoModeForOnboarding(
                            language: viewModel.language,
                            units: viewModel.unitSystem.unitPreferences
                        )
                    },
                    onStartPlan: {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        _ = viewModel.commitSelectedPlan(to: store)
                        onCompleted?()
                        if mode == .retake {
                            dismiss()
                        }
                    }
                )
            )
        }
        .onAppear {
            guard !didBootstrapPreferences else { return }
            didBootstrapPreferences = true
            if mode == .retake {
                viewModel.prefill(from: store)
            } else {
                viewModel.language = store.appLanguage
                viewModel.unitSystem = OnboardingUnitSystem.from(store.unitPreferences)
            }
        }
        .task {
            await store.healthKit.refreshIfAuthorized(workouts: store.appData.workouts)
        }
        .sheet(isPresented: $showRestoreSheet) {
            OnboardingRestoreSheet()
                .environment(store)
                .environment(\.locale, store.resolvedLocale)
        }
        .sheet(item: $previewProgram) { program in
            ProgramDetailSheet(program: program, isAdaptedPreview: true)
                .environment(store)
                .environment(\.locale, store.resolvedLocale)
                .zoomSheetTransitionIfAvailable(sourceID: "onboarding-program-preview", in: previewNamespace)
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        Group {
            switch viewModel.step {
            case .welcome:
                OnboardingWelcomeStepView(viewModel: viewModel)
            case .gender:
                OnboardingGenderStepView(viewModel: viewModel)
            case .goalAndFocus:
                OnboardingGoalAndFocusStepView(viewModel: viewModel)
            case .trainingProfile:
                OnboardingTrainingProfileStepView(viewModel: viewModel)
            case .injuries:
                OnboardingInjuriesStepView(viewModel: viewModel)
            case .biometrics:
                OnboardingBiometricsStepView(viewModel: viewModel)
            case .buildingPlan:
                OnboardingBuildingPlanView(viewModel: viewModel)
            case .planReveal:
                OnboardingPlanRevealView(
                    viewModel: viewModel,
                    isRetake: mode == .retake,
                    previewNamespace: previewNamespace,
                    onPreviewProgram: { program in
                        previewProgram = program
                    }
                )
            }
        }
        .id(viewModel.step)
        .transition(stepTransition)
    }

    private var stepAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.36, dampingFraction: 0.86)
    }

    private var stepTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        let insertionEdge: Edge = viewModel.isMovingForward ? .trailing : .leading
        let removalEdge: Edge = viewModel.isMovingForward ? .leading : .trailing
        return .asymmetric(
            insertion: .move(edge: insertionEdge).combined(with: .opacity),
            removal: .move(edge: removalEdge).combined(with: .opacity)
        )
    }
}

// MARK: - Top Glass Progress Pill

private struct OnboardingProgressPill: View {
    @Environment(\.colorScheme) private var colorScheme

    let stepNumber: Int
    let totalSteps: Int
    let progress: Double

    var body: some View {
        HStack(spacing: 10) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08))
                    Capsule()
                        .fill(AppTheme.electricBlue)
                        .frame(width: max(12, geo.size.width * max(0, min(1, progress))))
                        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: progress)
                }
            }
            .frame(width: 112, height: 6)

            Text("\(stepNumber)/\(totalSteps)")
                .nativeNumeric(.caption, weight: .semibold)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }
}

// MARK: - Floating Liquid Glass Bottom CTA Bar

private struct OnboardingBottomCTABar: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    let step: OnboardingStep
    let isRetake: Bool
    let selectedAccent: Color
    let locale: Locale
    let namespace: Namespace.ID
    let onContinue: () -> Void
    let onRestoreBackup: () -> Void
    let onSampleData: () -> Void
    let onStartPlan: () -> Void

    private var primaryTitle: String {
        switch step {
        case .welcome:
            return L10n.string("Personalize My Plan", locale: locale)
        case .gender, .goalAndFocus, .trainingProfile, .injuries:
            return L10n.string("Continue", locale: locale)
        case .biometrics:
            return L10n.string("Build My Plan", locale: locale)
        case .buildingPlan:
            return ""
        case .planReveal:
            return L10n.string(isRetake ? "Update My Plan" : "Start My Free Plan", locale: locale)
        }
    }

    private var primaryIcon: String {
        switch step {
        case .planReveal: return "checkmark.circle.fill"
        case .biometrics: return "sparkles"
        default: return "arrow.right"
        }
    }

    func body(content: Content) -> some View {
        if step == .buildingPlan {
            content
        } else if #available(iOS 26.0, *) {
            content.safeAreaBar(edge: .bottom, spacing: 0) {
                VStack(spacing: 8) {
                    GlassEffectContainer(spacing: 10) {
                        VStack(spacing: 8) {
                            Button(action: step == .planReveal ? onStartPlan : onContinue) {
                                Label(primaryTitle, systemImage: primaryIcon)
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent)
                            .controlSize(.large)
                            .tint(step == .planReveal ? selectedAccent : AppTheme.electricBlue)
                            .glassEffectID("onboarding-primary-cta", in: namespace)

                            if step == .welcome {
                                Button(action: onRestoreBackup) {
                                    Label(L10n.string("Sign In / Restore Backup", locale: locale), systemImage: "icloud.and.arrow.down")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.glass)
                                .tint(.primary)
                                .controlSize(.large)
                                .glassEffectID("onboarding-secondary-cta", in: namespace)
                            }
                        }
                    }

                    if step == .welcome {
                        Button(action: onSampleData) {
                            Text("Preview with Sample Data")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 560)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
            }
        } else {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    VStack(spacing: 10) {
                        Button(action: step == .planReveal ? onStartPlan : onContinue) {
                            Label(primaryTitle, systemImage: primaryIcon)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(step == .planReveal ? selectedAccent : AppTheme.electricBlue)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.liquidGlassPill)

                        if step == .welcome {
                            Button(action: onRestoreBackup) {
                                Label(L10n.string("Sign In / Restore Backup", locale: locale), systemImage: "icloud.and.arrow.down")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(AppTheme.secondarySurface(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.liquidGlassPill)

                            Button(action: onSampleData) {
                                Text("Preview with Sample Data")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.vertical, 2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: 560)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                }
                .background(.ultraThinMaterial)
            }
        }
    }
}
