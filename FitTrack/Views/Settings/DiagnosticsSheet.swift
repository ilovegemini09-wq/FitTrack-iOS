import SwiftUI

public struct DiagnosticsSheet: View {
    private enum LogFilter: String, CaseIterable, Identifiable {
        case all
        case errors

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return L10n.string("All")
            case .errors: return L10n.string("Errors")
            }
        }
    }

    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var healthSummary: LocalStorageHealthSummary?
    @State private var userNote: String = ""
    @State private var copiedReport = false
    @State private var copyTrigger = 0
    @State private var logFilter: LogFilter = .all

    public init() {}

    public var body: some View {
        NavigationStack {
            listContent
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
                .sensoryFeedback(.success, trigger: copyTrigger)
        }
    }

    @ViewBuilder
    private var listContent: some View {
        if #available(iOS 26.0, *) {
            baseList
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            baseList
        }
    }

    private var baseList: some View {
        List {
            bugReportSection
            environmentSection
            localStorageSection
            recentLogsSection
        }
    }

    private var filteredEntries: [DiagnosticEntry] {
        switch logFilter {
        case .all:
            return store.diagnostics.entries
        case .errors:
            return store.diagnostics.entries.filter { $0.severity == .error || $0.severity == .warning }
        }
    }

    private var bugReportSection: some View {
        Section {
            Text("Errors are logged automatically and personal tokens or emails are stripped. Copy or share this report to help diagnose issues quickly.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            LabeledContent {
                Text(store.supportID)
                    .font(.body.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            } label: {
                Text("Support ID")
            }

            TextField("What happened? (optional)", text: $userNote, axis: .vertical)
                .lineLimit(1...3)

            copyReportButton

            ShareLink(
                item: BugReportShareFile(snapshot: store.makeBugReportSnapshot(userNote: userNote)),
                preview: SharePreview(
                    BugReportGenerator.defaultFilename(),
                    image: Image(systemName: "ladybug.fill")
                )
            ) {
                Label("Share Log File", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        } header: {
            Text("Send Bug Report")
        }
    }

    @ViewBuilder
    private var copyReportButton: some View {
        let button = Button {
            UIPasteboard.general.string = store.buildBugReportText(userNote: userNote)
            copiedReport = true
            copyTrigger += 1
            Task {
                try? await Task.sleep(for: .seconds(2.5))
                copiedReport = false
            }
        } label: {
            Label(
                copiedReport ? L10n.string("Copied Bug Report!") : L10n.string("Copy Bug Report"),
                systemImage: copiedReport ? "checkmark" : "doc.on.doc"
            )
            .frame(maxWidth: .infinity)
        }

        if #available(iOS 26.0, *) {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.borderedProminent)
        }
    }

    private var environmentSection: some View {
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
    }

    private var localStorageSection: some View {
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
    }

    private var recentLogsSection: some View {
        Section("Recent Logs (\(filteredEntries.count))") {
            Picker("Filter", selection: $logFilter) {
                ForEach(LogFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.segmented)

            if filteredEntries.isEmpty {
                Text("No diagnostic events recorded.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(filteredEntries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(entry.severity.rawValue.uppercased())
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(severityColor(for: entry))
                                .clipShape(RoundedRectangle(cornerRadius: 4))

                            if !entry.sessionID.isEmpty && entry.sessionID != store.diagnostics.sessionID {
                                Text("prev")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.secondary.opacity(0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }

                            Text(entry.source)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(severityColor(for: entry))
                                .lineLimit(1)

                            Spacer()

                            Text(entry.timestamp, style: .time)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        if let location = entry.locationLabel {
                            Text(location)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }

                        Text(entry.message)
                            .font(.caption)
                    }
                    .contextMenu {
                        Button {
                            let location = entry.locationLabel.map { " (\($0))" } ?? ""
                            UIPasteboard.general.string = "[\(entry.severity.rawValue.uppercased())] [\(entry.source)]\(location) \(entry.message)"
                        } label: {
                            Label("Copy Entry", systemImage: "doc.on.doc")
                        }
                    }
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

    private func severityColor(for entry: DiagnosticEntry) -> Color {
        switch entry.severity {
        case .error:
            return .red
        case .warning:
            return Color(hex: 0xF59E0B)
        case .info:
            if entry.source.contains(".recovered") {
                return AppTheme.tealCyan
            }
            return AppTheme.electricBlue
        }
    }
}
