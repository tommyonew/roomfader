import Foundation
import SpeakerClient
import SpeakerProtocol
import Testing
@testable import SpeakerBluetooth
@testable import SpeakerFeature

/// The real session of a phone and the real speaker. There is no radio between them, the test carries the bytes.
@MainActor @Suite(.timeLimit(.minutes(1))) struct BothSidesTests {
    /// Two sides that correct each other would never stop: play, paused, play, paused.
    @Test func aPhoneThatStartsASpeakerWithoutSoundSeesThePauseAndNobodySaysMore() async {
        let bench = Bench(isOutputThere: false)
        bench.speaker.begin()
        bench.radio.report(.status(.ready))
        bench.radio.report(.serviceAdded(nil))
        let line = Line(to: bench.radio)
        let phone = SpeakerSession(finder: line, clock: bench.clock)
        phone.startSearch()
        phone.connect(to: line.speaker)
        line.carry()
        phone.send(.setPlaying(true))
        #expect(phone.state == .connected(to: line.speaker, showing: speaker(isPlaying: true)))
        for _ in 1...10 {
            await bench.clock.advance(by: .seconds(1))
            line.carry()
        }
        #expect(phone.state == .connected(to: line.speaker, showing: speaker(isPlaying: false)))
        #expect(line.writes == [[1, 1, 4, 1]])
        #expect(line.states == [
            [1, 0, 0, 30, 100, 0, 0, 0, 0, 0], [1, 1, 1, 30, 100, 0, 0, 0, 0, 0], [1, 1, 0, 30, 100, 0, 0, 0, 0, 0],
        ])
        phone.disconnect()
    }

    private func speaker(isPlaying: Bool) -> SpeakerState {
        SpeakerState(
            volume: Volume(percent: 30), equalizer: .flat, isPlaying: isPlaying, battery: Battery(percent: 100)
        )
    }
}

/// Finds one speaker and is the link to it. The answers wait until the test carries them.
@MainActor private final class Line: SpeakerFinder, SpeakerLink {
    let speaker = NearbySpeaker(id: UUID(), name: "Kitchen")
    var onEvent: (@MainActor (FinderEvent) -> Void)?
    private(set) var writes: [[UInt8]] = []
    private(set) var states: [[UInt8]] = []
    private let radio: PlayedRadio
    private var isWriteDone = false
    private var report: (@MainActor (LinkEvent) -> Void)?

    init(to radio: PlayedRadio) {
        self.radio = radio
    }

    func startSearch() { onEvent?(.found([speaker])) }
    func stopSearch() {}
    func link(to _: NearbySpeaker) -> any SpeakerLink { self }

    func open(onEvent report: @escaping @MainActor (LinkEvent) -> Void) {
        self.report = report
        radio.report(.subscribed(red))
        radio.readState(for: red)
    }

    func write(_ command: Data) {
        writes.append([UInt8](command))
        radio.write([UInt8](command))
        isWriteDone = true
    }

    func close() { report = nil }

    func carry() {
        if isWriteDone {
            isWriteDone = false
            report?(.writeConfirmed)
        }
        for state in radio.newStates(for: red) {
            states.append(state)
            report?(.state(Data(state)))
        }
    }
}
