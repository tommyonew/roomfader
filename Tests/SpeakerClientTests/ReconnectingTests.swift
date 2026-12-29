import Foundation
import SpeakerClient
import SpeakerProtocol
import Testing

@MainActor @Suite(.timeLimit(.minutes(1))) struct ReconnectingTests {
    let finder = TestFinder()
    let clock = TestClock()
    let session: SpeakerSession
    /// The link of the first connection. It showed volume 45.
    let firstLink: TestLink

    init() {
        session = SpeakerSession(finder: finder, clock: clock)
        session.startSearch()
        finder.onEvent?(.found([kitchen, bath]))
        session.connect(to: kitchen)
        firstLink = finder.newestLink
        firstLink.report(state: 1, 0, 0, 45, 88, 0, 0, 0, 0, 0)
    }

    private func reconnecting(_ attempt: Int) -> SessionState {
        .reconnecting(to: kitchen, last: speakerState(volume: 45, battery: 88), attempt: attempt)
    }

    /// Lets the link drop and all five tries fail.
    private func loseTheSpeaker() async {
        firstLink.report(.ended)
        for wait in [500, 1000, 2000, 4000, 8000] {
            await clock.advance(by: .milliseconds(wait))
            finder.newestLink.report(.ended)
        }
    }

    @Test func triesAgainAfterHalfOneTwoFourAndEightSeconds() async {
        firstLink.report(.ended)
        for (attempt, wait) in [(1, 500), (2, 1000), (3, 2000), (4, 4000), (5, 8000)] {
            #expect(session.state == reconnecting(attempt))
            await clock.advance(by: .milliseconds(wait - 1))
            #expect(finder.links.count == attempt)
            await clock.advance(by: .milliseconds(1))
            #expect(finder.links.count == attempt + 1)
            #expect(finder.newestLink.speaker == kitchen)
            #expect(session.state == reconnecting(attempt))
            finder.newestLink.report(.ended)
        }
    }

    @Test func eachTryHasEightSeconds() async {
        firstLink.report(.ended)
        await clock.advance(by: .milliseconds(500))
        let secondLink = finder.newestLink
        await clock.advance(by: .milliseconds(7999))
        #expect(session.state == reconnecting(1))
        #expect(!secondLink.isClosed)
        await clock.advance(by: .milliseconds(1))
        #expect(session.state == reconnecting(2))
        #expect(secondLink.isClosed)
    }

    @Test func isLostAfterTheFifthFailure() async {
        await loseTheSpeaker()
        #expect(session.state == .lost(kitchen))
        await clock.advance(by: .seconds(60))
        #expect(finder.links.count == 6)
        #expect(!finder.isSearching)
    }

    @Test func comesBackWithTheStateOfTheSpeaker() async {
        firstLink.report(.ended)
        await clock.advance(by: .milliseconds(500))
        finder.newestLink.report(.ended)
        await clock.advance(by: .seconds(1))
        finder.newestLink.report(state: 1, 0, 1, 20, 87, 0, 0, 0, 0, 0)
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 20, isPlaying: true, battery: 87)))
        await clock.advance(by: .seconds(60))
        #expect(finder.links.count == 3)

        finder.newestLink.report(.ended)
        let last = speakerState(volume: 20, isPlaying: true, battery: 87)
        #expect(session.state == .reconnecting(to: kitchen, last: last, attempt: 1))
        await clock.advance(by: .milliseconds(500))
        #expect(finder.links.count == 4)
    }

    @Test func tryingAgainStartsTheFiveTriesFromTheBeginning() async {
        await loseTheSpeaker()
        session.tryAgain()
        session.tryAgain()
        for (attempt, wait) in [(1, 500), (2, 1000), (3, 2000), (4, 4000), (5, 8000)] {
            #expect(session.state == reconnecting(attempt))
            await clock.advance(by: .milliseconds(wait))
            #expect(finder.links.count == 6 + attempt)
            finder.newestLink.report(.ended)
        }
        #expect(session.state == .lost(kitchen))
    }

    @Test func aDoubleTapOnTryAgainDoesNotStopTheTryUnderWay() async {
        await loseTheSpeaker()
        session.tryAgain()
        await clock.advance(by: .milliseconds(500))
        session.tryAgain()
        await clock.advance(by: .seconds(5))
        #expect(finder.links.count == 7)
        #expect(!finder.newestLink.isClosed)
        finder.newestLink.report(state: 1, 0, 0, 45, 88, 0, 0, 0, 0, 0)
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 45, battery: 88)))
    }

    @Test(arguments: ["connected", "waiting", "trying", "lost"])
    func disconnectingByHandStartsNoNewTry(moment: String) async {
        switch moment {
        case "waiting": firstLink.report(.ended)
        case "trying":
            firstLink.report(.ended)
            await clock.advance(by: .milliseconds(500))
        case "lost": await loseTheSpeaker()
        default: break
        }
        let links = finder.links.count
        session.disconnect()
        #expect(session.state == .idle)
        #expect(finder.newestLink.isClosed)

        finder.newestLink.report(.ended)
        finder.newestLink.report(state: 1, 0, 0, 30, 100, 0, 0, 0, 0, 0)
        await clock.advance(by: .seconds(60))
        #expect(session.state == .idle)
        #expect(finder.links.count == links)
    }

    @Test func lateEventsOfAnOldLinkChangeNothing() async {
        func reportLate() {
            firstLink.report(state: 1, 0, 1, 99, 99, 0, 0, 0, 0, 0)
            firstLink.report(state: 9)
            firstLink.report(.writeRefused)
            firstLink.report(.ended)
        }
        firstLink.report(.ended)
        reportLate()
        #expect(session.state == reconnecting(1))

        await clock.advance(by: .milliseconds(500))
        reportLate()
        #expect(session.state == reconnecting(1))
        #expect(!finder.newestLink.isClosed)

        finder.newestLink.report(state: 1, 0, 0, 20, 88, 0, 0, 0, 0, 0)
        reportLate()
        await clock.advance(by: .seconds(60))
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 20, battery: 88)))
        #expect(!finder.newestLink.isClosed)
        #expect(finder.links.count == 2)
    }

    @Test func afterALossAnotherSpeakerCanBeChosen() async {
        await loseTheSpeaker()
        session.startSearch()
        #expect(session.state == .searching(found: [], failure: nil))
        #expect(finder.isSearching)
        session.connect(to: bath)
        finder.newestLink.report(.ended)
        #expect(session.state == .searching(found: [], failure: .linkEnded))
    }

    @Test func searchAndTryAgainDoNotDisturbAConnection() async {
        session.startSearch()
        session.stopSearch()
        session.tryAgain()
        session.connect(to: bath)
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 45, battery: 88)))
        firstLink.report(.ended)
        session.startSearch()
        session.stopSearch()
        session.tryAgain()
        session.connect(to: bath)
        #expect(session.state == reconnecting(1))
        #expect(!finder.isSearching)
        await clock.advance(by: .milliseconds(500))
        #expect(finder.links.count == 2)
    }
}
