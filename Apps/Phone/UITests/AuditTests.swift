import XCTest

/// Every screen that a person can reach. The result bundle keeps a picture of each one.
///
/// Light and dark are both audited at the normal text size, once for each set of colours. The largest text
/// is audited in light only, because it changes the layout and not the colours.
@MainActor final class AuditTests: XCTestCase {
    private let app = XCUIApplication()
    private var issues: [String] = []
    private var hasLargestText = false
    /// A name comes from the speaker and can be long. No text size may cut it off.
    private var speakerName: String { hasLargestText ? "Simulated speaker by the living room window" : "Simulated speaker" }
    private var look = XCUIDevice.Appearance.light
    /// What a screen has shown only in part, and what it has shown as a whole.
    private var cutOff: Set<String> = []
    private var whole: Set<String> = []

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        XCUIDevice.shared.appearance = .light
        continueAfterFailure = true
        XCTAssertTrue(issues.isEmpty, issues.joined(separator: "\n"))
    }

    func test_everyScreenPassesTheAccessibilityAudit() throws {
        try auditTheWayToASpeaker()
        try auditTheRemoteUntilItIsLost(clockSpeed: 2, secondsAway: 45)
        app.buttons["Try again"].tap()
        app.staticTexts["Connected"].expectToExist(within: 30)
        // The other two problems have the same colours and shorter texts. They come with the largest text.
        try auditBlocked("notAllowed")
    }

    func test_everyScreenPassesTheAccessibilityAuditWithTheLargestText() throws {
        hasLargestText = true
        try auditTheWayToASpeaker()
        try auditTheRemoteUntilItIsLost(clockSpeed: 1, secondsAway: 120)
        app.buttons["Choose another speaker"].tap()
        app.buttons[speakerName].expectToExist()
        for problem in ["off", "notAllowed", "notSupported"] { try auditBlocked(problem) }
    }

    private func auditTheWayToASpeaker() throws {
        launch("-speakerSilent", "YES")
        try audit("start", downTo: "Find speakers")
        app.buttons["Find speakers"].tap()
        try audit("find", downTo: "Stop")
        app.buttons[speakerName].tap()
        // Gone after 8 seconds, so there is time for one look at what fits on the screen. The other screens have
        // the same colours and the same button.
        try audit("connecting", downTo: "Cancel", isSoonGone: true)
        app.staticTexts["Couldn’t connect"].expectToExist(within: 12)
        try audit("find-failed", downTo: "Stop")
    }

    private func auditTheRemoteUntilItIsLost(clockSpeed: Int, secondsAway: Int) throws {
        launch("-speakerAway", "\(secondsAway)", "-clockSpeed", "\(clockSpeed)")
        app.buttons["Find speakers"].tap()
        app.buttons[speakerName].tap()
        app.staticTexts["Connected"].expectToExist()
        try audit("remote", downTo: "Disconnect")
        app.buttons["Play"].tap()
        let status = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Reconnecting, try'"))
        status.firstMatch.expectToExist()
        try audit("reconnecting", downTo: "Disconnect")
        app.staticTexts["Reconnecting, try 5 of 5"].expectToExist(within: 40)
        app.buttons["Try again"].expectToExist(within: 30)
        try audit("lost", downTo: "Choose another speaker")
    }

    private func auditBlocked(_ problem: String) throws {
        launch("-bluetoothProblem", problem)
        app.buttons["Find speakers"].tap()
        try audit("blocked-\(problem)", downTo: "Back")
    }

    private func launch(_ arguments: String...) {
        let size = hasLargestText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        app.launchArguments = arguments + ["-speakerName", speakerName, "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        app.buttons["Find speakers"].expectToExist(within: 10)
        if !hasLook { change(to: look) }
    }

    /// Goes on until the last button is on the screen as a whole, because the audit sees only what a person sees.
    private func audit(_ screen: String, downTo lastButton: String, isSoonGone: Bool = false) throws {
        app.buttons[lastButton].expectToExist()
        cutOff = []
        whole = []
        for part in 1...8 {
            let name = part == 1 ? screen : "\(screen)-\(part)"
            let isLastPart = try audit(part: part, name: name, isEnd: app.buttons[lastButton])
            if !isSoonGone, !hasLargestText {
                change(to: look == .light ? .dark : .light)
                _ = try audit(part: part, name: name, isEnd: app.buttons[lastButton])
            }
            if isLastPart || isSoonGone {
                if isSoonGone {
                    XCTAssertTrue(app.buttons[lastButton].isHittable, "\(lastButton) can’t be reached on \(screen)")
                }
                issues += cutOff.subtracting(whole).sorted().map { "\(screen): never seen as a whole, \($0)" }
                return
            }
        }
        XCTFail("\(lastButton) can’t be reached on \(screen)")
    }

    private func audit(part: Int, name: String, isEnd button: XCUIElement) throws -> Bool {
        let name = "\(name)-\(hasLargestText ? "largest" : look == .dark ? "dark" : "light")"
        for _ in 1..<part { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(hasLook, name)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        noteSmallTargets(name)
        page = app.frame.divided(atDistance: 62, from: .minYEdge).remainder
        // A button is hittable as soon as its first line of points shows. That isn't the end of the screen yet.
        let isLastPart = button.isHittable && page.contains(button.frame)
        // These two try other text sizes, and then a scrolled screen is at its top again. In one go with the
        // others, the contrast is measured in the wrong places. So they come last, and each part starts at the top.
        let withOtherSizes: XCUIAccessibilityAuditType = [.dynamicType, .textClipped]
        try audit(.all.subtracting(withOtherSizes), name: name)
        noteWhatIsWhole()
        try audit(withOtherSizes, name: name)
        // Some screens go away by themselves. Then the audit has seen another one.
        XCTAssertTrue(button.exists, "\(name) was gone before its audit ended")
        return isLastPart
    }

    private func audit(_ types: XCUIAccessibilityAuditType, name: String) throws {
        try app.performAccessibilityAudit(for: types) { issue in
            let element = issue.element?.description ?? "an element without a name"
            if issue.auditType == .contrast, let place = issue.element?.frame, !self.page.contains(place) {
                self.cutOff.insert(element)
            } else {
                self.issues.append("\(name): \(issue.compactDescription), \(element)")
            }
            return true
        }
    }

    /// The audit also measures the part of a text that is under the status bar, where iOS blurs it, or below the lower
    /// edge of the screen. So the contrast counts where a text is whole. A text that the audit finds while it is cut
    /// off has to be whole on another part of the same screen.
    private func noteWhatIsWhole() {
        for element in app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex
        where page.contains(element.frame) {
            whole.insert(element.description)
        }
    }

    /// The status bar of the iPhone 17, which runs these tests, is 62 points high.
    private var page = CGRect.zero

    /// Apple's audit accepts targets that are smaller than 44 points.
    private func noteSmallTargets(_ name: String) {
        for control in app.buttons.allElementsBoundByIndex + app.sliders.allElementsBoundByIndex {
            let size = control.frame.size
            // On a scrolled screen, 44 points can come out as 43.99999999999994.
            if min(size.width, size.height) < 43.99 { issues.append("\(name): \(control) has only \(size)") }
        }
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
}
