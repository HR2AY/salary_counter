import XCTest
@testable import QuestCore

final class UpdateTests: XCTestCase {
    func testVersionComparison() {
        XCTAssertEqual(AppVersion("v1.1.0"), AppVersion("1.1"))
        XCTAssertLessThan(AppVersion("1.9.0")!, AppVersion("1.10.0")!)
        XCTAssertNil(AppVersion("windows-20261129-2043"))
        XCTAssertNil(AppVersion("1.2.0-beta"))
    }

    func testLatestMacReleaseSkipsWindowsAndPrereleases() throws {
        let data = Data(#"""
        [
          {"tag_name":"v2.0.0","draft":false,"prerelease":false,"assets":[{"name":"Windows.exe","browser_download_url":"https://github.com/HR2AY/salary_counter/releases/download/v2.0.0/Windows.exe"}]},
          {"tag_name":"v1.2.0","draft":false,"prerelease":true,"assets":[{"name":"PaycheckQuest-macOS-arm64.dmg","browser_download_url":"https://github.com/HR2AY/salary_counter/releases/download/v1.2.0/PaycheckQuest-macOS-arm64.dmg"}]},
          {"tag_name":"v1.1.0","draft":false,"prerelease":false,"assets":[{"name":"PaycheckQuest-macOS-arm64.dmg","browser_download_url":"https://github.com/HR2AY/salary_counter/releases/download/v1.1.0/PaycheckQuest-macOS-arm64.dmg"}]},
          {"tag_name":"v1.0.0","draft":false,"prerelease":false,"assets":[{"name":"PaycheckQuest-macOS-arm64.dmg","browser_download_url":"https://github.com/HR2AY/salary_counter/releases/download/v1.0.0/PaycheckQuest-macOS-arm64.dmg"}]}
        ]
        """#.utf8)
        let releases = try JSONDecoder().decode([GitHubRelease].self, from: data)
        let selected = GitHubRelease.latestMacRelease(in: releases)
        XCTAssertEqual(selected?.tagName, "v1.1.0")
        XCTAssertEqual(selected?.macDownload?.pathExtension, "dmg")
    }
}
