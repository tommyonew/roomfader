import Foundation
import SpeakerClient
import SpeakerProtocol
import SpeakerSimulator
import Testing

/// The session against the simulated speaker.
@MainActor @Suite(.timeLimit(.minutes(1))) struct BothSidesTests {
    let clock = TestClock()
    let speaker: SimulatedSpeaker
    let session: SpeakerSession

    init() {
        speaker = SimulatedSpeaker(clock: clock)
        session = SpeakerSession(finder: SimulatedFinder(speaker: speaker), clock: clock)
    }

    private func connect() async {
        session.startSearch()
        session.connect(to: speaker.nearby)
        await clock.advance(by: .seconds(1))
    }

    @Test func aDragOfTwoHundredValuesEndsAtTheLastOne() async {
        await connect()
        let values = Array(1...100) + (0..<100).reversed()
        #expect(values.count == 200)
        for value in values {
            session.send(.setVolume(Volume(percent: value)))
            await clock.advance(by: .milliseconds(5))
            #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: value)))
        }
        await clock.advance(by: .seconds(1))
        #expect(speaker.state == speakerState(volume: 0))
        #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: 0)))
    }

    @Test func aChangeOnTheSpeakerReachesThePhone() async {
        await connect()
        speaker.change { $0.apply(.setVolume(Volume(percent: 55))) }
        await clock.advance(by: .seconds(1))
        #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: 55)))
    }

    @Test func aLinkThatDropsOnceComesBack() async {
        await connect()
        speaker.dropLink()
        speaker.change { $0.apply(.setVolume(Volume(percent: 55))) }
        #expect(session.state == .reconnecting(to: speaker.nearby, last: speakerState(volume: 30), attempt: 1))
        await clock.advance(by: .seconds(1))
        #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: 55)))
        await clock.advance(by: .seconds(60))
        #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: 55)))
    }
}
