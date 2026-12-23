import Foundation
import XCTest
@testable import FitTrack

private final class MockContentTransport: ContentUpdateTransport, @unchecked Sendable {
    var responses: [String: (Data, Int)] = [:]
    var requestedURLs: [URL] = []

    func fetchData(from url: URL, ignoreCache: Bool) async throws -> (Data, Int) {
        requestedURLs.append(url)
        if let hit = responses[url.lastPathComponent] {
            return hit
        }
        return (Data(), 404)
    }
}

final class ContentUpdateTests: XCTestCase {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FitTrackContentTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: dir)
        }
        return dir
    }

    private func makeDefaults() -> UserDefaults {
        let suite = "com.minh.fittrack.contenttests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        return defaults
    }

    private func makeManifest(
        version: Int,
        minAppVersion: String = "2.2.0",
        files: [String: Data]
    ) throws -> (ContentManifest, Data) {
        var entries: [String: ContentFileEntry] = [:]
        for (name, data) in files {
            entries[name] = ContentFileEntry(
                sha256: ContentBundleStore.sha256Hex(of: data),
                sizeBytes: data.count
            )
        }
        let manifest = ContentManifest(
            schemaVersion: 1,
            contentVersion: version,
            minAppVersion: minAppVersion,
            publishedAt: "2026-12-20T10:00:00Z",
            titleEN: "Update v\(version)",
            titleVI: "Cập nhật v\(version)",
            releaseNotesEN: "New guides and model tuning.",
            releaseNotesVI: "Hướng dẫn và cấu hình mới.",
            files: entries
        )
        return (manifest, try JSONEncoder().encode(manifest))
    }

    private func makeAllPayloadFiles(
        extraExercise: ExerciseDefinition? = nil,
        exerciseNamesVI: [String: String] = [:],
        l10nEN: [String: String] = [:],
        primaryModel: String = "gemini-test-ota"
    ) throws -> [String: Data] {
        var exercises = [
            ExerciseDefinition(
                id: "bench-press-barbell",
                name: "Bench Press (Barbell)",
                muscleGroup: .chest,
                equipment: "Barbell",
                kind: .strength
            )
        ]
        if let extraExercise {
            exercises.append(extraExercise)
        }
        let guides = ExerciseGuidesPayload(
            en: ["bench-press-barbell": ["Retract shoulders."]],
            vi: ["bench-press-barbell": ["Ép bả vai."]]
        )
        let programs: [WorkoutProgram] = []
        let mobility = MobilityPoolsPayload(warmup: [:], cooldown: [:])
        let aiConfig = AICoachConfigPayload(
            primaryModels: [ExerciseAIService.ModelSpec(model: primaryModel, thinkingLevel: "MINIMAL")],
            backupModels: [ExerciseAIService.ModelSpec(model: "gemini-backup", thinkingLevel: "LOW")]
        )
        let flags = FeatureFlagsPayload.defaults
        let l10n = L10nOverridesPayload(en: l10nEN, vi: [:])

        let enc = JSONEncoder()
        return [
            ContentBundleFileNames.exercises: try enc.encode(exercises),
            ContentBundleFileNames.exerciseNamesVI: try enc.encode(exerciseNamesVI),
            ContentBundleFileNames.exerciseGuides: try enc.encode(guides),
            ContentBundleFileNames.programs: try enc.encode(programs),
            ContentBundleFileNames.mobilityPools: try enc.encode(mobility),
            ContentBundleFileNames.aiCoachConfig: try enc.encode(aiConfig),
            ContentBundleFileNames.featureFlags: try enc.encode(flags),
            ContentBundleFileNames.l10nOverrides: try enc.encode(l10n),
        ]
    }

    @MainActor
    func testMinAppVersionGatingRequiresBinaryUpdate() async throws {
        let tempDir = try makeTempDir()
        let store = ContentBundleStore(baseDirectory: tempDir)
        let transport = MockContentTransport()
        let defaults = makeDefaults()

        let payloads = try makeAllPayloadFiles()
        let (_, manifestData) = try makeManifest(version: 5, minAppVersion: "9.9.0", files: payloads)
        transport.responses[ContentBundleFileNames.manifest] = (manifestData, 200)

        let service = ContentUpdateService(
            baseURL: URL(string: "https://example.com/content/")!,
            store: store,
            transport: transport,
            defaults: defaults
        )

        await service.checkForUpdates(force: false)

        XCTAssertTrue(service.requiresAppStoreUpdate)
        XCTAssertFalse(service.isUpdateAvailable)
        XCTAssertFalse(service.shouldPresentPrompt)
    }

    @MainActor
    func testRemindLaterAndCancelSuppressPromptUntilHigherVersion() async throws {
        let tempDir = try makeTempDir()
        let store = ContentBundleStore(baseDirectory: tempDir)
        let transport = MockContentTransport()
        let defaults = makeDefaults()

        let baseVersion = store.activeContentVersion
        let nextVersion = baseVersion + 1
        let higherVersion = baseVersion + 2

        let payloads = try makeAllPayloadFiles()
        let (_, nextData) = try makeManifest(version: nextVersion, minAppVersion: "1.0.0", files: payloads)
        transport.responses[ContentBundleFileNames.manifest] = (nextData, 200)

        let service = ContentUpdateService(
            baseURL: URL(string: "https://example.com/content/")!,
            store: store,
            transport: transport,
            defaults: defaults
        )

        await service.checkForUpdates(force: false)
        XCTAssertTrue(service.shouldPresentPrompt)

        service.remindLater()
        XCTAssertFalse(service.shouldPresentPrompt)

        // Check again immediately (force: false won't re-fetch due to throttle, so test cancel on fresh instance with same defaults)
        let service2 = ContentUpdateService(
            baseURL: URL(string: "https://example.com/content/")!,
            store: store,
            transport: transport,
            defaults: makeDefaults()
        )
        await service2.checkForUpdates(force: false)
        XCTAssertTrue(service2.shouldPresentPrompt)
        service2.cancelUpdate()
        XCTAssertFalse(service2.shouldPresentPrompt)

        // Higher version should prompt again even though nextVersion was skipped
        let (_, higherData) = try makeManifest(version: higherVersion, minAppVersion: "1.0.0", files: payloads)
        transport.responses[ContentBundleFileNames.manifest] = (higherData, 200)
        await service2.checkForUpdates(force: true)
        XCTAssertTrue(service2.shouldPresentPrompt)
        XCTAssertEqual(service2.availableManifest?.contentVersion, higherVersion)
    }

    @MainActor
    func testDeltaDownloadOnlyFetchesChangedFiles() async throws {
        let tempDir = try makeTempDir()
        let store = ContentBundleStore(baseDirectory: tempDir)
        let transport = MockContentTransport()
        let defaults = makeDefaults()

        let v1Files = try makeAllPayloadFiles(primaryModel: "gemini-v1")
        let (v1Manifest, v1ManifestData) = try makeManifest(version: 2, minAppVersion: "1.0.0", files: v1Files)
        transport.responses[ContentBundleFileNames.manifest] = (v1ManifestData, 200)
        for (name, data) in v1Files {
            transport.responses[name] = (data, 200)
        }

        let service = ContentUpdateService(
            baseURL: URL(string: "https://example.com/content/")!,
            store: store,
            transport: transport,
            defaults: defaults
        )

        await service.performBackgroundDownloadAndApply(manifest: v1Manifest)
        XCTAssertEqual(service.activeContentVersion, 2)
        XCTAssertEqual(service.activeContentSource, .ota)
        XCTAssertEqual(store.aiCoachConfig?.primaryModels.first?.model, "gemini-v1")

        // Now change only ai_coach_config.json for v3
        transport.requestedURLs.removeAll()
        var v2Files = v1Files
        let newAIConfig = AICoachConfigPayload(
            primaryModels: [ExerciseAIService.ModelSpec(model: "gemini-v2", thinkingLevel: "LOW")],
            backupModels: [ExerciseAIService.ModelSpec(model: "gemini-backup", thinkingLevel: "LOW")]
        )
        v2Files[ContentBundleFileNames.aiCoachConfig] = try JSONEncoder().encode(newAIConfig)
        let (v2Manifest, _) = try makeManifest(version: 3, minAppVersion: "1.0.0", files: v2Files)
        transport.responses[ContentBundleFileNames.aiCoachConfig] = (v2Files[ContentBundleFileNames.aiCoachConfig]!, 200)

        await service.performBackgroundDownloadAndApply(manifest: v2Manifest)

        XCTAssertEqual(transport.requestedURLs.map(\.lastPathComponent), [ContentBundleFileNames.aiCoachConfig])
        XCTAssertEqual(service.activeContentVersion, 3)
        XCTAssertEqual(store.aiCoachConfig?.primaryModels.first?.model, "gemini-v2")
    }

    @MainActor
    func testDigestMismatchRejectsAndQuarantinesWithoutCorruptingActive() async throws {
        let tempDir = try makeTempDir()
        let store = ContentBundleStore(baseDirectory: tempDir)
        let transport = MockContentTransport()
        let defaults = makeDefaults()

        let validFiles = try makeAllPayloadFiles(primaryModel: "gemini-good")
        let (v2Manifest, _) = try makeManifest(version: 2, minAppVersion: "1.0.0", files: validFiles)
        for (name, data) in validFiles {
            transport.responses[name] = (data, 200)
        }

        let service = ContentUpdateService(
            baseURL: URL(string: "https://example.com/content/")!,
            store: store,
            transport: transport,
            defaults: defaults
        )
        await service.performBackgroundDownloadAndApply(manifest: v2Manifest)
        XCTAssertEqual(service.activeContentVersion, 2)

        // Serve corrupted bytes for v3
        var badFiles = validFiles
        badFiles[ContentBundleFileNames.featureFlags] = Data("{\"corrupt\": true}".utf8)
        let (v3Manifest, _) = try makeManifest(version: 3, minAppVersion: "1.0.0", files: badFiles)
        // Return mismatched bytes!
        transport.responses[ContentBundleFileNames.featureFlags] = (Data("TAMPERED".utf8), 200)

        await service.performBackgroundDownloadAndApply(manifest: v3Manifest)

        if case .failed = service.downloadState {
            // expected
        } else {
            XCTFail("Expected failed state on digest mismatch, got \(service.downloadState)")
        }
        XCTAssertEqual(service.activeContentVersion, 2)
        XCTAssertEqual(store.aiCoachConfig?.primaryModels.first?.model, "gemini-good")
        XCTAssertGreaterThanOrEqual(store.quarantineCount(), 1)
    }

    @MainActor
    func testCorruptActiveDirectoryRecoversFromBackup() throws {
        let tempDir = try makeTempDir()
        let store = ContentBundleStore(baseDirectory: tempDir)

        let v2Files = try makeAllPayloadFiles(primaryModel: "gemini-v2-backup")
        let (v2Manifest, _) = try makeManifest(version: 2, minAppVersion: "1.0.0", files: v2Files)
        let stage1 = try store.prepareCleanStagingDirectory()
        for (name, data) in v2Files {
            try data.write(to: stage1.appendingPathComponent(name))
        }
        _ = try store.activateStagedBundle(manifest: v2Manifest, stagingDirectory: stage1)

        let v3Files = try makeAllPayloadFiles(primaryModel: "gemini-v3-active")
        let (v3Manifest, _) = try makeManifest(version: 3, minAppVersion: "1.0.0", files: v3Files)
        let stage2 = try store.prepareCleanStagingDirectory()
        for (name, data) in v3Files {
            try data.write(to: stage2.appendingPathComponent(name))
        }
        _ = try store.activateStagedBundle(manifest: v3Manifest, stagingDirectory: stage2)

        // Corrupt Active/manifest.json
        try Data("NOT JSON".utf8).write(to: store.activeDirectory.appendingPathComponent(ContentBundleFileNames.manifest))

        // Re-open store: should quarantine Active and recover v2 from Backup
        let recoveredStore = ContentBundleStore(baseDirectory: tempDir)
        XCTAssertEqual(recoveredStore.activeContentVersion, 2)
        XCTAssertEqual(recoveredStore.activeContentSource, .ota)
        XCTAssertEqual(recoveredStore.aiCoachConfig?.primaryModels.first?.model, "gemini-v2-backup")
        XCTAssertGreaterThanOrEqual(recoveredStore.quarantineCount(), 1)
    }

    @MainActor
    func testResetToBuiltInClearsOTAAndReloadsDefaults() async throws {
        let tempDir = try makeTempDir()
        let store = ContentBundleStore(baseDirectory: tempDir)
        let transport = MockContentTransport()
        let defaults = makeDefaults()

        let files = try makeAllPayloadFiles(l10nEN: ["Home": "OTA Home"])
        let (manifest, _) = try makeManifest(version: 4, minAppVersion: "1.0.0", files: files)
        for (name, data) in files {
            transport.responses[name] = (data, 200)
        }

        let service = ContentUpdateService(
            baseURL: URL(string: "https://example.com/content/")!,
            store: store,
            transport: transport,
            defaults: defaults
        )
        await service.performBackgroundDownloadAndApply(manifest: manifest)
        XCTAssertEqual(store.localizedOverride(forKey: "Home", languageCode: "en"), "OTA Home")

        service.resetToBuiltIn()
        XCTAssertEqual(service.activeContentSource, .builtIn)
        XCTAssertNil(store.localizedOverride(forKey: "Home", languageCode: "en"))
    }

    @MainActor
    func testOTAExerciseNamesVIOverridesCompiledFallback() async throws {
        let tempDir = try makeTempDir()
        let store = ContentBundleStore(baseDirectory: tempDir)
        let transport = MockContentTransport()
        let defaults = makeDefaults()

        let expectedBuiltIn = store.exerciseNamesVI?["bench-press-barbell"]
            ?? ExerciseLocalization.vietnameseNamesByID["bench-press-barbell"]
        let otaOverride = "OTA Đẩy ngực test"
        let nextVersion = store.activeContentVersion + 1

        let files = try makeAllPayloadFiles(
            exerciseNamesVI: ["bench-press-barbell": otaOverride]
        )
        let (manifest, _) = try makeManifest(version: nextVersion, minAppVersion: "1.0.0", files: files)
        for (name, data) in files {
            transport.responses[name] = (data, 200)
        }

        let service = ContentUpdateService(
            baseURL: URL(string: "https://example.com/content/")!,
            store: store,
            transport: transport,
            defaults: defaults
        )
        await service.performBackgroundDownloadAndApply(manifest: manifest)
        XCTAssertEqual(
            ExerciseLocalization.resolveVietnameseName(forExerciseId: "bench-press-barbell", store: store),
            otaOverride
        )

        service.resetToBuiltIn()
        XCTAssertEqual(service.activeContentSource, .builtIn)
        XCTAssertEqual(
            ExerciseLocalization.resolveVietnameseName(forExerciseId: "bench-press-barbell", store: store),
            expectedBuiltIn
        )
        XCTAssertNotEqual(
            ExerciseLocalization.resolveVietnameseName(forExerciseId: "bench-press-barbell", store: store),
            otaOverride
        )
    }
}
