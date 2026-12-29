import Foundation
import SpeakerClient
import SpeakerProtocol
import SpeakerSimulator
import Testing

private func state(_ bytes: UInt8...) -> LinkEvent { .state(Data(bytes)) }

/// Holds an open link, as the session does, and keeps its events in their order.
@MainActor private final class Events {
    let link: any SpeakerLink
    var list: [LinkEvent] = []

    init(of link: any SpeakerLink) {
        self.link = link
        link.open { [weak self] in self?.list.append($0) }
    }
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct SimulatedSpeakerTests {
    let clock = TestClock()
    let speaker: SimulatedSpeaker

    init() {
        speaker = SimulatedSpeaker(clock: clock)
    }

    private func openLink() -> (link: any SpeakerLink, events: Events) {
        let link = SimulatedFinder(speaker: speaker).link(to: speaker.nearby)
        return (link, Events(of: link))
    }

    @Test func anOpenLinkReadsTheStateOnce() async {
        let (_, events) = openLink()
        #expect(events.list.isEmpty)
        await clock.advance(by: .seconds(60))
        #expect(events.list == [state(1, 0, 0, 30, 100, 0, 0, 0, 0, 0)])
    }

    @Test func aCommandIsAppliedConfirmedAndAnswered() async {
        let (link, events) = openLink()
        await clock.advance(by: .seconds(1))
        events.list = []
        link.write(Data([1, 9, 1, 70]))
        #expect(speaker.state == speakerState(volume: 70))
        await clock.advance(by: .seconds(1))
        #expect(events.list == [.writeConfirmed, state(1, 9, 0, 70, 100, 0, 0, 0, 0, 0)])
    }

    @Test func aBrokenCommandIsRefused() async {
        let (link, events) = openLink()
        await clock.advance(by: .seconds(1))
        events.list = []
        link.write(Data([1, 9, 1, 101]))
        await clock.advance(by: .seconds(1))
        #expect(events.list == [.writeRefused])
        #expect(speaker.state == speakerState(volume: 30))
    }

    @Test(arguments: [
        (.linkDrops, 70, [.ended]),
        (.writeRefused, 30, [.writeRefused]),
        (.confirmationLost, 70, [state(1, 9, 0, 70, 100, 0, 0, 0, 0, 0)]),
        (.answerLost, 70, [.writeConfirmed]),
        (.answerSlow, 70, [.writeConfirmed]),
    ] as [(SpeakerFault, Int, [LinkEvent])])
    func aFaultDoesWhatItSays(fault: SpeakerFault, volume: Int, expected: [LinkEvent]) async {
        let (link, events) = openLink()
        await clock.advance(by: .seconds(1))
        events.list = []
        speaker.faults = [fault]
        link.write(Data([1, 9, 1, 70]))
        await clock.advance(by: .milliseconds(900))
        #expect(events.list == expected)
        #expect(speaker.state == speakerState(volume: volume))
        #expect(speaker.faults.isEmpty)
    }

    @Test func ofTheStatesBehindASlowOneOnlyTheNewestArrives() async {
        let (link, events) = openLink()
        await clock.advance(by: .seconds(1))
        events.list = []
        speaker.faults = [.answerSlow]
        link.write(Data([1, 9, 1, 70]))
        for percent in [10, 20, 25] {
            speaker.change { $0.apply(.setVolume(Volume(percent: percent))) }
        }
        await clock.advance(by: .seconds(60))
        #expect(events.list == [
            .writeConfirmed, state(1, 9, 0, 70, 100, 0, 0, 0, 0, 0), state(1, 9, 0, 25, 100, 0, 0, 0, 0, 0),
        ])
    }

    @Test func outOfReachAnAttemptHangsUntilTheSpeakerIsBack() async {
        speaker.isInReach = false
        let (_, events) = openLink()
        await clock.advance(by: .seconds(60))
        #expect(events.list.isEmpty)
        speaker.isInReach = true
        await clock.advance(by: .seconds(1))
        #expect(events.list == [state(1, 0, 0, 30, 100, 0, 0, 0, 0, 0)])
        speaker.isInReach = false
        #expect(events.list == [state(1, 0, 0, 30, 100, 0, 0, 0, 0, 0), .ended])
    }

    @Test func anAttemptHangsWhenTheSpeakerGoesAway() async {
        let (_, events) = openLink()
        speaker.isInReach = false
        speaker.dropLink()
        await clock.advance(by: .seconds(60))
        #expect(events.list.isEmpty)
        speaker.isInReach = true
        await clock.advance(by: .seconds(1))
        #expect(events.list == [state(1, 0, 0, 30, 100, 0, 0, 0, 0, 0)])
    }

    @Test func aChangeWhileTheLinkOpensIsInTheFirstState() async {
        let (_, events) = openLink()
        speaker.change { $0.apply(.setVolume(Volume(percent: 55))) }
        await clock.advance(by: .seconds(1))
        #expect(events.list == [state(1, 0, 0, 55, 100, 0, 0, 0, 0, 0)])
    }

    @Test func aSpeakerThatStaysInReachKeepsItsLink() async {
        let (link, events) = openLink()
        await clock.advance(by: .seconds(1))
        link.write(Data([1, 9, 1, 70]))
        await clock.advance(by: .seconds(1))
        events.list = []
        speaker.isInReach = true
        speaker.change { $0.apply(.setVolume(Volume(percent: 55))) }
        await clock.advance(by: .seconds(1))
        #expect(events.list == [state(1, 9, 0, 55, 100, 0, 0, 0, 0, 0)])
    }

    @Test func aClosedLinkSaysNothingMore() async {
        let (link, events) = openLink()
        await clock.advance(by: .seconds(1))
        #expect(events.list == [state(1, 0, 0, 30, 100, 0, 0, 0, 0, 0)])
        link.write(Data([1, 9, 1, 70]))
        link.close()
        speaker.change { $0.apply(.setPlaying(true)) }
        speaker.dropLink()
        await clock.advance(by: .seconds(60))
        #expect(events.list == [state(1, 0, 0, 30, 100, 0, 0, 0, 0, 0)])
    }

    @Test func aNewLinkDoesNotNameTheOldNumber() async {
        let (link, _) = openLink()
        await clock.advance(by: .seconds(1))
        link.write(Data([1, 9, 1, 70]))
        link.close()
        let (_, events) = openLink()
        await clock.advance(by: .seconds(1))
        #expect(events.list == [state(1, 0, 0, 70, 100, 0, 0, 0, 0, 0)])
    }
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct SimulatedFinderTests {
    let speaker = SimulatedSpeaker(clock: TestClock())
    let radio = TestFinder()

    @Test func theSimulatedSpeakerSaysWhatItIs() {
        #expect(speaker.nearby.name == "Simulated speaker")
    }

    @Test func theSimulatedSpeakerIsAlwaysAtTheEndOfTheList() {
        let session = SpeakerSession(finder: SimulatedFinder(speaker: speaker, radio: radio), clock: TestClock())
        session.startSearch()
        #expect(session.state == .searching(found: [speaker.nearby], failure: nil))
        #expect(radio.isSearching)
        radio.onEvent?(.found([kitchen, bath]))
        #expect(session.state == .searching(found: [kitchen, bath, speaker.nearby], failure: nil))
        session.stopSearch()
        #expect(!radio.isSearching)
    }

    @Test func aRealSpeakerIsReachedByTheRadio() {
        let session = SpeakerSession(finder: SimulatedFinder(speaker: speaker, radio: radio), clock: TestClock())
        session.startSearch()
        session.connect(to: speaker.nearby)
        #expect(radio.links.isEmpty)
        session.disconnect()
        session.startSearch()
        session.connect(to: kitchen)
        #expect(radio.links.map(\.speaker) == [kitchen])
    }

    @Test func aProblemOfTheRadioIsPassedOn() {
        let session = SpeakerSession(finder: SimulatedFinder(speaker: speaker, radio: radio), clock: TestClock())
        session.startSearch()
        radio.onEvent?(.blocked(.off))
        #expect(session.state == .blocked(.off))
        radio.onEvent?(.ready)
        #expect(session.state == .searching(found: [speaker.nearby], failure: nil))
    }
}
