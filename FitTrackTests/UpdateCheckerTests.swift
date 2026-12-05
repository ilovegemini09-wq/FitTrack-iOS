import XCTest
@testable import FitTrack

final class UpdateCheckerTests: XCTestCase {
    func testVersionComparatorParsesTagsAndComparesBuilds() {
        let parsed1 = AppVersionComparator.parseTag("v2.2.0-b15")
        XCTAssertEqual(parsed1.semantic, [2, 2, 0])
        XCTAssertEqual(parsed1.build, 15)

        let parsed2 = AppVersionComparator.parseTag("v1.0.12")
        XCTAssertEqual(parsed2.semantic, [1, 0, 12])
        XCTAssertNil(parsed2.build)

        // Newer semantic version
        XCTAssertTrue(AppVersionComparator.isNewer(remoteTag: "v2.3.0-b1", installedVersion: "2.2.0", installedBuild: "20"))
        // Same semantic version, newer build number
        XCTAssertTrue(AppVersionComparator.isNewer(remoteTag: "v2.2.0-b15", installedVersion: "2.2.0", installedBuild: "14"))
        // Identical version & build -> not newer
        XCTAssertFalse(AppVersionComparator.isNewer(remoteTag: "v2.2.0-b15", installedVersion: "2.2.0", installedBuild: "15"))
        // Older build -> not newer
        XCTAssertFalse(AppVersionComparator.isNewer(remoteTag: "v2.2.0-b10", installedVersion: "2.2.0", installedBuild: "15"))
        // Older semantic version -> not newer
        XCTAssertFalse(AppVersionComparator.isNewer(remoteTag: "v2.1.9-b99", installedVersion: "2.2.0", installedBuild: "1"))
    }

    func testThrottleWindow() {
        let now = Date()
        XCTAssertFalse(AppVersionComparator.shouldThrottleCheck(lastChecked: nil, now: now))
        XCTAssertTrue(AppVersionComparator.shouldThrottleCheck(lastChecked: now.addingTimeInterval(-3600), now: now))
        XCTAssertFalse(AppVersionComparator.shouldThrottleCheck(lastChecked: now.addingTimeInterval(-(6 * 3600 + 5)), now: now))
    }

    func testParseGitHubReleaseJSON() throws {
        let json = """
        {
          "tag_name": "v2.2.0-b42",
          "name": "FitTrack v2.2.0-b42",
          "body": "- Added Update Checker\\n- Added SideStore source.json",
          "html_url": "https://github.com/ilovegemini09-wq/FitTrack-iOS/releases/tag/v2.2.0-b42",
          "published_at": "2026-12-05T10:00:00Z",
          "assets": [
            {
              "name": "FitTrack-unsigned.ipa",
              "browser_download_url": "https://github.com/ilovegemini09-wq/FitTrack-iOS/releases/download/v2.2.0-b42/FitTrack-unsigned.ipa",
              "size": 12345678
            }
          ]
        }
        """

        let info = try AppVersionComparator.parseGitHubReleaseJSON(Data(json.utf8))
        XCTAssertEqual(info.tagName, "v2.2.0-b42")
        XCTAssertEqual(info.displayVersion, "2.2.0")
        XCTAssertEqual(info.buildNumber, 42)
        XCTAssertEqual(info.shortLabel, "v2.2.0 · Build 42")
        XCTAssertEqual(info.assetSizeBytes, 12345678)
        XCTAssertEqual(
            info.ipaDownloadURL.absoluteString,
            "https://github.com/ilovegemini09-wq/FitTrack-iOS/releases/download/v2.2.0-b42/FitTrack-unsigned.ipa"
        )
    }
}
