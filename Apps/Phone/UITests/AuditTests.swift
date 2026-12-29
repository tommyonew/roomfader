import XCTest

/// Every screen that a person can reach, in light and dark, and with the largest text.
/// The result bundle keeps a picture of each one.
@MainActor final class AuditTests: XCTestCase {
    private let app = XCUIApplication()
    private var issues: [String] = []
    private var hasLargestText = false

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        XCUIDevice.shared.appearance = .light
    }

    func test_everyScreenPassesTheAccessibilityAudit() throws {
        for hasLargestText in [false, true] {
            self.hasLargestText = hasLargestText
            try auditTheWayToASpeaker()
            try auditTheRemoteUntilItIsLost()
            for problem in ["off", "notAllowed", "notSupported"] {
                launch("-bluetoothProblem", problem)
                app.buttons["Find speakers"].tap()
                try audit("blocked-\(problem)", downTo: "Back")
            }
        }
        XCTAssertEqual(issues, [])
    }

    private func auditTheWayToASpeaker() throws {
        launch("-speakerSilent", "YES")
        try audit("start", downTo: "Find speakers")
        app.buttons["Find speakers"].tap()
        try audit("find", downTo: "Stop")
        app.buttons["Simulated speaker"].tap()
        try audit("connecting", downTo: "Cancel")
        XCTAssertTrue(app.staticTexts["Couldn’t connect"].waitForExistence(timeout: 12))
        try audit("find-failed", downTo: "Stop")
    }

    private func auditTheRemoteUntilItIsLost() throws {
        launch("-speakerAway", "75")
        app.buttons["Find speakers"].tap()
        app.buttons["Simulated speaker"].tap()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 5))
        try audit("remote", downTo: "Disconnect")
        app.swipeDown()
        app.buttons["Play"].tap()
        XCTAssertTrue(app.staticTexts["Reconnecting, try 1 of 5"].waitForExistence(timeout: 5))
        try audit("reconnecting", downTo: "Disconnect")
        XCTAssertTrue(app.staticTexts["Reconnecting, try 5 of 5"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 20))
        try audit("lost", downTo: "Choose another speaker")
        app.buttons["Try again"].tap()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 40))
    }

    private func launch(_ arguments: String...) {
        let size = hasLargestText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        app.launchArguments = arguments + ["-UIPreferredContentSizeCategoryName", size]
        app.launch()
        XCTAssertTrue(app.buttons["Find speakers"].waitForExistence(timeout: 10))
    }

    /// Scrolls until the last button is on the screen, because the audit sees only what a person sees.
    private func audit(_ screen: String, downTo lastButton: String) throws {
        let button = app.buttons[lastButton]
        XCTAssertTrue(button.waitForExistence(timeout: 5), screen)
        for part in 1...6 {
            try auditWhatIsVisible(part == 1 ? screen : "\(screen)-\(part)")
            if button.isHittable { return }
            app.swipeUp()
        }
        XCTFail("\(lastButton) can’t be reached on \(screen)")
    }

    /// The colours don’t depend on the text size, so the largest text is audited in light only.
    private func auditWhatIsVisible(_ screen: String) throws {
        let looks: [(String, XCUIDevice.Appearance)] =
            hasLargestText ? [("largest", .light)] : [("light", .light), ("dark", .dark)]
        for (look, appearance) in looks {
            XCUIDevice.shared.appearance = appearance
            try app.performAccessibilityAudit { issue in
                self.issues.append("\(screen) \(look): \(issue.compactDescription) \(issue.element?.description ?? "")")
                return true
            }
            let picture = XCTAttachment(screenshot: app.screenshot())
            picture.name = "\(screen)-\(look)"
            picture.lifetime = .keepAlways
            add(picture)
        }
    }
}
