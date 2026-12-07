import Combine
import Foundation
import XCTest
@testable import Airhand

final class CompatibilityTests: XCTestCase {
    func testUIChangesSkipsInitialValueAndReadsCommittedState() {
        let page = InputPageState()
        let updated = expectation(description: "Subsequent main-queue update")
        updated.assertForOverFulfill = true
        let changes = page.$selected.uiChanges.sink {
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertEqual(page.selected, 1)
            updated.fulfill()
        }
        page.selected = 1
        withExtendedLifetime(changes) {
            wait(for: [updated], timeout: 1)
        }
    }
}
