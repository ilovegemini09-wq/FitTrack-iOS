import XCTest
@testable import FitTrack

final class LocalizationTests: XCTestCase {
    private var previousLanguageRaw: String?

    override func setUp() {
        super.setUp()
        previousLanguageRaw = UserDefaults.standard.string(forKey: StorageKeys.appLanguage)
    }

    override func tearDown() {
        if let previousLanguageRaw {
            UserDefaults.standard.set(previousLanguageRaw, forKey: StorageKeys.appLanguage)
        } else {
            UserDefaults.standard.removeObject(forKey: StorageKeys.appLanguage)
        }
        super.tearDown()
    }

    func testAppLanguagePersistenceRoundTrip() {
        let persistence = LocalPersistence()
        persistence.saveAppLanguage(.vietnamese)
        XCTAssertEqual(persistence.loadAppLanguage(), .vietnamese)

        persistence.saveAppLanguage(.english)
        XCTAssertEqual(persistence.loadAppLanguage(), .english)

        persistence.saveAppLanguage(.system)
        XCTAssertEqual(persistence.loadAppLanguage(), .system)
    }

    func testCompiledBundleLookupInEnglishAndVietnamese() {
        let en = Locale(identifier: "en")
        let vi = Locale(identifier: "vi")

        XCTAssertEqual(L10n.string("Home", locale: en), "Home")
        XCTAssertEqual(L10n.string("Home", locale: vi), "Trang chủ")
        XCTAssertEqual(L10n.string("Settings", locale: vi), "Cài đặt")
        XCTAssertEqual(L10n.string("Sets", locale: vi), "Hiệp")
        XCTAssertEqual(L10n.string("Volume", locale: vi), "Tổng khối lượng")
        XCTAssertEqual(L10n.format("%lld workouts", locale: vi, 5), "5 buổi tập")
    }

    func testModelEnumsPreserveRawValuesAndLocalizeDisplayNames() {
        let vi = Locale(identifier: "vi")

        XCTAssertEqual(MuscleGroup.chest.rawValue, "Chest")
        XCTAssertEqual(MuscleGroup.chest.localizedName(locale: vi), "Ngực")
        XCTAssertEqual(MuscleGroup.lats.rawValue, "Lats")
        XCTAssertEqual(MuscleGroup.lats.localizedName(locale: vi), "Xô")

        for group in MuscleGroup.allFilterGroups {
            let viName = group.localizedName(locale: vi)
            XCTAssertFalse(viName.isEmpty)
            if group != .cardio {
                XCTAssertNotEqual(viName, group.rawValue, "Missing Vietnamese translation for \(group.rawValue)")
            }
        }

        AppLocalization.setCurrentLanguage(.vietnamese)
        XCTAssertEqual(SetType.warmup.displayName, "Khởi động")
        XCTAssertEqual(ExerciseKind.strength.displayTitle, "Tạ & Số lần (Reps)")
        XCTAssertEqual(HomeBlockKind.steps.title, "Bước chân")
        XCTAssertEqual(BiologicalSexOption.male.displayName, "Nam")
        XCTAssertEqual(ActivityLevel.moderatelyActive.displayName, "Vận động vừa")
    }

