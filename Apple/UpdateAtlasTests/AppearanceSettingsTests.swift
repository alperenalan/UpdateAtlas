import XCTest
import AppKit
@testable import UpdateAtlas

final class AppearanceSettingsTests: XCTestCase {
    @MainActor
    func testAppearanceSwitchesWholeApplicationAndSystemClearsOverride() {
        let application = NSApplication.shared
        let original = application.appearance
        defer { application.appearance = original }

        XCTAssertEqual(AppearanceSettings.defaultAppearance, AppAppearance.system.rawValue)
        XCTAssertNil(AppAppearance.system.nsAppearance)
        XCTAssertEqual(AppAppearance.light.nsAppearance?.name, .aqua)
        XCTAssertEqual(AppAppearance.dark.nsAppearance?.name, .darkAqua)

        AppearanceSettings.apply(AppAppearance.light.rawValue)
        XCTAssertEqual(application.appearance?.name, .aqua)
        AppearanceSettings.apply(AppAppearance.dark.rawValue)
        XCTAssertEqual(application.appearance?.name, .darkAqua)
        AppearanceSettings.apply(AppAppearance.system.rawValue)
        XCTAssertNil(application.appearance)
        AppearanceSettings.apply("invalid")
        XCTAssertNil(application.appearance)
    }

    func testAccentFollowsTheSystemByDefaultAndSavedChoicesStayValid() {
        XCTAssertEqual(AppearanceSettings.defaultAccentColor, AppAccentColor.system.rawValue)
        XCTAssertEqual(AppAccentColor(rawValue: "atlas"), .atlas)
        // Raw values are persisted; a user who picked a colour keeps it.
        XCTAssertEqual(AppAccentColor(rawValue: "system"), .system)
        XCTAssertEqual(AppAccentColor(rawValue: "red"), .red)
        XCTAssertNil(AppAccentColor.system.tintColor)
        XCTAssertNotNil(AppAccentColor.blue.tintColor)
        XCTAssertNotNil(AppAccentColor.purple.tintColor)
    }
}
