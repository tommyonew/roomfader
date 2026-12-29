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

    func test_everyControlReachesTheSpeaker() {
        launch()
        XCTAssertTrue(app.buttons["Find speakers"].waitForExistence(timeout: 10))
        connect()
        XCTAssertTrue(app.buttons["Flat"].isSelected)
        app.buttons["Punch"].tap()
        for (band, gain) in [
            ("Bass", "plus 6 decibels"), ("Low mid", "plus 1 decibel"), ("Mid", "minus 1.5 decibels"),
            ("High mid", "plus 2 decibels"), ("Treble", "plus 4 decibels"),
        ] {
            expectValue(gain, of: app.sliders[band])
        }
        XCTAssertTrue(app.buttons["Punch"].isSelected)
        XCTAssertFalse(app.buttons["Flat"].isSelected)

        let ends = [("Bass", 0.0), ("Low mid", 1), ("Mid", 0), ("High mid", 1), ("Treble", 0)]
        for (band, end) in ends { app.sliders[band].adjust(toNormalizedSliderPosition: end) }
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        connectAgain()
        for (band, end) in ends {
            expectValue(end == 0 ? "minus 12 decibels" : "plus 12 decibels", of: app.sliders[band])
        }
        XCTAssertFalse(app.buttons["Punch"].isSelected)
        XCTAssertEqual(app.buttons["Pause"].value as? String, "Playing")
    }

    func test_everyScreenHasAWayBack() {
        launch("-speakerSilent", "YES")
        let start = app.buttons["Find speakers"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        app.buttons["Stop"].tap()
        start.tap()
        app.buttons["Simulated speaker"].tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))

        launch("-bluetoothProblem", "notAllowed")
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        app.buttons["Back"].tap()
        start.tap()
        app.buttons["Open Settings"].tap()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10))
        settings.terminate()
    }
}
