import XCTest

extension XCUIElement {
    /// Asks first, because waiting takes a second also when the element is already there.
    func expectToExist(within seconds: TimeInterval = 5, line: UInt = #line) {
        XCTAssertTrue(exists || waitForExistence(timeout: seconds), "\(self) is missing", line: line)
    }
}
