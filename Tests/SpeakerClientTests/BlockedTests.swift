import Foundation
import SpeakerClient
import SpeakerProtocol
import Testing

@MainActor @Suite(.timeLimit(.minutes(1))) struct BlockedTests {
    let finder = TestFinder()
    let clock = TestClock()
    let session: SpeakerSession

    init() {
        session = SpeakerSession(finder: finder, clock: clock)
    }

    private func startConnecting() -> TestLink {
        session.startSearch()
        finder.onEvent?(.found([kitchen]))
        session.connect(to: kitchen)
        return finder.newestLink
    }

    private func connect() -> TestLink {
        let link = startConnecting()
        link.report(state: 1, 0, 0, 45, 88, 0, 0, 0, 0, 0)
        return link
    }

    private func reconnecting(_ attempt: Int) -> SessionState {
        .reconnecting(to: kitchen, last: speakerState(volume: 45, battery: 88), attempt: attempt)
    }

    @Test(arguments: [BluetoothProblem.off, .notAllowed, .notSupported])
    func aSearchIsBlockedUntilBluetoothIsBack(problem: BluetoothProblem) {
        session.startSearch()
        finder.onEvent?(.found([kitchen]))
        finder.onEvent?(.blocked(problem))
        #expect(session.state == .blocked(problem))
        #expect(!finder.isSearching)

        finder.onEvent?(.ready)
        #expect(session.state == .searching(found: [], failure: nil))
        #expect(finder.isSearching)
    }

    @Test func theNewestReasonIsShown() {
        session.startSearch()
        finder.onEvent?(.blocked(.off))
        finder.onEvent?(.blocked(.notAllowed))
        #expect(session.state == .blocked(.notAllowed))
    }

    @Test func anAttemptEndsAndTheListComesBack() async {
        let link = startConnecting()
        finder.onEvent?(.blocked(.off))
        #expect(session.state == .blocked(.off))
        #expect(link.isClosed)

        await clock.advance(by: .seconds(60))
        #expect(session.state == .blocked(.off))
        finder.onEvent?(.ready)
        #expect(session.state == .searching(found: [], failure: nil))
        #expect(finder.links.count == 1)
    }

    @Test func aConnectionEndsAndIsTriedAgainWhenBluetoothIsBack() async {
        let link = connect()
        session.send(.setVolume(Volume(percent: 90)))
        finder.onEvent?(.blocked(.off))
        #expect(session.state == .blocked(.off))
        #expect(link.isClosed)
        link.report(.ended)
        await clock.advance(by: .seconds(60))
        #expect(session.state == .blocked(.off))
        #expect(finder.links.count == 1)

        finder.onEvent?(.ready)
        #expect(session.state == reconnecting(1))
        await clock.advance(by: .milliseconds(500))
        finder.newestLink.report(state: 1, 0, 0, 20, 88, 0, 0, 0, 0, 0)
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 20, battery: 88)))
        #expect(finder.newestLink.written.isEmpty)
    }

    @Test(arguments: [0, 1000]) func aTryEndsAndTheFiveStartAgain(milliseconds: Int) async {
        connect().report(.ended)
        await clock.advance(by: .milliseconds(500))
        finder.newestLink.report(.ended)
        await clock.advance(by: .milliseconds(milliseconds))
        #expect(session.state == reconnecting(2))
        let links = finder.links.count

        finder.onEvent?(.blocked(.off))
        #expect(session.state == .blocked(.off))
        #expect(finder.newestLink.isClosed)
        await clock.advance(by: .seconds(60))
        #expect(session.state == .blocked(.off))
        #expect(finder.links.count == links)

        finder.onEvent?(.ready)
        #expect(session.state == reconnecting(1))
    }

    @Test func withoutASearchNothingIsBlocked() {
        finder.onEvent?(.blocked(.off))
        #expect(session.state == .idle)
        session.startSearch()
        #expect(session.state == .blocked(.off))
        #expect(!finder.isSearching)
        finder.onEvent?(.ready)
        #expect(session.state == .searching(found: [], failure: nil))
    }

    @Test func aSearchWhileBlockedKeepsTheSpeakerToComeBackTo() {
        _ = connect()
        finder.onEvent?(.blocked(.off))
        session.startSearch()
        #expect(session.state == .blocked(.off))
        #expect(!finder.isSearching)
        finder.onEvent?(.ready)
        #expect(session.state == reconnecting(1))
    }

    @Test func aLostSpeakerStaysLostUntilThePersonTriesAgain() async {
        connect().report(.ended)
        for wait in [500, 1000, 2000, 4000, 8000] {
            await clock.advance(by: .milliseconds(wait))
            finder.newestLink.report(.ended)
        }
        finder.onEvent?(.blocked(.off))
        #expect(session.state == .lost(kitchen))
        session.tryAgain()
        #expect(session.state == .blocked(.off))
        await clock.advance(by: .seconds(60))
        #expect(finder.links.count == 6)

        finder.onEvent?(.ready)
        #expect(session.state == reconnecting(1))
    }

    @Test func thePersonCanLeaveWhileBluetoothIsOff() async {
        _ = connect()
        finder.onEvent?(.blocked(.off))
        session.stopSearch()
        #expect(session.state == .blocked(.off))
        session.disconnect()
        #expect(session.state == .idle)

        finder.onEvent?(.ready)
        await clock.advance(by: .seconds(60))
        #expect(session.state == .idle)
        #expect(finder.links.count == 1)
    }

    @Test func readyWithoutAProblemChangesNothing() {
        finder.onEvent?(.ready)
        #expect(session.state == .idle)
        let link = connect()
        finder.onEvent?(.ready)
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 45, battery: 88)))
        #expect(!link.isClosed)
    }
}
