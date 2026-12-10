import SwiftUI

public struct BodyMetricsSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private enum SubTab: String, CaseIterable, Identifiable {
        case bodyweight = "Bodyweight"
        case measurements = "Measurements"
        public var id: String { rawValue }
        public var displayTitle: String { L10n.string(rawValue) }
    }

    @State private var subTab: SubTab = .bodyweight
    @State private var bwDate: Date = Date()
    @State private var bwText: String = ""
    @State private var bwSaved = false

    @State private var measDate: Date = Date()
    @State private var chestText = ""
    @State private var waistText = ""
    @State private var hipsText = ""
    @State private var armText = ""
    @State private var thighText = ""
    @State private var neckText = ""
    @State private var measSaved = false

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var lUnit: LengthUnit { store.unitPreferences.length }

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Metrics Section", selection: $subTab) {
                        ForEach(SubTab.allCases) { tab in
                            Text(tab == .measurements ? L10n.format("Measurements (%@)", lUnit.rawValue) : tab.displayTitle).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)

                    if subTab == .bodyweight {
                        bodyweightContent
                    } else {
                        measurementsContent
                    }
                }
                .padding(16)
            }
            .softTopScrollEdgeEffect()
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Bodyweight & Measurements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    ModalCloseButton("Done") { dismiss() }
                }
            }
            .onAppear {
                let latestKg = store.appData.bodyweight.first?.weightKg ?? 75.0
                bwText = UnitConverter.formatWeightValue(latestKg, unit: wUnit)
                if let latestM = store.appData.measurements.first {
                    chestText = latestM.chestCm.map { UnitConverter.formatNumber(UnitConverter.displayLength($0, unit: lUnit)) } ?? ""
                    waistText = latestM.waistCm.map { UnitConverter.formatNumber(UnitConverter.displayLength($0, unit: lUnit)) } ?? ""
                    hipsText = latestM.hipsCm.map { UnitConverter.formatNumber(UnitConverter.displayLength($0, unit: lUnit)) } ?? ""
                    armText = latestM.armCm.map { UnitConverter.formatNumber(UnitConverter.displayLength($0, unit: lUnit)) } ?? ""
                    thighText = latestM.thighCm.map { UnitConverter.formatNumber(UnitConverter.displayLength($0, unit: lUnit)) } ?? ""
                    neckText = latestM.neckCm.map { UnitConverter.formatNumber(UnitConverter.displayLength($0, unit: lUnit)) } ?? ""
                }
            }
        }
    }

    @ViewBuilder
    private var bodyweightContent: some View {
        VStack(spacing: 12) {
            DatePicker("Weigh-in Date", selection: $bwDate, displayedComponents: .date)
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 6) {
                stepButton("-0.5") { adjustWeight(-0.5) }
                stepButton("-0.1") { adjustWeight(-0.1) }
                TextField("75.0", text: $bwText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .roundedNumeric(size: 18, weight: .bold)
                    .frame(height: 44)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                stepButton("+0.1") { adjustWeight(0.1) }
                stepButton("+0.5") { adjustWeight(0.5) }
            }

            Button {
                saveBodyweight()
            } label: {
                Label(bwSaved ? L10n.string("Saved Weigh-in") : L10n.string("Save Weigh-in"), systemImage: bwSaved ? "checkmark" : "square.and.arrow.down")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(AppTheme.electricBlue)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .fitTrackCard(padding: 16)

        VStack(alignment: .leading, spacing: 8) {
            Text("RECENT WEIGH-INS (\(store.appData.bodyweight.count))")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            if store.appData.bodyweight.isEmpty {
                Text("No weigh-ins logged yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .fitTrackCard(padding: 16)
            } else {
                let recent = Array(store.appData.bodyweight.prefix(20))
                VStack(spacing: 0) {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { idx, entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(UnitConverter.formatWeightWithUnit(entry.weightKg, unit: wUnit))
                                    .roundedNumeric(size: 15, weight: .bold)
                                Text("\(DateKey.formatShort(entry.date)) (\(entry.date))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                store.deleteBodyweight(id: entry.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)

                        if idx < recent.count - 1 {
                            Divider().padding(.horizontal, 14)
                        }
                    }
                }
                .fitTrackCard(padding: 0)
            }
        }
    }

    @ViewBuilder
    private var measurementsContent: some View {
        VStack(spacing: 12) {
            DatePicker("Measurement Date", selection: $measDate, displayedComponents: .date)
                .font(.subheadline.weight(.semibold))

            let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
            LazyVGrid(columns: cols, spacing: 10) {
                measField(L10n.format("Chest (%@)", lUnit.rawValue), text: $chestText)
                measField(L10n.format("Waist (%@)", lUnit.rawValue), text: $waistText)
                measField(L10n.format("Hips (%@)", lUnit.rawValue), text: $hipsText)
                measField(L10n.format("Arm (%@)", lUnit.rawValue), text: $armText)
                measField(L10n.format("Thigh (%@)", lUnit.rawValue), text: $thighText)
                measField(L10n.format("Neck (%@)", lUnit.rawValue), text: $neckText)
            }

            Button {
                saveMeasurements()
            } label: {
                Label(measSaved ? L10n.string("Saved Measurements") : L10n.string("Save Measurements"), systemImage: measSaved ? "checkmark" : "ruler")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(AppTheme.electricBlue)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .fitTrackCard(padding: 16)

        VStack(alignment: .leading, spacing: 8) {
            Text("RECENT MEASUREMENTS (\(store.appData.measurements.count))")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            if store.appData.measurements.isEmpty {
                Text("No tape measurements logged yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .fitTrackCard(padding: 16)
            } else {
                let recent = Array(store.appData.measurements.prefix(12))
                VStack(spacing: 0) {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { idx, m in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(DateKey.formatShort(m.date)) (\(m.date))")
                                    .font(.caption.weight(.bold))
                                Text(formatMeasurementParts(m))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                store.deleteMeasurement(id: m.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)

                        if idx < recent.count - 1 {
                            Divider().padding(.horizontal, 14)
                        }
                    }
                }
                .fitTrackCard(padding: 0)
            }
        }
    }

    private func stepButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .frame(height: 44)
            .padding(.horizontal, 10)
            .background(AppTheme.secondarySurface(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .buttonStyle(.plain)
    }

    private func measField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("—", text: text)
                .keyboardType(.decimalPad)
                .roundedNumeric(size: 15, weight: .semibold)
                .padding(.horizontal, 10)
                .frame(height: 40)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func adjustWeight(_ delta: Double) {
        let maxBw = wUnit == .lbs ? 800.0 : 350.0
        let current = Double(bwText.replacingOccurrences(of: ",", with: ".")) ?? (wUnit == .lbs ? 165.0 : 75.0)
        let next = max(20.0, min(maxBw, ((current + delta) * 10.0).rounded() / 10.0))
        bwText = UnitConverter.formatNumber(next)
        bwSaved = false
    }

    private func saveBodyweight() {
        let maxBw = wUnit == .lbs ? 800.0 : 350.0
        guard let parsed = Double(bwText.replacingOccurrences(of: ",", with: ".")), parsed >= 20, parsed <= maxBw else {
            return
        }
        let canonical = UnitConverter.canonicalWeight(parsed, unit: wUnit)
        store.addBodyweight(
            BodyweightEntry(
                id: "bw_\(Int(Date().timeIntervalSince1970 * 1000))",
                date: DateKey.format(bwDate),
                weightKg: canonical
            )
        )
        bwSaved = true
    }

    private func parseOptionalLength(_ raw: String) -> Double? {
        guard let val = Double(raw.replacingOccurrences(of: ",", with: ".")), val > 0 else { return nil }
        return UnitConverter.canonicalLength(val, unit: lUnit)
    }

    private func saveMeasurements() {
        let entry = MeasurementEntry(
            id: "meas_\(Int(Date().timeIntervalSince1970 * 1000))",
            date: DateKey.format(measDate),
            chestCm: parseOptionalLength(chestText),
            waistCm: parseOptionalLength(waistText),
            hipsCm: parseOptionalLength(hipsText),
            armCm: parseOptionalLength(armText),
            thighCm: parseOptionalLength(thighText),
            neckCm: parseOptionalLength(neckText)
        )
        guard entry.chestCm != nil || entry.waistCm != nil || entry.hipsCm != nil ||
                entry.armCm != nil || entry.thighCm != nil || entry.neckCm != nil else {
            return
        }
        store.addMeasurement(entry)
        measSaved = true
    }

    private func formatMeasurementParts(_ m: MeasurementEntry) -> String {
        var parts: [String] = []
        if let v = m.chestCm { parts.append("\(L10n.string("Chest")) \(UnitConverter.formatLengthWithUnit(v, unit: lUnit))") }
        if let v = m.waistCm { parts.append("\(L10n.string("Waist")) \(UnitConverter.formatLengthWithUnit(v, unit: lUnit))") }
        if let v = m.hipsCm { parts.append("\(L10n.string("Hips")) \(UnitConverter.formatLengthWithUnit(v, unit: lUnit))") }
        if let v = m.armCm { parts.append("\(L10n.string("Arm")) \(UnitConverter.formatLengthWithUnit(v, unit: lUnit))") }
        if let v = m.thighCm { parts.append("\(L10n.string("Thigh")) \(UnitConverter.formatLengthWithUnit(v, unit: lUnit))") }
        if let v = m.neckCm { parts.append("\(L10n.string("Neck")) \(UnitConverter.formatLengthWithUnit(v, unit: lUnit))") }
        return parts.isEmpty ? L10n.string("No values") : parts.joined(separator: " · ")
    }
}
