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
        app.staticTexts["Connected"].expectToExist()
    }

    /// The simulated speaker lives as long as the app. So after connecting again, the values come from the speaker.
    private func connectAgain() {
        app.buttons["Disconnect"].tap()
        connect()
    }

    /// Drags towards an end and tells where the slider stopped. That can be before the end: during the first drag
    /// after the launch, touches arrive in jumps, and a plain UISlider also stopped at 97 of 100.
    @discardableResult private func drag(_ name: String, to end: Double, line: UInt = #line) -> String {
        let slider = app.sliders[name]
        let before = number(in: slider)
        slider.adjust(toNormalizedSliderPosition: end)
        let after = number(in: slider)
        XCTAssertTrue(end == 0 ? after < before : after > before, "\(name): \(before) to \(after)", line: line)
        return slider.value as? String ?? "nothing"
    }

    /// "minus 1.5 decibels" is -1.5. A text without a number gives nan, and with that every comparison fails.
    private func number(in slider: XCUIElement) -> Double {
        let words = (slider.value as? String ?? "").split(separator: " ")
        let amount = words.compactMap { Double($0) }.first ?? .nan
        return words.first == "minus" ? -amount : amount
    }

    private func expectValue(_ value: String, of element: XCUIElement, line: UInt = #line) {
        let hasValue = NSPredicate(format: "value == %@", value)
        let wait = XCTNSPredicateExpectation(predicate: hasValue, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [wait], timeout: 5), .completed, "\(element.value ?? "nothing")", line: line)
    }

    func test_findConnectAndChangeTheVolume() {
        launch()
        app.buttons["Find speakers"].expectToExist(within: 10)
        connect()
        app.staticTexts["Simulated speaker"].expectToExist()
        expectValue("30 percent", of: app.sliders["Volume"])
        let volume = drag("Volume", to: 1)
        // Far from the first step. The session answers each one, and none of these answers may end the drag.
        XCTAssertGreaterThan(number(in: app.sliders["Volume"]), 50)
        connectAgain()
        expectValue(volume, of: app.sliders["Volume"])
    }

    func test_dropAndComeBack() {
        launch("-speakerAway", "5")
        app.buttons["Find speakers"].expectToExist(within: 10)
        connect()
        app.buttons["Play"].tap()
        app.staticTexts["Reconnecting, try 1 of 5"].expectToExist()
        XCTAssertFalse(app.sliders["Volume"].isEnabled)
        XCTAssertFalse(app.sliders["Bass"].isEnabled)
        XCTAssertFalse(app.buttons["Warm"].isEnabled)
        // The answer to "play" got lost, so the phone still shows the last state of the speaker.
        XCTAssertFalse(app.buttons["Play"].isEnabled)
        XCTAssertTrue(app.buttons["Disconnect"].isEnabled)

        app.staticTexts["Connected"].expectToExist(within: 10)
        XCTAssertTrue(app.buttons["Pause"].isEnabled)
        XCTAssertTrue(app.sliders["Volume"].isEnabled)
    }

    func test_everyControlReachesTheSpeaker() {
        launch()
        app.buttons["Find speakers"].expectToExist(within: 10)
        connect()
        XCTAssertTrue(app.buttons["Flat"].isSelected)
        app.buttons["Punch"].tap()
        let bands = [
            ("Bass", "plus 6 decibels", 0), ("Low mid", "plus 1 decibel", 1), ("Mid", "minus 1.5 decibels", 0),
            ("High mid", "plus 2 decibels", 1), ("Treble", "plus 4 decibels", 0),
        ] as [(name: String, punch: String, end: Double)]
        for band in bands { expectValue(band.punch, of: app.sliders[band.name]) }
        XCTAssertTrue(app.buttons["Punch"].isSelected)
        XCTAssertFalse(app.buttons["Flat"].isSelected)

        let values = bands.map { drag($0.name, to: $0.end) }
        app.buttons["Play"].tap()
        app.buttons["Pause"].expectToExist()
        connectAgain()
        for (band, value) in zip(bands, values) { expectValue(value, of: app.sliders[band.name]) }
        XCTAssertFalse(app.buttons["Punch"].isSelected)
        XCTAssertEqual(app.buttons["Pause"].value as? String, "Playing")
    }

    func test_everyScreenHasAWayBack() {
        launch("-speakerSilent", "YES")
        let start = app.buttons["Find speakers"]
        start.expectToExist(within: 10)
        start.tap()
        app.buttons["Stop"].tap()
        start.tap()
        app.buttons["Simulated speaker"].tap()
        app.buttons["Cancel"].tap()
        start.expectToExist()

        launch("-bluetoothProblem", "notAllowed")
        start.expectToExist(within: 10)
        start.tap()
        app.buttons["Back"].tap()
        start.tap()
        app.buttons["Open Settings"].tap()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10))
        settings.terminate()
    }
}
