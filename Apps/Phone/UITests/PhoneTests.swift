import XCTest

@MainActor final class PhoneTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = arguments
        app.launch()
    }

    private func connect() {
        app.buttons["Find speakers"].tap()
        app.buttons["Simulated speaker"].tap()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 5))
    }

    /// The simulated speaker lives as long as the app. So after connecting again, the values come from the speaker.
    private func connectAgain() {
        app.buttons["Disconnect"].tap()
        connect()
    }

    private func expectValue(_ value: String, of element: XCUIElement, line: UInt = #line) {
        let hasValue = NSPredicate(format: "value == %@", value)
        let wait = XCTNSPredicateExpectation(predicate: hasValue, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [wait], timeout: 5), .completed, "\(element.value ?? "nothing")", line: line)
    }

    func test_findConnectAndChangeTheVolume() {
        launch()
        XCTAssertTrue(app.buttons["Find speakers"].waitForExistence(timeout: 10))
        connect()
        expectValue("30 percent", of: app.sliders["Volume"])
        app.sliders["Volume"].adjust(toNormalizedSliderPosition: 1)
        expectValue("100 percent", of: app.sliders["Volume"])
        connectAgain()
        expectValue("100 percent", of: app.sliders["Volume"])
    }

    func test_dropAndComeBack() {
        launch("-speakerAway", "5")
        XCTAssertTrue(app.buttons["Find speakers"].waitForExistence(timeout: 10))
        connect()
        app.buttons["Play"].tap()
        XCTAssertTrue(app.staticTexts["Reconnecting, try 1 of 5"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.sliders["Volume"].isEnabled)
        XCTAssertFalse(app.sliders["Bass"].isEnabled)
        XCTAssertFalse(app.buttons["Warm"].isEnabled)
        // The answer to "play" got lost, so the phone still shows the last state of the speaker.
        XCTAssertFalse(app.buttons["Play"].isEnabled)
        XCTAssertTrue(app.buttons["Disconnect"].isEnabled)

        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Pause"].isEnabled)
        XCTAssertTrue(app.sliders["Volume"].isEnabled)
    }
}
