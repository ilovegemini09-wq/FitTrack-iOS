import SwiftUI

public struct MeasurementUnitsSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Weight", selection: Binding(
                        get: { store.unitPreferences.weight },
                        set: { next in
                            var prefs = store.unitPreferences
                            prefs.weight = next
                            store.updateUnitPreferences(prefs)
                        }
                    )) {
                        Text("kg").tag(WeightUnit.kg)
                        Text("lbs").tag(WeightUnit.lbs)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Weight")
                } footer: {
                    Text("Barbell sets, volume & bodyweight")
                }

                Section {
                    Picker("Distance", selection: Binding(
                        get: { store.unitPreferences.distance },
                        set: { next in
                            var prefs = store.unitPreferences
                            prefs.distance = next
                            store.updateUnitPreferences(prefs)
                        }
                    )) {
                        Text("km").tag(DistanceUnit.km)
                        Text("miles").tag(DistanceUnit.miles)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Distance")
                } footer: {
                    Text("Running, cycling & cardio sessions")
                }

                Section {
                    Picker("Body Measurements", selection: Binding(
                        get: { store.unitPreferences.length },
                        set: { next in
                            var prefs = store.unitPreferences
                            prefs.length = next
                            store.updateUnitPreferences(prefs)
                        }
                    )) {
                        Text("cm").tag(LengthUnit.cm)
                        Text("in").tag(LengthUnit.in)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Body Measurements")
                } footer: {
                    Text("Chest, waist, hips, arms, thighs & neck")
                }
            }
            .navigationTitle("Measurement Units")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    ModalCloseButton("Done") { dismiss() }
                }
            }
        }
    }
}
