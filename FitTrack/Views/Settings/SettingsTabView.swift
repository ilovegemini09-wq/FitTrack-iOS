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
        public var displayTitle: String { L10n.string(rawValue) }
    }

    @State private var authMode: AuthMode = .login
    @State private var email = ""
    @State private var password = ""
    @State private var authBusy = false
    @State private var syncBusy = false

    @State private var showUnitsSheet = false
    @State private var showProfileSheet = false
    @State private var showRetakeSurvey = false
    @State private var showInjurySheet = false
    @State private var showCloudAuthForm = false
    @State private var showHealthPermissionAlert = false
    @State private var showHealthEntitlementAlert = false
    @State private var showMotionPermissionAlert = false
    @State private var showExportSheet = false
    @State private var showImportPicker = false
    @State private var showPasteSheet = false
    @State private var pasteText = ""
    @State private var backupDocument = JSONBackupDocument(text: "")
    @State private var confirmResetAlert = false
    @State private var confirmSignOutWithPendingAlert = false
    @State private var feedback: (isError: Bool, text: String)?
    @State private var copiedBackup = false

    @State private var versionTapCount = 0
    @State private var showDiagnostics = false
    @State private var showUpdateOptions = false
    @State private var copiedSourceURL = false

    public init() {}

    public var body: some View {
        NavigationStack {
            attachAlertsAndDialogs(
                attachSheetsAndFileHandlers(
                    settingsList
                        .navigationTitle("Settings")
                        .navigationBarTitleDisplayMode(.large)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                ModalCloseButton("Done") {
                                    dismiss()
                                }
                            }
                        }
                )
            )
        }
    }

    @ViewBuilder
    private var settingsList: some View {
        List {
            if let feedback {
                Section {
                    HStack(spacing: 8) {
                        Image(systemName: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(feedback.isError ? .red : AppTheme.tealCyan)
                        Text(feedback.text)
                            .font(.subheadline.weight(.medium))
                    }
                }
            }

            profileAndSyncSection

            // SECTION 2: PREFERENCES
            Section("Preferences") {
                    Picker(selection: Binding(
                        get: { store.appearance },
                        set: { store.appearance = $0 }
                    )) {
                        ForEach(AppAppearance.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    } label: {
                        Label("Appearance", systemImage: "circle.lefthalf.filled")
                    }

                    Picker(selection: Binding(
                        get: { store.appLanguage },
                        set: { store.appLanguage = $0 }
                    )) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    } label: {
                        Label("Language", systemImage: "globe")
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

                    Toggle(isOn: Binding(
                        get: { store.workoutMusic.isBarEnabled },
                        set: { store.workoutMusic.isBarEnabled = $0 }
                    )) {
                        Label("Workout Music Bar", systemImage: "music.note")
                    }

                    Button {
                        showUnitsSheet = true
                    } label: {
                        HStack {
                            Label("Units", systemImage: "scalemass.fill")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(store.unitPreferences.summaryLabel)
                                .font(.body)
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }

                    Toggle(isOn: Binding(
                        get: { store.crashReporting.isEnabled },
                        set: { store.crashReporting.setEnabled($0) }
                    )) {
                        Label("Share Crash & Error Reports", systemImage: "ladybug.fill")
                    }
                }

                // SECTION 3: ON-DEVICE BACKUPS & RESET
                Section {
                    LabeledContent {
                        Text("\(store.appData.workouts.count) workouts · \(store.appData.bodyweight.count) weigh-ins")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    } label: {
                        Label("Stored Data", systemImage: "externaldrive.fill")
                    }

                    Button {
                        exportJSON()
                    } label: {
                        Label("Export JSON Backup", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        copyJSONToClipboard()
                    } label: {
                        Label(copiedBackup ? L10n.string("Copied Backup JSON!") : L10n.string("Copy Backup JSON"), systemImage: copiedBackup ? "checkmark" : "doc.on.doc")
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
                    LabeledContent {
                        Text(store.updateChecker.installedDisplayVersion)
                            .font(.body)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    } label: {
                        Label("Installed", systemImage: "app.badge")
                    }

                    LabeledContent {
                        Text(store.contentUpdater.activeDisplayLabel)
                            .font(.body)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    } label: {
                        Label("Content Bundle", systemImage: "shippingbox.fill")
                    }

                    if store.contentUpdater.isUpdateAvailable, let manifest = store.contentUpdater.availableManifest {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(L10n.format("Content v%lld", manifest.contentVersion))
                                    .font(.headline)
                                    .monospacedDigit()
                                    .foregroundStyle(AppTheme.electricBlue)
                                Spacer()
                                Text("Quick Update")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(AppTheme.electricBlue)
                                    .clipShape(Capsule())
                            }

                            let notes = manifest.localizedReleaseNotes(locale: store.resolvedLocale)
                            if !notes.isEmpty {
                                Text(notes)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(4)
                            }
                        }
                        .padding(.vertical, 2)

                        Button {
                            store.contentUpdater.startBackgroundUpdate()
                        } label: {
                            Label(
                                store.contentUpdater.isDownloadingOrApplying
                                    ? L10n.string("Updating Content…")
                                    : L10n.string("Update Content Now"),
                                systemImage: "arrow.down.circle.fill"
                            )
                        }
                        .disabled(store.contentUpdater.isDownloadingOrApplying)
                    }

                    if store.updateChecker.isUpdateAvailable, let release = store.updateChecker.latestRelease {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Latest: \(release.shortLabel)")
                                    .font(.headline)
                                    .foregroundStyle(AppTheme.coralOrange)
                                Spacer()
                                Text("Update Available")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(AppTheme.coralOrange)
                                    .clipShape(Capsule())
                            }

                            if !release.releaseNotes.isEmpty {
                                Text(release.releaseNotes)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(5)
                            }
                        }
                        .padding(.vertical, 2)

                        updateNowButton
                    }

                    Button {
                        Task {
                            async let bin: Void = store.updateChecker.checkForUpdates(force: true)
                            async let ota: Void = store.contentUpdater.checkForUpdates(force: true)
                            _ = await (bin, ota)
                        }
                    } label: {
                        let checking = store.updateChecker.isChecking || store.contentUpdater.isChecking
                        HStack {
                            Label(
                                checking ? L10n.string("Checking...") : L10n.string("Check for Updates"),
                                systemImage: "arrow.clockwise"
                            )
                            if checking {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(store.updateChecker.isChecking || store.contentUpdater.isChecking)

                    if let status = store.updateChecker.statusMessage {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let otaStatus = store.contentUpdater.statusMessage {
                        Text(otaStatus)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if store.contentUpdater.activeContentSource == .ota {
                        Button(role: .destructive) {
                            store.contentUpdater.resetToBuiltIn()
                        } label: {
                            Label("Reset Content to Built-In", systemImage: "arrow.counterclockwise")
                        }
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
                                copiedSourceURL ? L10n.string("Copied SideStore Source URL!") : L10n.string("Copy SideStore / AltStore Source URL"),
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
                Section {
                    Button {
                        showDiagnostics = true
                    } label: {
                        HStack {
                            Label("Report a Bug & Error Logs", systemImage: "ladybug.fill")
                                .foregroundStyle(.primary)
                            Spacer()
                            if store.diagnostics.totalErrorCount > 0 {
                                Text("\(store.diagnostics.totalErrorCount)")
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(AppTheme.coralOrange)
                                    .clipShape(Capsule())
                            }
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }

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
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Text("\(store.updateChecker.installedDisplayVersion) · Offline-First Fitness Analytics")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                } header: {
                    Text("About")
                } footer: {
                    Text("Exercise database by MoveKit (movekit.com), licensed under CC BY 4.0")
                }
        }
    }

    @ViewBuilder
    private var profileAndSyncSection: some View {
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
                            .font(.headline)
                            .foregroundStyle(.primary)

                        Text(biometricSummaryLine)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        HStack(spacing: 5) {
                            Image(systemName: cloudStatusIconName)
                                .font(.caption2)
                                .foregroundStyle(cloudStatusColor)
                            Text(cloudStatusText)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(cloudStatusColor)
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

            Button {
                showRetakeSurvey = true
            } label: {
                HStack(spacing: 12) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Retake Fitness Survey")
                                .font(.body)
                                .foregroundStyle(.primary)
                            Text("Find a fresh recommended plan without losing your history")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "sparkles")
                            .foregroundStyle(AppTheme.electricBlue)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)

            Button {
                showInjurySheet = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "bandage.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(store.injuryProfile.isActive ? Color(hex: 0xF59E0B) : AppTheme.tealCyan)
                        .frame(width: 30, height: 30)
                        .background((store.injuryProfile.isActive ? Color(hex: 0xF59E0B) : AppTheme.tealCyan).opacity(0.12))
                        .clipShape(Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Injuries & Recovery")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(
                            store.injuryProfile.isActive
                                ? store.injuryProfile.shortBannerLabel(locale: store.resolvedLocale)
                                : L10n.string("No active injuries", locale: store.resolvedLocale)
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)

            if store.healthKit.shouldShowSyncButton {
                Button {
                    Task { await handleAppleHealthSyncTap() }
                } label: {
                    HStack(spacing: 10) {
                        Label(
                            store.healthKit.isSyncing ? L10n.string("Syncing Apple Health...") : L10n.string("Sync from Apple Health"),
                            systemImage: "heart.fill"
                        )
                        .foregroundStyle(AppTheme.coralOrange)
                        .font(.body)

                        Spacer()

                        if store.healthKit.isSyncing {
                            ProgressView()
                        }
                    }
                }
                .disabled(store.healthKit.isSyncing)
            }

            if store.pedometer.isStepCountingAvailable {
                motionAndStepsRow
            }

            cloudSyncRows
        } header: {
            Text("Profile & Sync")
        }
    }

    @ViewBuilder
    private var cloudSyncRows: some View {
        if !store.isFirebaseConfigured {
            Text("Firebase is not configured in this build. Workouts are saved safely on this device.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if store.cloudUserUID != nil {
            Button {
                Task { await performManualSync() }
            } label: {
                HStack {
                    Label(
                        syncBusy ? L10n.string("Syncing...") : (store.hasPendingCloudSync ? L10n.string("Retry Sync") : L10n.string("Sync Now")),
                        systemImage: "arrow.triangle.2.circlepath"
                    )
                    if syncBusy {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(syncBusy)

            if case .error(let errMsg) = store.syncStatus {
                Text(errMsg)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Button("Sign Out", role: .destructive) {
                if store.hasPendingCloudSync {
                    confirmSignOutWithPendingAlert = true
                } else {
                    performSignOut()
                }
            }
        } else {
            DisclosureGroup("Sign In / Cloud Sync", isExpanded: $showCloudAuthForm) {
                Picker("Auth Mode", selection: $authMode) {
                    ForEach(AuthMode.allCases) { m in
                        Text(m.displayTitle).tag(m)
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
    }

    private func attachSheetsAndFileHandlers<Content: View>(_ content: Content) -> some View {
        content
            .sheet(isPresented: $showProfileSheet) {
                PersonalProfileSheet()
            }
            .sheet(isPresented: $showRetakeSurvey) {
                OnboardingFlowView(mode: .retake) {
                    feedback = (false, L10n.string("Updated your recommended plan and goals.", locale: store.resolvedLocale))
                }
                .environment(store)
                .environment(\.locale, store.resolvedLocale)
            }
            .sheet(isPresented: $showInjurySheet) {
                InjuryRecoverySheet()
                    .environment(store)
                    .environment(\.locale, store.resolvedLocale)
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
                    feedback = (false, L10n.format("Exported %lld workouts.", store.appData.workouts.count))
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
    }

    private func attachAlertsAndDialogs<Content: View>(_ content: Content) -> some View {
        content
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
                if store.pedometer.isStepCountingAvailable && store.pedometer.authorizationStatus != .authorized {
                    Button("Enable Motion & Steps") {
                        Task { await handleMotionSyncTap() }
                    }
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text("FitTrack's IPA includes the HealthKit entitlement, which works with TrollStore or a paid Apple Developer account. Free Apple ID sideloading (SideStore / AltStore) strips HealthKit during signing. Enable Motion & Steps to track daily steps, distance, and floors climbed with zero special entitlements.")
            }
            .alert("Motion & Fitness Access Needed", isPresented: $showMotionPermissionAlert) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Allow Motion & Fitness access in Settings → Privacy & Security → Motion & Fitness → FitTrack to track steps, distance, and floors climbed.")
            }
            .alert("Clear All Local Data?", isPresented: $confirmResetAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Confirm Clear", role: .destructive) {
                    store.clearAllLocalData()
                    feedback = (false, L10n.string("Cleared all local workouts, weigh-ins, and measurements."))
                }
            } message: {
                Text("This permanently erases all locally stored workouts, weigh-ins, and measurements on this device.")
            }
            .alert("Unsynced Changes", isPresented: $confirmSignOutWithPendingAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Sign Out", role: .destructive) {
                    performSignOut()
                }
            } message: {
                Text("You have local changes that haven't been uploaded to the cloud yet. Signing out keeps your data safe on this device, but it won't sync until you sign back in.")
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
                    feedback = (false, L10n.string("Copied SideStore / AltStore source URL."))
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Choose how to install \(store.updateChecker.latestRelease?.shortLabel ?? L10n.string("the latest build")). If AltStore/SideStore still shows Open, pull down on Browse or My Apps to refresh sources.")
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
                    ModalCloseButton("Cancel") { showPasteSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ModalConfirmButton("Restore") {
                        processImportedJSON(pasteText)
                        showPasteSheet = false
                        pasteText = ""
                    }
                }
            }
        }
    }

    private var biometricSummaryLine: String {
        var parts: [String] = []
        if let age = store.userProfile.effectiveAge() {
            parts.append(L10n.format("%lld yrs", age))
        }
        if let height = store.userProfile.heightCm, height > 0 {
            parts.append(UnitConverter.formatHeight(height, unit: store.unitPreferences.length))
        }
        let weight = store.userProfile.currentWeightKg ?? store.appData.bodyweight.first?.weightKg
        if let weight, weight > 0 {
            parts.append(UnitConverter.formatWeightWithUnit(weight, unit: store.unitPreferences.weight))
        }
        return parts.isEmpty ? L10n.string("Tap to set gender, age, height & weight") : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var updateNowButton: some View {
        if #available(iOS 26.0, *) {
            Button {
                showUpdateOptions = true
            } label: {
                Label("Update Now", systemImage: "arrow.down.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
            }
            .buttonStyle(.glassProminent)
            .tint(AppTheme.coralOrange)
        } else {
            Button {
                showUpdateOptions = true
            } label: {
                Label("Update Now", systemImage: "arrow.down.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(AppTheme.coralOrange)
        }
    }

    @ViewBuilder
    private var motionAndStepsRow: some View {
        let status = store.pedometer.authorizationStatus
        let isSyncing = store.pedometer.isSyncing
        let isDenied = (status == .denied || status == .restricted)
        let isAuthorized = (status == .authorized)

        Button {
            if isDenied {
                showMotionPermissionAlert = true
            } else {
                Task { await handleMotionSyncTap() }
            }
        } label: {
            HStack(spacing: 10) {
                Label {
                    if isSyncing {
                        Text("Syncing Motion & Steps...")
                    } else if isAuthorized {
                        Text("Motion & Steps")
                    } else if isDenied {
                        Text("Motion & Fitness Access Needed")
                    } else {
                        Text("Enable Motion & Steps")
                    }
                } icon: {
                    Image(systemName: "figure.walk.motion")
                }
                .foregroundStyle(isDenied ? .orange : (isAuthorized ? AppTheme.tealCyan : AppTheme.skyAccent))
                .font(.body)

                Spacer()

                if isSyncing {
                    ProgressView()
                } else if isAuthorized {
                    Text(
                        store.pedometer.storedDaysCount > 0
                            ? L10n.format("Active · %lldd", store.pedometer.storedDaysCount)
                            : L10n.string("Active")
                    )
                    .font(.body)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
            }
        }
        .disabled(isSyncing)
    }

    private func handleAppleHealthSyncTap() async {
        let result = await store.syncFromAppleHealth()
        switch result {
        case .synced:
            feedback = (false, L10n.string("Synced profile and activity data from Apple Health."))
        case .needsSettingsPermission:
            showHealthPermissionAlert = true
        case .missingEntitlement:
            showHealthEntitlementAlert = true
        case .unavailable:
            feedback = (true, L10n.string("Apple Health is not available on this device."))
        case .failed(let message):
            feedback = (true, message)
        }
    }

    private func handleMotionSyncTap() async {
        let result = await store.syncFromPedometer()
        switch result {
        case .synced:
            let todaySteps = Int((store.pedometer.todayRecord()?.steps ?? 0).rounded())
            if todaySteps > 0 {
                feedback = (false, L10n.format("Synced Motion & Steps (%@ steps today).", UnitConverter.formatInteger(Double(todaySteps))))
            } else {
                feedback = (false, L10n.string("Motion & Steps enabled and synced."))
            }
        case .needsSettingsPermission:
            showMotionPermissionAlert = true
        case .unavailable:
            feedback = (true, L10n.string("Motion & Fitness step counting is not available on this device."))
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
                feedback = (false, L10n.format("Signed in as %@. Cloud sync active.", email.trimmingCharacters(in: .whitespacesAndNewlines)))
            } else {
                try await store.registerAndUpload(email: email, password: password)
                feedback = (false, L10n.string("Account created and local data uploaded to cloud."))
            }
            password = ""
        } catch {
            feedback = (true, FirebaseSyncService.friendlyAuthError(error))
        }
    }

    private var cloudStatusIconName: String {
        guard store.cloudUserUID != nil else { return "icloud.slash" }
        switch store.syncStatus {
        case .synced:
            return "icloud.fill"
        case .syncing:
            return "arrow.triangle.2.circlepath"
        case .pendingOffline:
            return "icloud.and.arrow.up"
        case .error:
            return "exclamationmark.icloud.fill"
        case .signedOut, .disabled:
            return "icloud.slash"
        }
    }

    private var cloudStatusColor: Color {
        guard store.cloudUserUID != nil else { return .secondary }
        switch store.syncStatus {
        case .synced:
            return AppTheme.tealCyan
        case .syncing:
            return AppTheme.electricBlue
        case .pendingOffline:
            return Color(hex: 0xF59E0B)
        case .error:
            return .red
        case .signedOut, .disabled:
            return .secondary
        }
    }

    private var cloudStatusText: String {
        guard store.cloudUserUID != nil else { return L10n.string("Local Only") }
        switch store.syncStatus {
        case .synced:
            return store.cloudUserEmail ?? L10n.string("Cloud Sync Connected")
        case .syncing:
            return L10n.string("Syncing...")
        case .pendingOffline:
            return L10n.string("Unsynced changes queued")
        case .error:
            return L10n.string("Sync issue — tap Sync Now to retry")
        case .signedOut, .disabled:
            return L10n.string("Local Only")
        }
    }

    private func performSignOut() {
        do {
            try store.signOut()
            feedback = (false, L10n.string("Signed out. Local data remains on this device."))
        } catch {
            feedback = (true, L10n.string("Failed to sign out."))
        }
    }

    private func performManualSync() async {
        syncBusy = true
        defer { syncBusy = false }
        do {
            try await store.pushManualSync()
            feedback = (false, L10n.format("Synced %lld workouts and %lld weigh-ins to cloud.", store.appData.workouts.count, store.appData.bodyweight.count))
        } catch let err as CloudSyncError {
            feedback = (true, err.localizedDescription)
        } catch {
            feedback = (true, L10n.string("Could not reach cloud right now—changes are queued locally."))
        }
    }

    private func exportJSON() {
        do {
            let json = try AppDataValidator.serializeBackupJSON(store.appData)
            backupDocument = JSONBackupDocument(text: json)
            showExportSheet = true
        } catch {
            feedback = (true, L10n.string("Failed to serialize backup JSON."))
        }
    }

    private func copyJSONToClipboard() {
        do {
            let json = try AppDataValidator.serializeBackupJSON(store.appData)
            UIPasteboard.general.string = json
            copiedBackup = true
            feedback = (false, L10n.string("Copied full backup JSON to clipboard."))
            Task {
                try? await Task.sleep(for: .seconds(2))
                copiedBackup = false
            }
        } catch {
            feedback = (true, L10n.string("Failed to copy backup JSON."))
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
                feedback = (true, L10n.string("Failed to read selected JSON file."))
            }
        case .failure(let err):
            feedback = (true, err.localizedDescription)
        }
    }

    private func processImportedJSON(_ raw: String) {
        switch AppDataValidator.validateAndParse(raw) {
        case .success(let parsed):
            store.importAppData(parsed)
            feedback = (false, L10n.format("Imported %lld workouts and %lld bodyweight entries.", parsed.workouts.count, parsed.bodyweight.count))
        case .failure(let err):
            feedback = (true, err.localizedDescription)
        }
    }
}