    func testHybridExerciseNamesAndBilingualDiacriticInsensitiveSearch() {
        let vi = Locale(identifier: "vi")
        let en = Locale(identifier: "en")

        let pushUp = SeedData.defaultExercises.first { $0.id == "push-up" }!
        let running = SeedData.defaultExercises.first { $0.id == "outdoor-running" }!
        let bench = SeedData.defaultExercises.first { $0.id == "bench-press-barbell" }!

        XCTAssertEqual(ExerciseLocalization.localizedName(for: pushUp, locale: vi), "Chống đẩy")
        XCTAssertEqual(ExerciseLocalization.localizedName(for: pushUp, locale: en), "Push Up")
        XCTAssertEqual(ExerciseLocalization.localizedName(for: running, locale: vi), "Chạy bộ")
        XCTAssertEqual(ExerciseLocalization.localizedName(for: bench, locale: vi), "Bench Press (Barbell)")

        // Typing English in Vietnamese mode still finds Vietnamese-named exercises
        XCTAssertTrue(ExerciseLocalization.matchesSearch(running, query: "run"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(running, query: "running"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(running, query: "chay bo"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(pushUp, query: "chong day"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(bench, query: "nguc"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(bench, query: "ngực"))

        // New exercises & bilingual aliases
        let ropeHammer = SeedData.defaultExercises.first { $0.id == "hammer-curl-cable" }!
        let stairClimber = SeedData.defaultExercises.first { $0.id == "stair-climber" }!
        let kickback = SeedData.defaultExercises.first { $0.id == "cable-glute-kickback" }!
        let abduction = SeedData.defaultExercises.first { $0.id == "hip-abduction-machine" }!

        XCTAssertEqual(ExerciseLocalization.localizedName(for: stairClimber, locale: vi), "Leo cầu thang (Máy tập)")
        XCTAssertEqual(ExerciseLocalization.localizedName(for: kickback, locale: vi), "Đá mông dây cáp")
        XCTAssertTrue(ExerciseLocalization.matchesSearch(ropeHammer, query: "rope hammer"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(stairClimber, query: "stairmaster"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(stairClimber, query: "leo cau thang"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(kickback, query: "da mong"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(abduction, query: "banh dui"))

        let catCow = SeedData.defaultExercises.first { $0.id == "cat-cow" }!
        let chestStretch = SeedData.defaultExercises.first { $0.id == "doorway-chest-stretch" }!
        XCTAssertEqual(catCow.resolvedRole, .warmup)
        XCTAssertEqual(chestStretch.resolvedRole, .stretch)
        XCTAssertTrue(ExerciseLocalization.matchesSearch(catCow, query: "khoi dong"))
        XCTAssertTrue(ExerciseLocalization.matchesSearch(chestStretch, query: "gian co"))
    }

    func testVietnameseSlugGeneration() {
        XCTAssertEqual("Đẩy ngực dốc lên".slugifiedForExerciseID, "day-nguc-doc-len")
        XCTAssertEqual("  Kéo xà đơn (Đeo tạ)  ".slugifiedForExerciseID, "keo-xa-don-deo-ta")
    }

    func testAllBuiltInExercisesHaveVietnameseGuides() {
        XCTAssertEqual(SeedData.compiledDefaultExercises.count, 137)
        for ex in SeedData.compiledDefaultExercises {
            XCTAssertNotNil(ExerciseGuides.curatedGuides[ex.id], "Curated EN guide missing for \(ex.id)")
            XCTAssertNotNil(ExerciseGuides.curatedGuidesVI[ex.id], "Curated VI guide missing for \(ex.id)")
        }
        XCTAssertGreaterThan(SeedData.defaultExercises.count, 500)
        var seenIDs = Set<String>()
        for ex in SeedData.defaultExercises {
            XCTAssertTrue(seenIDs.insert(ex.id).inserted, "Duplicate exercise ID: \(ex.id)")
            XCTAssertNil(ex.youtubeUrl?.range(of: "movekit.com", options: .caseInsensitive), "MoveKit URL leaked on \(ex.id)")
            let enSteps = ExerciseGuides.instructions(for: ex, languageCode: "en")
            let viSteps = ExerciseGuides.instructions(for: ex, languageCode: "vi")
            XCTAssertFalse(enSteps.isEmpty, "English guide missing for \(ex.id)")
            XCTAssertFalse(viSteps.isEmpty, "Vietnamese guide missing for \(ex.id)")
            XCTAssertNotEqual(viSteps, enSteps, "Vietnamese guide not translated for \(ex.id)")
        }
    }

    func testMoveKitAliasesWorkInSearch() {
        guard let aliasMap = ContentBundleStore.shared.exerciseAliases,
              let (exerciseID, aliases) = aliasMap.sorted(by: { $0.key < $1.key }).first(where: { !$0.value.isEmpty }),
              let ex = SeedData.defaultExercises.first(where: { $0.id == exerciseID }) else {
            XCTFail("Expected non-empty ContentBundle exerciseAliases matching SeedData.defaultExercises")
            return
        }
        XCTAssertTrue(
            ExerciseLocalization.matchesSearch(ex, query: aliases[0]),
            "Expected alias '\(aliases[0])' to match exercise '\(ex.id)'"
        )
    }

    func testExerciseAIServiceSupportsVietnameseRequestsAndOfflineAnalysis() throws {
        let spec = ExerciseAIService.primaryModels[0]
        let geminiReq = try ExerciseAIService.makeGeminiRequest(
            exerciseName: "Đẩy ngực dốc lên tạ đơn",
            spec: spec,
            apiKey: "test-key",
            languageCode: "vi"
        )
        let bodyData = try XCTUnwrap(geminiReq.httpBody)
        let bodyStr = String(decoding: bodyData, as: UTF8.self)
        XCTAssertTrue(bodyStr.contains("natural Vietnamese"))
        XCTAssertTrue(bodyStr.contains("Chest, Front delts"))

        let proxyReq = try ExerciseAIService.makeProxyRequest(
            exerciseName: "Đẩy ngực dốc lên tạ đơn",
            url: URL(string: "https://example.com/ai")!,
            languageCode: "vi"
        )
        let proxyJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(proxyReq.httpBody)) as? [String: Any])
        XCTAssertEqual(proxyJSON["language"] as? String, "vi")

        let offlineVI = ExerciseAIService.offlineAnalyze(
            exerciseName: "Đẩy ngực tạ đơn một tay",
            languageCode: "vi"
        )
        XCTAssertEqual(offlineVI.primaryMuscle, .chest)
        XCTAssertEqual(offlineVI.equipment, "Dumbbell")
        XCTAssertTrue(offlineVI.isUnilateral)
        XCTAssertFalse(offlineVI.instructions.isEmpty)
        XCTAssertTrue(offlineVI.instructions[0].contains("Ép") || offlineVI.instructions[0].contains("tạ đơn"))

        // Parse Vietnamese step prefix & muscle fallback
        let aiJSON = """
        {
          "muscleGroup": "Ngực",
          "secondaryMuscles": ["Tay sau"],
          "kind": "strength",
          "equipment": "Dumbbell",
          "isUnilateral": false,
          "instructions": [
            "Bước 1: Nằm trên ghế phẳng và giữ tạ chắc chắn.",
            "Bước 2: Hạ tạ có kiểm soát xuống ngang ngực."
          ]
        }
        """
        let parsed = try ExerciseAIService.parseGeminiResponseJSON(aiJSON)
        XCTAssertEqual(parsed.primaryMuscle, .chest)
        XCTAssertEqual(parsed.secondaryMuscles, [.triceps])
        XCTAssertEqual(parsed.instructions[0], "Nằm trên ghế phẳng và giữ tạ chắc chắn.")
    }

    func testLocaleAwareDateAndIntegerFormatting() {
        let en = Locale(identifier: "en_US")
        let vi = Locale(identifier: "vi_VN")

        let enShort = DateKey.formatShort("2026-12-10", locale: en)
        let viShort = DateKey.formatShort("2026-12-10", locale: vi)
        XCTAssertNotEqual(enShort, viShort)

        XCTAssertEqual(UnitConverter.formatInteger(8500, locale: en), "8,500")
        XCTAssertEqual(UnitConverter.formatInteger(8500, locale: vi), "8.500")
    }
}
