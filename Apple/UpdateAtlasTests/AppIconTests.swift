import XCTest
@testable import UpdateAtlas

final class AppIconTests: XCTestCase {
    func testPackagedApplicationIconExists() {
        let iconName = AppIdentity.isDevelopment ? "AppIconDev" : "AppIcon"
        XCTAssertNotNil(Bundle.main.url(forResource: iconName, withExtension: "icns"))
    }
}
