import SwiftUI

public struct TreadmillEstimatorInfoSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    public let exerciseLog: WorkoutExerciseLog
    public let exercise: ExerciseDefinition
    public let onOpenProfile: () -> Void

    private var dUnit: DistanceUnit { store.unitPreferences.distance }
    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var lUnit: LengthUnit { store.unitPreferences.length }

    public init(
        exerciseLog: WorkoutExerciseLog,
        exercise: ExerciseDefinition,
        onOpenProfile: @escaping () -> Void
    ) {
        self.exerciseLog = exerciseLog
        self.exercise = exercise
        self.onOpenProfile = onOpenProfile
    }

    public var body: some View {
        let biometrics = store.resolvedBiometrics()
        let custom = store.hasCustomHeightAndWeight()
        let estimates = exerciseLog.sets.compactMap {
            CardioMetricsEngine.estimateSet(
                $0,
                exercise: exercise,
                explicitGait: exerciseLog.cardioGait,
                biometrics: biometrics,
                hasCustomHeight: custom.hasHeight,
                hasCustomWeight: custom.hasWeight
            )
        }
        let primary = estimates.first
        let totalSteps = estimates.reduce(0) { $0 + $1.steps }

        NavigationStack {
            List {
                Section {
                    LabeledContent("Estimated Steps") {
                        Text(UnitConverter.formatInteger(Double(totalSteps)))
                            .nativeNumeric(.headline, weight: .bold)
                            .foregroundStyle(AppTheme.skyAccent)
                    }
                    if let primary {
                        LabeledContent("Method") {
                            Text(primary.method.localizedTitle(locale: store.resolvedLocale))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        LabeledContent("Gait") {
                            Text(primary.gait.localizedName(locale: store.resolvedLocale))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if primary.cadenceSpm > 0 {
                            LabeledContent("Estimated Cadence") {
                                Text(L10n.format("%lld spm", primary.cadenceSpm))
                                    .nativeNumeric(.subheadline, weight: .semibold)
                            }
                        }
                        LabeledContent("Step Length") {
                            Text(UnitConverter.formatLengthWithUnit(primary.stepLengthMeters * 100.0, unit: lUnit))
                                .nativeNumeric(.subheadline, weight: .semibold)
                        }
                        if primary.derivedSpeedKmh > 0 {
                            let displaySpd = dUnit == .km ? primary.derivedSpeedKmh : (primary.derivedSpeedKmh * UnitConverter.kmToMilesFactor)
                            LabeledContent("Derived Speed") {
                                Text("\(UnitConverter.formatNumber(displaySpd)) \(UnitConverter.speedUnitLabel(for: dUnit))")
                                    .nativeNumeric(.subheadline, weight: .semibold)
                            }
                        }
                        if primary.estimatedActiveKcal > 0 {
                            LabeledContent("ACSM Active / Gross") {
                                Text("\(Int(primary.estimatedActiveKcal)) / \(Int(primary.estimatedGrossKcal)) kcal")
                                    .nativeNumeric(.subheadline, weight: .semibold)
                            }
                        }
                    }
                } header: {
                    Text("Calculation Breakdown")
                }

                Section {
                    LabeledContent("Height") {
                        HStack(spacing: 6) {
                            Text(UnitConverter.formatHeight(biometrics.heightCm, unit: lUnit))
                                .nativeNumeric(.subheadline, weight: .semibold)
                            if !custom.hasHeight {
                                Text("Default")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.14))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    LabeledContent("Weight") {
                        HStack(spacing: 6) {
                            Text(UnitConverter.formatWeightWithUnit(biometrics.weightKg, unit: wUnit))
                                .nativeNumeric(.subheadline, weight: .semibold)
                            if !custom.hasWeight {
                                Text("Default")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.14))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    LabeledContent("Biological Sex") {
                        Text(biometrics.gender.displayName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if !custom.hasHeight || !custom.hasWeight {
                        Button {
                            dismiss()
                            onOpenProfile()
                        } label: {
                            Label("Update Height & Weight in Profile", systemImage: "person.crop.circle.badge.checkmark")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                        }
                    }
                } header: {
                    Text("Biometric Inputs")
                } footer: {
                    Text("Uses ACSM metabolic equations for treadmill speed/incline and height-scaled gait biomechanics (including uphill stride shortening). When treadmill calories are entered without distance, speed is derived automatically by inverting the ACSM equation.")
                }
            }
            .listStyle(.insetGrouped)
            .softTopAndBottomScrollEdgeEffect()
            .navigationTitle("Step Estimator")
            .navigationBarTitleDisplayMode(.inline)
            .presentationDetents([.medium, .large])
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    ModalCloseButton("Done") { dismiss() }
                }
            }
        }
    }
}
