import XCTest
@testable import Atoll

final class NotchTabOrderTests: XCTestCase {
    func testMissingPreferenceUsesStandardThenExtensionOrder() {
        let available = ["home", "timer", "extension-weather"]
        XCTAssertEqual(NotchTabOrder.visible(available, saved: []), available)
    }

    func testRestoredOrderSkipsUnavailableAndAppendsNewTabs() {
        let saved = ["terminal", "timer", "terminal", "home", "extension-offline"]
        XCTAssertEqual(NotchTabOrder.visible(["home", "terminal", "extension-weather"], saved: saved),
                       ["terminal", "home", "extension-weather"])
    }

    func testMovingPastHiddenTabKeepsItsSlotWhenReenabled() {
        let saved = ["home", "timer", "notes"]
        let moved = NotchTabOrder.swapping("home", with: "notes", available: ["home", "notes"], saved: saved)
        XCTAssertEqual(NotchTabOrder.visible(["home", "timer", "notes"], saved: moved), ["notes", "timer", "home"])
    }

    func testNewlyAvailableExtensionCanMoveAheadOfSavedTabs() {
        let moved = NotchTabOrder.swapping("extension-weather", with: "shelf",
                                          available: ["home", "shelf", "extension-weather"], saved: ["home", "shelf"])
        XCTAssertEqual(moved, ["home", "extension-weather", "shelf"])
    }
}
