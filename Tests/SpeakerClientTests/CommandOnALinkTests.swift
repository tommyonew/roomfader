import Foundation
import SpeakerClient
import SpeakerProtocol
import Testing

private func volume(_ percent: Int) -> SpeakerCommand { .setVolume(Volume(percent: percent)) }

@MainActor @Suite(.timeLimit(.minutes(1))) struct CommandOnALinkTests {
    let finder = TestFinder()
    let clock = TestClock()
    let session: SpeakerSession
    /// The link of the first connection. The speaker said volume 30.
    let link: TestLink

    init() {
        session = SpeakerSession(finder: finder, clock: clock)
        session.startSearch()
        session.connect(to: kitchen)
        link = finder.newestLink
        link.report(state: 1, 0, 0, 30, 100, 0, 0, 0, 0, 0)
    }

    private func connected(volume: Int) -> SessionState {
        .connected(to: kitchen, showing: speakerState(volume: volume))
    }

    private let reconnecting = SessionState.reconnecting(to: kitchen, last: speakerState(volume: 30), attempt: 1)

    @Test func theSliderStaysWhereTheFingerIs() {
        session.send(volume(41))
        #expect(session.state == connected(volume: 41))
        #expect(link.written == [Data([1, 1, 1, 41])])
        link.report(.writeConfirmed)
        session.send(volume(60))
        #expect(link.written == [Data([1, 1, 1, 41]), Data([1, 2, 1, 60])])

        link.report(state: 1, 1, 0, 41, 100, 0, 0, 0, 0, 0)
        #expect(session.state == connected(volume: 60))
        link.report(state: 1, 2, 0, 60, 100, 0, 0, 0, 0, 0)
        #expect(session.state == connected(volume: 60))
        link.report(state: 1, 2, 0, 10, 100, 0, 0, 0, 0, 0)
        #expect(session.state == connected(volume: 10))
    }

    @Test func theNextWriteWaitsForTheConfirmation() {
        session.send(volume(41))
        session.send(volume(50))
        session.send(volume(60))
        link.report(state: 1, 1, 0, 41, 100, 0, 0, 0, 0, 0)
        #expect(link.written == [Data([1, 1, 1, 41])])
        link.report(.writeConfirmed)
        #expect(link.written == [Data([1, 1, 1, 41]), Data([1, 2, 1, 60])])
    }

    @Test func aCommandThatWaitsForAFreeNumberGoesAfterTheAnswer() {
        for percent in 1...254 {
            session.send(volume(percent % 100))
            link.report(.writeConfirmed)
        }
        session.send(.setPlaying(true))
        #expect(link.written.count == 254)
        link.report(state: 1, 1, 0, 1, 100, 0, 0, 0, 0, 0)
        #expect(link.written.count == 255)
        #expect(link.written.last == Data([1, 255, 4, 1]))
    }

    @Test func aCommandWithoutAnAnswerForTwoSecondsEndsTheLink() async {
        session.send(volume(70))
        link.report(.writeConfirmed)
        await clock.advance(by: .milliseconds(1999))
        #expect(session.state == connected(volume: 70))
        #expect(!link.isClosed)
        await clock.advance(by: .milliseconds(1))
        #expect(session.state == reconnecting)
        #expect(link.isClosed)
    }

    @Test func aMissingConfirmationEndsTheLinkToo() async {
        session.send(volume(30))
        link.report(state: 1, 1, 0, 30, 100, 0, 0, 0, 0, 0)
        await clock.advance(by: .milliseconds(1999))
        #expect(session.state == connected(volume: 30))
        await clock.advance(by: .milliseconds(1))
        #expect(session.state == reconnecting)
        #expect(link.isClosed)
    }

    @Test func eachCommandHasItsOwnTwoSeconds() async {
        session.send(volume(40))
        link.report(.writeConfirmed)
        await clock.advance(by: .milliseconds(1500))
        session.send(.setPlaying(true))
        link.report(.writeConfirmed)
        await clock.advance(by: .milliseconds(400))
        link.report(state: 1, 1, 0, 30, 100, 0, 0, 0, 0, 0)

        await clock.advance(by: .milliseconds(1599))
        #expect(session.state == .connected(to: kitchen, showing: speakerState(volume: 30, isPlaying: true)))
        await clock.advance(by: .milliseconds(1))
        #expect(session.state == reconnecting)
    }

    @Test func anAnsweredCommandEndsNothing() async {
        session.send(volume(41))
        link.report(.writeConfirmed)
        link.report(state: 1, 1, 0, 41, 100, 0, 0, 0, 0, 0)
        await clock.advance(by: .seconds(60))
        #expect(session.state == connected(volume: 41))
        #expect(!link.isClosed)
    }

    @Test func aRefusedWriteEndsTheLink() {
        session.send(volume(70))
        link.report(.writeRefused)
        #expect(session.state == reconnecting)
        #expect(link.isClosed)
    }

    @Test(arguments: [
        [], [1, 0, 0, 40, 100, 0, 0, 0, 0], [2, 0, 0, 40, 100, 0, 0, 0, 0, 0], [1, 0, 2, 40, 100, 0, 0, 0, 0, 0],
        [1, 0, 0, 101, 100, 0, 0, 0, 0, 0], [1, 0, 0, 40, 101, 0, 0, 0, 0, 0], [1, 0, 0, 40, 100, 0, 0, 0, 0, 25],
    ] as [[UInt8]])
    func aRefusedStateChangesNothingAndEndsTheLink(bytes: [UInt8]) {
        link.report(.state(Data(bytes)))
        #expect(session.state == reconnecting)
        #expect(link.isClosed)
    }

    @Test func sendsNothingByItselfAfterComingBack() async {
        session.send(volume(90))
        session.send(volume(95))
        session.send(.setPlaying(true))
        link.report(.ended)
        #expect(session.state == reconnecting)
        session.send(volume(100))
        #expect(session.state == reconnecting)
        await clock.advance(by: .milliseconds(500))
        let newLink = finder.newestLink
        session.send(volume(100))

        newLink.report(state: 1, 0, 0, 25, 100, 0, 0, 0, 0, 0)
        #expect(session.state == connected(volume: 25))
        newLink.report(.writeConfirmed)
        newLink.report(state: 1, 0, 0, 26, 100, 0, 0, 0, 0, 0)
        await clock.advance(by: .seconds(60))
        #expect(session.state == connected(volume: 26))
        #expect(newLink.written.isEmpty)
        #expect(link.written == [Data([1, 1, 1, 90])])

        session.send(volume(35))
        #expect(newLink.written == [Data([1, 1, 1, 35])])
    }

    @Test func aLimitOfTheOldLinkDoesNotEndTheNewOne() async {
        session.send(volume(41))
        await clock.advance(by: .milliseconds(1000))
        link.report(.ended)
        await clock.advance(by: .milliseconds(500))
        finder.newestLink.report(state: 1, 0, 0, 30, 100, 0, 0, 0, 0, 0)
        await clock.advance(by: .seconds(60))
        #expect(session.state == connected(volume: 30))
        #expect(!finder.newestLink.isClosed)
    }

    @Test func aCommandWithoutAConnectionIsNotKept() {
        session.disconnect()
        session.send(volume(41))
        session.startSearch()
        session.send(volume(42))
        session.connect(to: kitchen)
        session.send(volume(43))
        finder.newestLink.report(state: 1, 0, 0, 30, 100, 0, 0, 0, 0, 0)
        #expect(session.state == connected(volume: 30))
        #expect(finder.newestLink.written.isEmpty)
    }
}
