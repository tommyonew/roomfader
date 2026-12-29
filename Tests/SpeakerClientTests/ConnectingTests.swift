import Foundation
import SpeakerClient
import SpeakerProtocol
import Testing

@MainActor @Suite(.timeLimit(.minutes(1))) struct ConnectingTests {
    let finder = TestFinder()
    let clock = TestClock()
    let session: SpeakerSession

    init() {
        session = SpeakerSession(finder: finder, clock: clock)
    }

    /// Finds the kitchen and taps on it.
    private func tapOnKitchen() -> TestLink {
        session.startSearch()
        finder.onEvent?(.found([kitchen]))
        session.connect(to: kitchen)
        return finder.newestLink
    }

    @Test func doesNothingUntilThePersonSearches() async {
        await clock.advance(by: .seconds(60))
        #expect(session.state == .idle)
        #expect(!finder.isSearching)
    }

    @Test func showsTheSpeakersFoundSoFar() {
        session.startSearch()
        #expect(session.state == .searching(found: [], failure: nil))
        #expect(finder.isSearching)

        finder.onEvent?(.found([kitchen]))
        #expect(session.state == .searching(found: [kitchen], failure: nil))
        finder.onEvent?(.found([bath, kitchen]))
        #expect(session.state == .searching(found: [bath, kitchen], failure: nil))
    }

    @Test func stoppingTheSearchEndsIt() {
        session.startSearch()
        #expect(finder.isSearching)
        session.stopSearch()
        #expect(session.state == .idle)
        #expect(!finder.isSearching)

        finder.onEvent?(.found([kitchen]))
        #expect(session.state == .idle)
    }

    @Test func aNewSearchStartsWithAnEmptyList() {
        session.startSearch()
        finder.onEvent?(.found([kitchen]))
        session.stopSearch()
        session.startSearch()
        #expect(session.state == .searching(found: [], failure: nil))
    }

    @Test func isConnectedOnlyAfterTheFirstState() async {
        let link = tapOnKitchen()
        #expect(link.speaker == kitchen)
        #expect(link.timesOpened == 1)
        #expect(!finder.isSearching)
        await clock.advance(by: .seconds(7))
        #expect(session.state == .connecting(to: kitchen))

        link.report(state: 1, 0, 1, 45, 88, 2, 0, 0, 0, 0)
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 45, bass: 1, isPlaying: true, battery: 88)))
        await clock.advance(by: .seconds(60))
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 45, bass: 1, isPlaying: true, battery: 88)))
        #expect(!link.isClosed)
    }

    @Test func givesUpAfterEightSeconds() async {
        let link = tapOnKitchen()
        await clock.advance(by: .milliseconds(7999))
        #expect(session.state == .connecting(to: kitchen))
        #expect(!link.isClosed)

        await clock.advance(by: .milliseconds(1))
        #expect(session.state == .searching(found: [kitchen], failure: .noAnswer))
        #expect(link.isClosed)
        #expect(finder.isSearching)
    }

    @Test func aFailedFirstConnectionIsNotTriedAgain() async {
        let link = tapOnKitchen()
        link.report(.ended)
        #expect(session.state == .searching(found: [kitchen], failure: .linkEnded))
        await clock.advance(by: .seconds(60))
        #expect(finder.links.count == 1)

        session.connect(to: kitchen)
        #expect(session.state == .connecting(to: kitchen))
        #expect(finder.links.count == 2)
    }

    @Test func theReasonOfAFailureStaysWhenTheListChanges() {
        tapOnKitchen().report(.ended)
        finder.onEvent?(.found([kitchen, bath]))
        #expect(session.state == .searching(found: [kitchen, bath], failure: .linkEnded))
    }

    @Test(arguments: [
        [], [1, 0, 0, 30, 100, 0, 0, 0, 0], [2, 0, 0, 30, 100, 0, 0, 0, 0, 0], [1, 0, 0, 101, 100, 0, 0, 0, 0, 0],
    ] as [[UInt8]])
    func aRefusedFirstStateIsNoConnection(bytes: [UInt8]) {
        let link = tapOnKitchen()
        link.report(.state(Data(bytes)))
        #expect(session.state == .searching(found: [kitchen], failure: .notUnderstood))
        #expect(link.isClosed)
    }

    @Test func aDoubleTapConnectsOnce() {
        _ = tapOnKitchen()
        session.connect(to: kitchen)
        session.connect(to: bath)
        #expect(session.state == .connecting(to: kitchen))
        #expect(finder.links.count == 1)
    }

    @Test func disconnectingDuringAnAttemptEndsIt() async {
        let link = tapOnKitchen()
        session.disconnect()
        #expect(session.state == .idle)
        #expect(link.isClosed)

        link.report(state: 1, 0, 0, 30, 100, 0, 0, 0, 0, 0)
        await clock.advance(by: .seconds(60))
        #expect(session.state == .idle)
        #expect(finder.links.count == 1)
        #expect(!finder.isSearching)
    }
}
