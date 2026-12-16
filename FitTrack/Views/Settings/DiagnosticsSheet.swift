import SwiftUI

public struct DiagnosticsSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var healthSummary: LocalStorageHealthSummary?

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                Section("Environment") {
                    LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? L10n.string("unknown"))
                    LabeledContent("Firebase Configured", value: store.isFirebaseConfigured ? L10n.string("Yes") : L10n.string("No"))
                    LabeledContent("Workouts", value: "\(store.appData.workouts.count)")
                    LabeledContent("Exercises", value: "\(store.appData.exercises.count)")
                    LabeledContent("Bodyweight Entries", value: "\(store.appData.bodyweight.count)")
                    LabeledContent("Active Activity Source", value: store.primaryActivitySource.localizedTitle)
                    LabeledContent("Pedometer History", value: "\(store.pedometer.storedDaysCount)d · \(store.pedometer.authorizationStatus.rawValue)")
                    LabeledContent(
                        "Live Activities",
                        value: store.liveActivityManager.areActivitiesEnabled
                            ? L10n.string("Enabled")
                            : L10n.string("Unavailable")
                    )
                    LabeledContent(
                        "App Group",
                        value: SharedAppGroup.resolvedGroupIdentifier ?? L10n.string("Fallback (No Shared Container)")
                    )
                    LabeledContent(
                        "Crash Reporting",
                        value: store.crashReporting.statusText(locale: store.resolvedLocale)
                    )
                    if store.crashReporting.isEnabled {
                        Button("Send Test Error Report") {
                            store.crashReporting.sendTestNonFatalReport()
                        }
                    }
                }

                Section("Local Storage") {
                    let summary = healthSummary ?? store.storageHealthSummary
                    LabeledContent(
                        "Primary Data File",
                        value: summary.primaryAppDataBytes.map {
                            ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file)
                        } ?? L10n.string("Not created yet")
                    )
                    LabeledContent {
                        Text(cloudPayloadQuotaText(summary))
                            .foregroundStyle(cloudPayloadQuotaColor(summary))
                    } label: {
                        Text("Cloud Payload Quota")
                    }
                    if summary.isApproachingCloudLimit {
                        Text("Approaching 1 MB cloud sync limit")
                            .font(.caption)
                            .foregroundStyle(summary.exceedsCloudLimit ? .red : Color(hex: 0xF59E0B))
                    }
                    LabeledContent("Safety Backup", value: backupStatusText(summary))
                    LabeledContent("Quarantined Files", value: "\(summary.quarantinedFileCount)")
                    if summary.quarantinedFileCount > 0 {
                        Button("Clear Quarantined Files", role: .destructive) {
                            _ = store.clearQuarantinedFiles()
                            healthSummary = store.storageHealthSummary
                        }
                    }
                }

                Section("Recent Logs (\(store.diagnostics.entries.count))") {
                    if store.diagnostics.entries.isEmpty {
                        Text("No diagnostic events recorded.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.diagnostics.entries) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(entry.source)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(sourceColor(for: entry.source))
                                    Spacer()
                                    Text(entry.timestamp, style: .time)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text(entry.message)
                                    .font(.caption)
                            }
                        }
                    }
                }
            }
            .onAppear {
                healthSummary = store.storageHealthSummary
            }
            .navigationTitle("Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") { store.diagnostics.clear() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ModalCloseButton("Done") { dismiss() }
                }
            }
        }
    }

    private func backupStatusText(_ summary: LocalStorageHealthSummary) -> String {
        guard summary.hasAppDataBackup else {
            return L10n.string("None")
        }
        if let modifiedAt = summary.appDataBackupModifiedAt {
            let time = modifiedAt.formatted(date: .abbreviated, time: .shortened)
            return "\(L10n.string("Available")) · \(time)"
        }
        return L10n.string("Available")
    }

    private func cloudPayloadQuotaText(_ summary: LocalStorageHealthSummary) -> String {
        let usedBytes = summary.primaryAppDataBytes ?? 0
        let usedText = ByteCountFormatter.string(fromByteCount: Int64(usedBytes), countStyle: .file)
        let pct = Int((summary.cloudPayloadUsageRatio * 100.0).rounded())
        return "\(usedText) / 1.0 MB (\(pct)%)"
    }

    private func cloudPayloadQuotaColor(_ summary: LocalStorageHealthSummary) -> Color {
        if summary.exceedsCloudLimit {
            return .red
        }
        if summary.isApproachingCloudLimit {
            return Color(hex: 0xF59E0B)
        }
        return .secondary
    }

    private func sourceColor(for source: String) -> Color {
        if source.contains(".error") {
            return .red
        }
        if source.contains(".warning") {
            return Color(hex: 0xF59E0B)
        }
        if source.contains(".recovered") {
            return AppTheme.tealCyan
        }
        return AppTheme.electricBlue
    }
}
