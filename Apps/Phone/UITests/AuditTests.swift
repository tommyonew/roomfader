import XCTest

/// Every screen that a person can reach, in light and dark, and with the largest text.
/// The result bundle keeps a picture of each one.
@MainActor final class AuditTests: XCTestCase {
    private let app = XCUIApplication()
    private var issues: [String] = []
    private var hasLargestText = false
    private var look = XCUIDevice.Appearance.light

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        XCUIDevice.shared.appearance = .light
    }

    private func change(to look: XCUIDevice.Appearance) {
        self.look = look
        XCUIDevice.shared.appearance = look
        for _ in 1...20 where !hasLook { RunLoop.current.run(until: .now + 0.25) }
        XCTAssertTrue(hasLook, "the screen didn’t change its look")
    }

    /// The app follows a moment after the switch. An audit before that would call a light screen dark.
    /// So this reads the background in the corner of the screen.
    private var hasLook: Bool {
        guard let picture = app.screenshot().image.cgImage else { return false }
        var gray: UInt8 = 0
        CGContext(
            data: &gray, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        )?.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        return look == .dark ? gray < 40 : gray > 215
    }

    func test_everyScreenPassesTheAccessibilityAudit() throws {
        for hasLargestText in [false, true] {
            self.hasLargestText = hasLargestText
            look = .light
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
        // An attempt ends after 8 seconds. That is enough for one look, so there is one attempt for each.
        for _ in hasLargestText ? 1...1 : 1...2 {
            app.buttons["Simulated speaker"].tap()
            try audit("connecting", downTo: "Cancel", inBothLooks: false)
            XCTAssertTrue(app.staticTexts["Couldn’t connect"].waitForExistence(timeout: 12))
            try audit("find-failed", downTo: "Stop", inBothLooks: false)
            if !hasLargestText { change(to: look == .light ? .dark : .light) }
        }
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
        if !hasLook { change(to: look) }
    }

    /// Scrolls until the last button is on the screen, because the audit sees only what a person sees.
    private func audit(_ screen: String, downTo lastButton: String, inBothLooks: Bool = true) throws {
        let button = app.buttons[lastButton]
        XCTAssertTrue(button.waitForExistence(timeout: 5), screen)
        for part in 1...6 {
            let name = part == 1 ? screen : "\(screen)-\(part)"
            try auditWhatIsVisible(name)
            // The colours don’t depend on the text size, so the largest text is audited in light only.
            if inBothLooks, !hasLargestText {
                change(to: look == .light ? .dark : .light)
                try auditWhatIsVisible(name)
            }
            if button.isHittable { return }
            app.swipeUp()
        }
        XCTFail("\(lastButton) can’t be reached on \(screen)")
    }

    private func auditWhatIsVisible(_ screen: String) throws {
        let name = "\(screen)-\(hasLargestText ? "largest" : look == .dark ? "dark" : "light")"
        XCTAssertTrue(hasLook, name)
        try app.performAccessibilityAudit { issue in
            self.issues.append("\(name): \(issue.compactDescription) \(issue.element?.description ?? "")")
            return true
        }
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
