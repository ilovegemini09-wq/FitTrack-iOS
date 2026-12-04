import SwiftUI

public struct GoalEditorSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var weeklyWorkouts: Int = 4
    @State private var weeklyVolumeText: String = ""
    @State private var startWeightText: String = ""
    @State private var targetWeightText: String = ""

    private var wUnit: WeightUnit { store.unitPreferences.weight }

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                Section("Weekly Training Targets") {
                    Stepper("Workouts per Week: \(weeklyWorkouts)", value: $weeklyWorkouts, in: 1...14)

                    HStack {
                        Text("Weekly Volume (\(wUnit.rawValue))")
                        Spacer()
                        TextField("24000", text: $weeklyVolumeText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .roundedNumeric(size: 16, weight: .semibold)
                    }
                }

                Section("Bodyweight Goal (\(wUnit.rawValue))") {
                    HStack {
                        Text("Start Weight")
                        Spacer()
                        TextField("76.8", text: $startWeightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .roundedNumeric(size: 16, weight: .semibold)
                    }

                    HStack {
                        Text("Target Weight")
                        Spacer()
                        TextField("73.5", text: $targetWeightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .roundedNumeric(size: 16, weight: .semibold)
                    }
                }
            }
            .navigationTitle("Training Goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveGoals() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                let goals = store.appData.goals
                weeklyWorkouts = goals.weeklyWorkouts
                weeklyVolumeText = String(Int(UnitConverter.displayVolume(goals.weeklyVolumeKg, unit: wUnit)))
                startWeightText = UnitConverter.formatWeightValue(goals.startBodyweightKg, unit: wUnit)
                targetWeightText = UnitConverter.formatWeightValue(goals.targetBodyweightKg, unit: wUnit)
            }
        }
    }

    private func saveGoals() {
        let volDisplay = Double(weeklyVolumeText) ?? UnitConverter.displayVolume(store.appData.goals.weeklyVolumeKg, unit: wUnit)
        let startDisplay = Double(startWeightText.replacingOccurrences(of: ",", with: "."))
            ?? UnitConverter.displayWeight(store.appData.goals.startBodyweightKg, unit: wUnit)
        let targetDisplay = Double(targetWeightText.replacingOccurrences(of: ",", with: "."))
            ?? UnitConverter.displayWeight(store.appData.goals.targetBodyweightKg, unit: wUnit)

        let next = UserGoals(
            weeklyWorkouts: max(1, min(14, weeklyWorkouts)),
            weeklyVolumeKg: max(1000, UnitConverter.canonicalVolume(volDisplay, unit: wUnit)),
            targetBodyweightKg: max(30, min(250, UnitConverter.canonicalWeight(targetDisplay, unit: wUnit))),
            startBodyweightKg: max(30, min(250, UnitConverter.canonicalWeight(startDisplay, unit: wUnit)))
        )
        store.updateGoals(next)
        dismiss()
    }
}
