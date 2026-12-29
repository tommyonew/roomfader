import RemoteFeature
import SpeakerClient
import SpeakerSimulator
import SwiftUI
import Testing
import UIKit

@MainActor @Suite struct PhoneScreenTests {
    /// So low that each message has to scroll, as it does on a phone with large text.
    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 414, height: 200))

    @Test func aNewMessageStartsAtItsTop() async throws {
        let finder = SimulatedFinder(speaker: SimulatedSpeaker())
        let session = SpeakerSession(finder: finder)
        session.startSearch()
        finder.onEvent?(.blocked(.off))
        window.rootViewController = UIHostingController(rootView: PhoneScreen(session: session))
        window.isHidden = false
        window.layoutIfNeeded()
        let top = try page().contentOffset.y
        try page().contentOffset.y = top + 60
        window.layoutIfNeeded()
        try #require(try page().contentOffset.y == top + 60)

        finder.onEvent?(.blocked(.notAllowed))
        // SwiftUI draws a new state in one of the next turns. The limit counts turns, not seconds.
        for _ in 0..<1000 where try page().contentOffset.y != top {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(try page().contentOffset.y == top)
    }

    private func page() throws -> UIScrollView {
        var views: [UIView] = [window]
        while let view = views.popLast() {
            if let page = view as? UIScrollView { return page }
            views += view.subviews
        }
        throw NoPage()
    }

    private struct NoPage: Error {}
}
