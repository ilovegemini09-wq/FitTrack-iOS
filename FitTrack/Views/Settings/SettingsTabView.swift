import SwiftUI
import UniformTypeIdentifiers

public struct JSONBackupDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.json] }
    public var text: String

    public init(text: String) {
        self.text = text
    }

    public init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents,
           let str = String(data: data, encoding: .utf8) {
            self.text = str
        } else {
            self.text = ""
        }
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

public struct SettingsTabView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    private enum AuthMode: String, CaseIterable, Identifiable {
        case login = "Sign In"
        case register = "Create Account"
        public var id: String { rawValue }
    }

    @State private var authMode: AuthMode = .login
    @State private var email = ""
    @State private var password = ""
    @State private var authBusy = false
    @State private var syncBusy = false

    @State private var showUnitsSheet = false
    @State private var showProfileSheet = false
    @State private var showCloudAuthForm = false
    @State private var showHealthPermissionAlert = false
    @State private var showHealthEntitlementAlert = false
    @State private var showExportSheet = false
    @State private var showImportPicker = false
    @State private var showPasteSheet = false
    @State private var pasteText = ""
    @State private var backupDocument = JSONBackupDocument(text: "")
    @State private var confirmResetAlert = false
    @State private var feedback: (isError: Bool, text: String)?
    @State private var copiedBackup = false

    @State private var versionTapCount = 0
    @State private var showDiagnostics = false
    @State private var showUpdateOptions = false
    @State private var copiedSourceURL = false

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                if let feedback {
                    Section {
                        HStack(spacing: 8) {
                            Image(systemName: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .foregroundStyle(feedback.isError ? .red : AppTheme.tealCyan)
                            Text(feedback.text)
                                .font(.caption.weight(.semibold))
                        }
                    }
                }

                // SECTION 1: PROFILE & SYNC BLOCK
                Section {
                    Button {
                        showProfileSheet = true
                    } label: {
                        HStack(spacing: 14) {
                            ProfileAvatarView(
                                config: store.userProfile.avatar,
                                initials: store.userProfile.initials(email: store.cloudUserEmail),
                                size: 54
                            )

                            VStack(alignment: .leading, spacing: 3) {
                                Text(store.userProfile.resolvedDisplayName(email: store.cloudUserEmail))
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.primary)

                                Text(biometricSummaryLine)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                HStack(spacing: 5) {
                                    Image(systemName: store.cloudUserUID != nil ? "icloud.fill" : "icloud.slash")
                                        .font(.caption2)
                                        .foregroundStyle(store.cloudUserUID != nil ? AppTheme.tealCyan : .secondary)
                                    Text(store.cloudUserUID != nil ? (store.cloudUserEmail ?? "Cloud Sync Connected") : "Local Only")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(store.cloudUserUID != nil ? AppTheme.tealCyan : .secondary)
                                        .lineLimit(1)
                                }
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)

                    if store.healthKit.shouldShowSyncButton {
                        Button {
                            Task { await handleAppleHealthSyncTap() }
                        } label: {
                            HStack(spacing: 10) {
                                Label(
                                    store.healthKit.isSyncing ? "Syncing Apple Health..." : "Sync from Apple Health",
                                    systemImage: "heart.fill"
                                )
                                .foregroundStyle(AppTheme.coralOrange)
                                .font(.subheadline.weight(.semibold))

                                Spacer()

                                if store.healthKit.isSyncing {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(store.healthKit.isSyncing)
                    }

                    if !store.isFirebaseConfigured {
                        Text("Firebase is not configured in this build. Workouts are saved safely on this device.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if store.cloudUserEmail != nil {
                        Button {
                            Task { await performManualSync() }
                        } label: {
                            HStack {
                                Label(syncBusy ? "Syncing..." : "Sync Now", systemImage: "arrow.triangle.2.circlepath")
                                if syncBusy {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(syncBusy)

                        Button("Sign Out", role: .destructive) {
                            do {
                                try store.signOut()
                                feedback = (false, "Signed out. Local data remains on this device.")
                            } catch {
                                feedback = (true, "Failed to sign out.")
                            }
                        }
                    } else {
                        DisclosureGroup("Sign In / Cloud Sync", isExpanded: $showCloudAuthForm) {
                            Picker("Auth Mode", selection: $authMode) {
                                ForEach(AuthMode.allCases) { m in
                                    Text(m.rawValue).tag(m)
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding(.top, 4)

                            TextField("Email address", text: $email)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()

                            SecureField("Password (min 6 chars)", text: $password)

                            Button {
                                Task { await performCloudAuth() }
                            } label: {
                                HStack {
                                    Spacer()
                                    if authBusy {
                                        ProgressView()
                                    } else {
                                        Text(authMode == .login ? "Sign In & Sync" : "Create Account & Upload")
                                            .fontWeight(.semibold)
                                    }
                                    Spacer()
                                }
                            }
                            .disabled(authBusy || email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.count < 6)
                        }
                    }
                } header: {
                    Text("Profile & Sync")
                }

                // SECTION 2: PREFERENCES
                Section("Preferences") {
                    Picker("Appearance", selection: Binding(
                        get: { store.appearance },
                        set: { store.appearance = $0 }
                    )) {
                        ForEach(AppAppearance.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    Toggle(isOn: Binding(
                        get: { store.audioManager.uiSoundEnabled },
                        set: { enabled in
                            store.audioManager.uiSoundEnabled = enabled
                            if enabled {
                                store.audioManager.play(.setComplete)
                            }
                        }
                    )) {
                        Label("UI Sound Effects", systemImage: store.audioManager.uiSoundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    }

                    Button {
                        showUnitsSheet = true
                    } label: {
                        HStack {
                            Label("Units", systemImage: "scalemass.fill")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(store.unitPreferences.summaryLabel)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }

                // SECTION 3: ON-DEVICE BACKUPS & RESET
                Section {
                    HStack {
                        Label("Stored Data", systemImage: "externaldrive.fill")
                        Spacer()
                        Text("\(store.appData.workouts.count) workouts · \(store.appData.bodyweight.count) weigh-ins")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        exportJSON()
                    } label: {
                        Label("Export JSON Backup", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        copyJSONToClipboard()
                    } label: {
                        Label(copiedBackup ? "Copied Backup JSON!" : "Copy Backup JSON", systemImage: copiedBackup ? "checkmark" : "doc.on.doc")
                    }

                    Button {
                        showImportPicker = true
                    } label: {
                        Label("Import JSON File", systemImage: "square.and.arrow.down")
                    }

                    Button {
                        showPasteSheet = true
                    } label: {
                        Label("Paste Backup JSON", systemImage: "doc.text")
                    }

                    Button("Clear All Local Data", role: .destructive) {
                        confirmResetAlert = true
                    }
                } header: {
                    Text("On-Device Backups")
                }

                // SECTION 5: APP UPDATE
                Section {
                    HStack {
                        Label("Installed", systemImage: "app.badge")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(store.updateChecker.installedDisplayVersion)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    if store.updateChecker.isUpdateAvailable, let release = store.updateChecker.latestRelease {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Latest: \(release.shortLabel)")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(AppTheme.coralOrange)
                                Spacer()
                                Text("Update Available")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(AppTheme.coralOrange)
                                    .clipShape(Capsule())
                            }

                            if !release.releaseNotes.isEmpty {
                                Text(release.releaseNotes)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(5)
                            }
                        }
                        .padding(.vertical, 2)

                        Button {
                            showUpdateOptions = true
                        } label: {
                            Label("Update Now", systemImage: "arrow.down.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(AppTheme.coralOrange)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        Task {
                            await store.updateChecker.checkForUpdates(force: true)
                        }
                    } label: {
                        HStack {
                            Label(
                                store.updateChecker.isChecking ? "Checking..." : "Check for Updates",
                                systemImage: "arrow.clockwise"
                            )
                            if store.updateChecker.isChecking {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(store.updateChecker.isChecking)

                    if let status = store.updateChecker.statusMessage {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        if store.updateChecker.isSideStoreInstalled {
                            store.updateChecker.openInSideStore()
                        } else if store.updateChecker.isAltStoreInstalled {
                            store.updateChecker.openInAltStore()
                        } else {
                            UIPasteboard.general.string = UpdateCheckerService.sourceFeedURLString
                            copiedSourceURL = true
                            Task {
                                try? await Task.sleep(for: .seconds(2))
                                copiedSourceURL = false
                            }
                        }
                    } label: {
                        if store.updateChecker.isSideStoreInstalled {
                            Label("Add Source in SideStore", systemImage: "plus.app.fill")
                        } else if store.updateChecker.isAltStoreInstalled {
                            Label("Add Source in AltStore", systemImage: "plus.app.fill")
                        } else {
                            Label(
                                copiedSourceURL ? "Copied SideStore Source URL!" : "Copy SideStore / AltStore Source URL",
                                systemImage: copiedSourceURL ? "checkmark" : "link"
                            )
                        }
                    }
                } header: {
                    Text("App Update")
                } footer: {
                    Text("Updates are delivered via your SideStore / AltStore source feed or direct IPA download in Safari.")
                }

                // SECTION 6: ABOUT
                Section("About") {
                    Button {
                        versionTapCount += 1
                        if versionTapCount >= 5 {
                            versionTapCount = 0
                            showDiagnostics = true
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image("FitTrackLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("FitTrack Native iOS")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                Text("\(store.updateChecker.installedDisplayVersion) · Offline-First Fitness Analytics")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showProfileSheet) {
                PersonalProfileSheet()
            }
            .sheet(isPresented: $showUnitsSheet) {
                MeasurementUnitsSheet()
            }
            .sheet(isPresented: $showPasteSheet) {
                pasteJSONSheet
            }
            .sheet(isPresented: $showDiagnostics) {
                DiagnosticsSheet()
            }
            .fileExporter(
                isPresented: $showExportSheet,
                document: backupDocument,
                contentType: .json,
                defaultFilename: "fittrack-backup-\(DateKey.format(Date())).json"
            ) { result in
                switch result {
                case .success:
                    feedback = (false, "Exported \(store.appData.workouts.count) workouts.")
                case .failure(let err):
                    feedback = (true, err.localizedDescription)
                }
            }
            .fileImporter(
                isPresented: $showImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
            .alert("Apple Health Access Needed", isPresented: $showHealthPermissionAlert) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("No readable Apple Health data was found. Enable read access in Settings → Health → Data Access & Devices → FitTrack, then return to FitTrack.")
            }
            .alert("Apple Health Unavailable in This Signature", isPresented: $showHealthEntitlementAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("FitTrack's IPA includes the HealthKit entitlement, which works with TrollStore or a paid Apple Developer account. Free Apple ID sideloading (SideStore / AltStore) strips HealthKit during signing. Manual logs and the 3-tier calorie engine continue to work normally.")
            }
            .alert("Clear All Local Data?", isPresented: $confirmResetAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Confirm Clear", role: .destructive) {
                    store.clearAllLocalData()
                    feedback = (false, "Cleared all local workouts, weigh-ins, and measurements.")
                }
            } message: {
                Text("This permanently erases all locally stored workouts, weigh-ins, and measurements on this device.")
            }
            .confirmationDialog(
                "Update FitTrack",
                isPresented: $showUpdateOptions,
                titleVisibility: .visible
            ) {
                if store.updateChecker.isSideStoreInstalled {
                    Button("Open in SideStore") {
                        store.updateChecker.openInSideStore()
                    }
                }
                if store.updateChecker.isAltStoreInstalled {
                    Button("Open in AltStore") {
                        store.updateChecker.openInAltStore()
                    }
                }
                Button("Download IPA in Safari") {
                    store.updateChecker.openDownloadInSafari()
                }
                Button("Copy Source Feed URL") {
                    UIPasteboard.general.string = UpdateCheckerService.sourceFeedURLString
                    feedback = (false, "Copied SideStore / AltStore source URL.")
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Choose how to install \(store.updateChecker.latestRelease?.shortLabel ?? "the latest build"). If AltStore/SideStore still shows Open, pull down on Browse or My Apps to refresh sources.")
            }
        }
    }

    private var pasteJSONSheet: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("Paste your FitTrack JSON backup below to validate and restore:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                TextEditor(text: $pasteText)
                    .font(.system(.caption, design: .monospaced))
                    .padding(8)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(16)
            .navigationTitle("Paste Backup JSON")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showPasteSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Restore") {
                        processImportedJSON(pasteText)
                        showPasteSheet = false
                        pasteText = ""
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private var biometricSummaryLine: String {
        var parts: [String] = []
        if let age = store.userProfile.effectiveAge() {
            parts.append("\(age) yrs")
        }
        if let height = store.userProfile.heightCm, height > 0 {
            parts.append(UnitConverter.formatHeight(height, unit: store.unitPreferences.length))
        }
        let weight = store.userProfile.currentWeightKg ?? store.appData.bodyweight.first?.weightKg
        if let weight, weight > 0 {
            parts.append(UnitConverter.formatWeightWithUnit(weight, unit: store.unitPreferences.weight))
        }
        return parts.isEmpty ? "Tap to set gender, age, height & weight" : parts.joined(separator: " · ")
    }

    private func handleAppleHealthSyncTap() async {
        let result = await store.syncFromAppleHealth()
        switch result {
        case .synced:
            feedback = (false, "Synced profile and activity data from Apple Health.")
        case .needsSettingsPermission:
            showHealthPermissionAlert = true
        case .missingEntitlement:
            showHealthEntitlementAlert = true
        case .unavailable:
            feedback = (true, "Apple Health is not available on this device.")
        case .failed(let message):
            feedback = (true, message)
        }
    }

    private func performCloudAuth() async {
        authBusy = true
        defer { authBusy = false }
        do {
            if authMode == .login {
                try await store.signIn(email: email, password: password)
                feedback = (false, "Signed in as \(email.trimmingCharacters(in: .whitespacesAndNewlines)). Cloud sync active.")
            } else {
                try await store.registerAndUpload(email: email, password: password)
                feedback = (false, "Account created and local data uploaded to cloud.")
            }
            password = ""
        } catch {
            feedback = (true, FirebaseSyncService.friendlyAuthError(error))
        }
    }

    private func performManualSync() async {
        syncBusy = true
        defer { syncBusy = false }
        do {
            try await store.pushManualSync()
            feedback = (false, "Synced \(store.appData.workouts.count) workouts and \(store.appData.bodyweight.count) weigh-ins to cloud.")
        } catch {
            feedback = (true, "Could not reach cloud right now—changes are queued locally.")
        }
    }

    private func exportJSON() {
        do {
            let json = try AppDataValidator.serializeBackupJSON(store.appData)
            backupDocument = JSONBackupDocument(text: json)
            showExportSheet = true
        } catch {
            feedback = (true, "Failed to serialize backup JSON.")
        }
    }

    private func copyJSONToClipboard() {
        do {
            let json = try AppDataValidator.serializeBackupJSON(store.appData)
            UIPasteboard.general.string = json
            copiedBackup = true
            feedback = (false, "Copied full backup JSON to clipboard.")
            Task {
                try? await Task.sleep(for: .seconds(2))
                copiedBackup = false
            }
        } catch {
            feedback = (true, "Failed to copy backup JSON.")
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let raw = try String(contentsOf: url, encoding: .utf8)
                processImportedJSON(raw)
            } catch {
                feedback = (true, "Failed to read selected JSON file.")
            }
        case .failure(let err):
            feedback = (true, err.localizedDescription)
        }
    }

    private func processImportedJSON(_ raw: String) {
        switch AppDataValidator.validateAndParse(raw) {
        case .success(let parsed):
            store.importAppData(parsed)
            feedback = (false, "Imported \(parsed.workouts.lengthDescription) and \(parsed.bodyweight.count) bodyweight entries.")
        case .failure(let err):
            feedback = (true, err.localizedDescription)
        }
    }
}

private extension Array where Element == WorkoutSession {
    var lengthDescription: String {
        "\(count) workout\(count == 1 ? "" : "s")"
    }
}
