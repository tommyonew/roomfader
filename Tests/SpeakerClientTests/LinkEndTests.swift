import Foundation
import SpeakerClient
import SpeakerProtocol
import Testing

/// Links that report something in the middle of a call, and what is left after the end of a link.
@MainActor @Suite(.timeLimit(.minutes(1))) struct LinkEndTests {
    let finder = TestFinder()
    let clock = TestClock()
    let session: SpeakerSession
    private let reconnecting = SessionState.reconnecting(to: kitchen, last: speakerState(volume: 30), attempt: 1)

    init() {
        session = SpeakerSession(finder: finder, clock: clock)
        session.startSearch()
    }

    private func connect() -> TestLink {
        session.connect(to: kitchen)
        finder.newestLink.report(state: 1, 0, 0, 30, 100, 0, 0, 0, 0, 0)
        return finder.newestLink
    }

    @Test func aLinkThatEndsWhileItOpensIsAFailedAttempt() async {
        finder.linksEndAtOnce = true
        session.connect(to: kitchen)
        #expect(session.state == .searching(found: [], failure: .linkEnded))

        finder.linksEndAtOnce = false
        connect().report(.ended)
        finder.linksEndAtOnce = true
        await clock.advance(by: .milliseconds(500))
        #expect(session.state == .reconnecting(to: kitchen, last: speakerState(volume: 30), attempt: 2))
    }

    @Test(arguments: [LinkEvent.ended, .writeRefused])
    func aLinkThatEndsWhileItWritesDoesNotLookConnected(event: LinkEvent) {
        let link = connect()
        link.whenWritten = [event]
        session.send(.setVolume(Volume(percent: 70)))
        #expect(session.state == reconnecting)
        #expect(link.isClosed)
    }

    @Test func aWriteThatIsConfirmedAtOnceLetsTheNextOneGo() {
        let link = connect()
        link.whenWritten = [.writeConfirmed]
        session.send(.setVolume(Volume(percent: 70)))
        session.send(.setPlaying(true))
        #expect(link.written == [Data([1, 1, 1, 70]), Data([1, 2, 4, 1])])
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 70, isPlaying: true)))
    }

    @Test func aWriteThatIsAnsweredAtOnceEndsNothing() async {
        let link = connect()
        link.whenWritten = [.state(Data([1, 1, 0, 70, 100, 0, 0, 0, 0, 0])), .writeConfirmed]
        session.send(.setVolume(Volume(percent: 70)))
        await clock.advance(by: .seconds(60))
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 70)))
    }

    @Test func aLinkThatReportsItsEndWhileItIsClosedCountsOnce() async {
        let link = connect()
        link.whenClosed = .ended
        link.report(.writeRefused)
        #expect(session.state == reconnecting)
        await clock.advance(by: .milliseconds(500))
        #expect(finder.links.count == 2)

        finder.newestLink.whenClosed = .ended
        session.disconnect()
        await clock.advance(by: .seconds(60))
        #expect(session.state == .idle)
        #expect(finder.links.count == 2)
    }

    @Test func anEarlyAnswerAndItsConfirmationEndNothing() async {
        let link = connect()
        session.send(.setVolume(Volume(percent: 70)))
        link.report(state: 1, 1, 0, 70, 100, 0, 0, 0, 0, 0)
        link.report(.writeConfirmed)
        await clock.advance(by: .seconds(60))
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 70)))
    }

    @Test func aCommandAfterAGoodbyeDoesNotReachTheClosedLink() async {
        let link = connect()
        session.disconnect()
        session.send(.setVolume(Volume(percent: 100)))
        #expect(link.written.isEmpty)
        await clock.advance(by: .seconds(60))
        #expect(session.state == .idle)
        #expect(finder.links.count == 1)
    }

    /// Nothing was under way when the link dropped, so nothing holds a new command back.
    @Test func aCommandWhileReconnectingDoesNotReachTheDeadLink() async {
        let link = connect()
        link.report(.ended)
        session.send(.setVolume(Volume(percent: 100)))
        #expect(link.written.isEmpty)
        await clock.advance(by: .seconds(5))
        #expect(session.state == reconnecting)
        #expect(finder.links.count == 2)
    }

    @Test func aStateThatAnswersTwoCommandsEndsTheWaitForBoth() async {
        let link = connect()
        session.send(.setVolume(Volume(percent: 70)))
        link.report(.writeConfirmed)
        session.send(.setPlaying(true))
        link.report(.writeConfirmed)
        link.report(state: 1, 2, 1, 70, 100, 0, 0, 0, 0, 0)
        await clock.advance(by: .seconds(60))
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 70, isPlaying: true)))
        #expect(!link.isClosed)
    }

    @Test func aFirstStateThatComesJustAfterTheLimitWokeStillCounts() async {
        session.connect(to: kitchen)
        await clock.letTasksRun()
        clock.wake(after: .seconds(8))
        finder.newestLink.report(state: 1, 0, 0, 30, 100, 0, 0, 0, 0, 0)
        await clock.letTasksRun()
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 30)))
        #expect(!finder.newestLink.isClosed)
    }

    @Test(arguments: ["connecting", "connected", "waiting"])
    func noTimerIsLeftAfterAGoodbye(moment: String) async {
        switch moment {
        case "connecting": session.connect(to: kitchen)
        case "waiting": connect().report(.ended)
        default:
            _ = connect()
            session.send(.setVolume(Volume(percent: 70)))
        }
        await clock.letTasksRun()
        #expect(clock.sleeperCount == 1)
        session.disconnect()
        await clock.letTasksRun()
        #expect(clock.sleeperCount == 0)
    }
}
