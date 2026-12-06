import SwiftUI

public struct PersonalProfileSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var displayName: String = ""
    @State private var gender: BiologicalSexOption = .notSpecified
    @State private var useDateOfBirth: Bool = false
    @State private var dateOfBirth: Date = Calendar(identifier: .gregorian).date(byAdding: .year, value: -28, to: Date()) ?? Date()
    @State private var ageText: String = ""

    @State private var heightCmText: String = ""
    @State private var heightFeetText: String = ""
    @State private var heightInchesText: String = ""

    @State private var currentWeightText: String = ""
    @State private var targetWeightText: String = ""
    @State private var activityLevel: ActivityLevel = .moderatelyActive

    @State private var originalProfile: UserProfile = .default

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var lUnit: LengthUnit { store.unitPreferences.length }

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        ProfileAvatarView(
                            config: store.userProfile.avatar,
                            initials: previewInitials,
                            size: 60
                        )

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Display Name")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            TextField("Your name", text: $displayName)
                                .textInputAutocapitalization(.words)
                                .font(.headline)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Biometrics") {
                    Picker("Gender", selection: $gender) {
                        ForEach(BiologicalSexOption.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }

                    Toggle("Use Date of Birth", isOn: $useDateOfBirth)

                    if useDateOfBirth {
                        DatePicker(
                            "Date of Birth",
                            selection: $dateOfBirth,
                            in: ...Date(),
                            displayedComponents: .date
                        )
                        HStack {
                            Text("Age")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(computedAgeFromDOB) yrs")
                                .roundedNumeric(size: 15, weight: .semibold)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack {
                            Text("Age (years)")
                            Spacer()
                            TextField("28", text: $ageText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .roundedNumeric(size: 16, weight: .semibold)
                        }
                    }

                    if lUnit == .cm {
                        HStack {
                            Text("Height (cm)")
                            Spacer()
                            TextField("175", text: $heightCmText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .roundedNumeric(size: 16, weight: .semibold)
                        }
                    } else {
                        HStack {
                            Text("Height")
                            Spacer()
                            TextField("5", text: $heightFeetText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 44)
                                .roundedNumeric(size: 16, weight: .semibold)
                            Text("ft")
                                .foregroundStyle(.secondary)
                            TextField("10", text: $heightInchesText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 44)
                                .roundedNumeric(size: 16, weight: .semibold)
                            Text("in")
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Text("Current Weight (\(wUnit.rawValue))")
                        Spacer()
                        TextField("75.0", text: $currentWeightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .roundedNumeric(size: 16, weight: .semibold)
                    }

                    HStack {
                        Text("Target Weight (\(wUnit.rawValue))")
                        Spacer()
                        TextField("73.5", text: $targetWeightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .roundedNumeric(size: 16, weight: .semibold)
                    }
                }

                Section {
                    Picker("Activity Level", selection: $activityLevel) {
                        ForEach(ActivityLevel.allCases) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                } header: {
                    Text("Activity Level")
                } footer: {
                    Text("\(activityLevel.subtitle) · Used for Mifflin-St Jeor TDEE & calorie estimates.")
                }

                if canResetToAppleHealth {
                    Section {
                        Button("Reset Overridden Fields to Apple Health") {
                            resetToAppleHealth()
                        }
                        .foregroundStyle(AppTheme.electricBlue)
                    } footer: {
                        Text("Restores Gender, Date of Birth, Height, and Weight from Apple Health where available.")
                    }
                }
            }
            .navigationTitle("Personal Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveProfile() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                loadInitialValues()
            }
        }
    }

    private var previewInitials: String {
        var draft = store.userProfile
        draft.displayName = displayName
        return draft.initials(email: store.cloudUserEmail)
    }

    private var computedAgeFromDOB: Int {
        let years = Calendar(identifier: .gregorian).dateComponents([.year], from: dateOfBirth, to: Date()).year ?? 28
        return max(10, min(120, years))
    }

    private var canResetToAppleHealth: Bool {
        let hk = store.healthKit.bodyMeasurements
        let o = store.userProfile.overrides
        return (o.genderOverridden && hk.gender != nil)
            || (o.dateOfBirthOverridden && hk.dateOfBirth != nil)
            || (o.heightOverridden && hk.heightCm != nil)
            || (o.weightOverridden && hk.weightKg != nil)
    }

    private func loadInitialValues() {
        let profile = store.userProfile
        originalProfile = profile
        displayName = profile.displayName
        gender = profile.gender

        if let dob = profile.dateOfBirth {
            useDateOfBirth = true
            dateOfBirth = dob
            ageText = String(profile.effectiveAge() ?? 28)
        } else {
            useDateOfBirth = false
            ageText = profile.manualAgeYears.map(String.init) ?? ""
        }

        if let cm = profile.heightCm, cm > 0 {
            heightCmText = UnitConverter.formatNumber(cm)
            let fi = UnitConverter.heightToFeetInches(cm)
            heightFeetText = String(fi.feet)
            heightInchesText = String(fi.inches)
        }

        let currentKg = profile.currentWeightKg ?? store.appData.bodyweight.first?.weightKg
        if let currentKg, currentKg > 0 {
            currentWeightText = UnitConverter.formatWeightValue(currentKg, unit: wUnit)
        }

        targetWeightText = UnitConverter.formatWeightValue(store.appData.goals.targetBodyweightKg, unit: wUnit)
        activityLevel = profile.activityLevel
    }

    private func resetToAppleHealth() {
        let hk = store.healthKit.bodyMeasurements
        var next = store.userProfile
        next.overrides = UserProfileOverrides()
        if let g = hk.gender {
            next.gender = g
            gender = g
        }
        if let dob = hk.dateOfBirth {
            next.dateOfBirth = dob
            dateOfBirth = dob
            useDateOfBirth = true
        }
        if let h = hk.heightCm, h > 0 {
            next.heightCm = h
            heightCmText = UnitConverter.formatNumber(h)
            let fi = UnitConverter.heightToFeetInches(h)
            heightFeetText = String(fi.feet)
            heightInchesText = String(fi.inches)
        }
        if let w = hk.weightKg, w > 0 {
            next.currentWeightKg = w
            currentWeightText = UnitConverter.formatWeightValue(w, unit: wUnit)
        }
        originalProfile = next
    }

    private func saveProfile() {
        var next = store.userProfile
        next.displayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        if gender != originalProfile.gender {
            next.overrides.genderOverridden = true
        }
        next.gender = gender

        if useDateOfBirth {
            if originalProfile.dateOfBirth != dateOfBirth {
                next.overrides.dateOfBirthOverridden = true
            }
            next.dateOfBirth = dateOfBirth
            next.manualAgeYears = nil
        } else {
            next.dateOfBirth = nil
            if let parsedAge = Int(ageText.trimmingCharacters(in: .whitespacesAndNewlines)),
               parsedAge >= 10, parsedAge <= 120 {
                if originalProfile.manualAgeYears != parsedAge {
                    next.overrides.dateOfBirthOverridden = true
                }
                next.manualAgeYears = parsedAge
            } else {
                next.manualAgeYears = nil
            }
        }

        let parsedHeightCm: Double? = {
            if lUnit == .cm {
                guard let val = Double(heightCmText.replacingOccurrences(of: ",", with: ".")),
                      val >= 80, val <= 260 else { return nil }
                return UnitConverter.round1(val)
            } else {
                let ft = Int(heightFeetText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                let inch = Int(heightInchesText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                let cm = UnitConverter.feetInchesToCm(feet: ft, inches: inch)
                return (cm >= 80 && cm <= 260) ? cm : nil
            }
        }()
        if parsedHeightCm != originalProfile.heightCm {
            next.overrides.heightOverridden = true
        }
        next.heightCm = parsedHeightCm

        var weightChanged = false
        let parsedWeightKg: Double? = {
            guard let val = Double(currentWeightText.replacingOccurrences(of: ",", with: ".")),
                  val >= 20, val <= (wUnit == .lbs ? 800 : 350) else { return nil }
            return UnitConverter.canonicalWeight(val, unit: wUnit)
        }()
        if parsedWeightKg != originalProfile.currentWeightKg, parsedWeightKg != nil {
            next.overrides.weightOverridden = true
            weightChanged = true
        }
        next.currentWeightKg = parsedWeightKg

        next.activityLevel = activityLevel

        let parsedTargetKg: Double? = {
            guard let val = Double(targetWeightText.replacingOccurrences(of: ",", with: ".")),
                  val >= 20, val <= (wUnit == .lbs ? 800 : 350) else { return nil }
            let canonical = UnitConverter.canonicalWeight(val, unit: wUnit)
            return max(30, min(250, canonical))
        }()

        store.updateUserProfile(
            next,
            targetWeightKg: parsedTargetKg,
            syncBodyweightToLog: weightChanged
        )
        dismiss()
    }
}
