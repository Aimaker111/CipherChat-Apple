import XCTest
@testable import CipherChatMac

final class CipherChatMacPlatformTests: XCTestCase {

    func testPlatformInfoReportsMacOS() {
        XCTAssertEqual(AppPlatformInfo.platformName, "macOS")
        XCTAssertEqual(AppPlatformInfo.keychainName, "macOS Keychain")
    }

    func testMacSectionsCoverCoreNavigationAndTitles() {
        XCTAssertTrue(MacSection.allCases.contains(.chats))
        XCTAssertTrue(MacSection.allCases.contains(.communities))
        XCTAssertTrue(MacSection.allCases.contains(.calls))
        XCTAssertTrue(MacSection.allCases.contains(.settings))
        XCTAssertTrue(MacSection.allCases.contains(.admin))
        XCTAssertEqual(MacSection.calls.title, "Calls (Signaling)")
    }

    func testNamedDatabaseIdIsValid() {
        XCTAssertTrue(AppConfig.isValidNamedDatabaseId())
        XCTAssertFalse(AppConfig.isValidNamedDatabaseId(""))
        XCTAssertFalse(AppConfig.isValidNamedDatabaseId("REPLACE_WITH_DB"))
    }
}
