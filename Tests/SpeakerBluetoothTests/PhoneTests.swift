import CoreBluetooth
import SpeakerHost
import SpeakerProtocol
import Testing
@testable import SpeakerBluetooth

@MainActor @Suite struct PhoneTests {
    private let radio = FakePeripheral()
    private let speaker: BluetoothSpeaker

    init() {
        speaker = BluetoothSpeaker(radio: radio)
        speaker.begin(name: "Kitchen")
        radio.report(.status(.ready))
        radio.report(.serviceAdded(nil))
        radio.report(.subscribed(red))
        radio.report(.subscribed(blue))
    }

    private func setVolume(_ percent: Int) {
        speaker.change { $0.apply(.setVolume(Volume(percent: percent))) }
    }

    /// A state with nothing but the volume changed.
    private func sent(_ phone: UUID, number: UInt8 = 0, volume: UInt8) -> FakePeripheral.Sent {
        FakePeripheral.Sent(phone: phone, bytes: [1, number, 0, volume, 100, 0, 0, 0, 0, 0])
    }

    @Test func everyPhoneGetsTheStateWithItsOwnNumber() {
        #expect(radio.write([1, 9, 1, 70], from: red) == .success)
        #expect(radio.newStates() == [sent(red, number: 9, volume: 70), sent(blue, volume: 70)])
        #expect(radio.write([1, 200, 1, 60], from: blue) == .success)
        #expect(radio.newStates() == [sent(red, number: 9, volume: 60), sent(blue, number: 200, volume: 60)])
        #expect(speaker.state.volume == Volume(percent: 60))
    }

    /// The state is the same, but the phone waits for its number.
    @Test func aCommandThatChangesNothingIsAnsweredToo() {
        #expect(radio.write([1, 9, 1, 30]) == .success)
        #expect(radio.newStates() == [sent(red, number: 9, volume: 30), sent(blue, volume: 30)])
    }

    @Test func aPhoneThatSubscribesAgainStartsWithoutANumberAndCountsOnce() {
        #expect(radio.write([1, 9, 1, 70]) == .success)
        _ = radio.newStates()
        radio.report(.subscribed(red))
        #expect(speaker.phoneCount == 2)
        setVolume(50)
        #expect(radio.newStates() == [sent(red, volume: 50), sent(blue, volume: 50)])
    }

    @Test func aPhoneThatLeavesGetsNothingMoreAndIsForgotten() {
        #expect(radio.write([1, 9, 1, 70]) == .success)
        _ = radio.newStates()
        radio.report(.unsubscribed(red))
        #expect(speaker.phoneCount == 1)
        setVolume(50)
        #expect(radio.newStates() == [sent(blue, volume: 50)])
        #expect(radio.onRead(red, 0) == .success(Data([1, 0, 0, 50, 100, 0, 0, 0, 0, 0])))
    }

    /// The frames are the faults of SPEC 3.5.
    @Test(arguments: [
        [], [1, 9], [2, 9, 1, 70], [1, 0, 1, 70], [1, 9, 77, 0], [1, 9, 1, 70, 0], [1, 9, 1, 101],
    ] as [[UInt8]])
    func aRefusedFrameGetsAnError(bytes: [UInt8]) {
        #expect(radio.write([1, 8, 1, 40]) == .success)
        _ = radio.newStates()
        var hookRuns = 0
        speaker.beforeFrames = { hookRuns += 1 }
        #expect(radio.write(bytes) == .requestNotSupported)
        #expect(hookRuns == 0)
        #expect(radio.newStates() == [])
        #expect(radio.onRead(red, 0) == .success(Data([1, 8, 0, 40, 100, 0, 0, 0, 0, 0])))
    }

    /// The header asks for it: the writes of one callback are one unit.
    @Test func severalWritesAreAppliedTogetherOrNotAtAll() {
        var hookRuns = 0
        speaker.beforeFrames = { hookRuns += 1 }
        #expect(radio.write([1, 9, 1, 70], [1, 10, 1, 101]) == .requestNotSupported)
        #expect(radio.write([1, 9, 1, 101], [1, 10, 1, 70]) == .requestNotSupported)
        #expect(hookRuns == 0)
        #expect(radio.newStates() == [])
        #expect(speaker.state.volume == Volume(percent: 30))
        #expect(radio.onRead(red, 0) == .success(Data([1, 0, 0, 30, 100, 0, 0, 0, 0, 0])))

        #expect(radio.write([1, 9, 1, 70], [1, 10, 1, 60]) == .success)
        #expect(hookRuns == 1)
        #expect(radio.newStates() == [sent(red, number: 10, volume: 60), sent(blue, volume: 60)])
    }

    /// Every frame fits in one packet, so a part of a longer value is never a command.
    @Test func aWriteThatStartsInTheMiddleIsRefused() {
        let writes = [(0, [1, 9, 1, 70]), (4, [1, 10, 1, 60])].map { offset, bytes in
            PhoneWrite(phone: red, offset: offset, value: Data(bytes as [UInt8]))
        }
        #expect(radio.onWrite(writes) == .invalidOffset)
        #expect(radio.newStates() == [])
        #expect(speaker.state.volume == Volume(percent: 30))
    }

    @Test func aReadAnswersFromItsOffsetOn() {
        #expect(radio.write([1, 9, 1, 70]) == .success)
        let steps: [(offset: Int, answer: Result<Data, CBATTError>)] = [
            (0, .success(Data([1, 9, 0, 70, 100, 0, 0, 0, 0, 0]))),
            (3, .success(Data([70, 100, 0, 0, 0, 0, 0]))),
            (10, .success(Data())),
            (11, .failure(CBATTError(.invalidOffset))),
            (-1, .failure(CBATTError(.invalidOffset))),
        ]
        for step in steps {
            #expect(radio.onRead(red, step.offset) == step.answer, "offset \(step.offset)")
        }
        #expect(radio.onRead(blue, 0) == .success(Data([1, 0, 0, 70, 100, 0, 0, 0, 0, 0])))
    }

    @Test func keepsOnlyTheNewestStateWhileTheRadioIsBusy() {
        radio.room = 0
        #expect(radio.write([1, 9, 1, 40]) == .success)
        setVolume(50)
        #expect(radio.write([1, 10, 1, 60]) == .success)
        #expect(radio.newStates() == [])
        #expect(radio.refusals == 1)
        radio.makeRoom(for: 5)
        #expect(radio.newStates() == [sent(red, number: 10, volume: 60), sent(blue, volume: 60)])
        radio.makeRoom(for: 5)
        #expect(radio.newStates() == [])
    }

    /// Otherwise the first phone would take the only free place again and again.
    @Test func aPhoneThatWaitsKeepsItsPlace() {
        radio.room = 1
        setVolume(40)
        #expect(radio.newStates() == [sent(red, volume: 40)])
        setVolume(50)
        radio.makeRoom(for: 1)
        #expect(radio.newStates() == [sent(blue, volume: 50)])
        radio.makeRoom(for: 1)
        #expect(radio.newStates() == [sent(red, volume: 50)])
    }

    @Test func aPhoneThatLeavesWhileTheRadioIsBusyGetsNothing() {
        radio.room = 0
        setVolume(40)
        radio.report(.unsubscribed(red))
        radio.makeRoom(for: 5)
        #expect(radio.newStates() == [sent(blue, volume: 40)])
    }

    /// The notice that there is room again belongs to the queue of before.
    @Test func aRadioThatWasBusyBeforeItWentOffIsFreeAgain() {
        radio.room = 0
        setVolume(40)
        radio.report(.status(.blocked(.off)))
        radio.room = 5
        radio.report(.status(.ready))
        radio.report(.subscribed(red))
        #expect(radio.newStates() == [])
        setVolume(50)
        #expect(radio.newStates() == [sent(red, volume: 50)])
    }

    @Test func itsOwnControlsReachEveryPhoneButOnlyWhenSomethingIsNew() {
        setVolume(50)
        #expect(radio.newStates() == [sent(red, volume: 50), sent(blue, volume: 50)])
        setVolume(50)
        #expect(radio.newStates() == [])
    }

    /// One minute of sound twice is one percent, so the first minute must not get lost.
    @Test func theBatteryRunsDownAlsoWhenNothingWasSent() {
        speaker.change { $0.apply(.setPlaying(true)) }
        _ = radio.newStates()
        speaker.change { $0.drainBattery(afterPlayingFor: .seconds(60)) }
        #expect(radio.newStates() == [])
        speaker.change { $0.drainBattery(afterPlayingFor: .seconds(60)) }
        let state: [UInt8] = [1, 0, 1, 30, 99, 0, 0, 0, 0, 0]
        #expect(radio.newStates() == [.init(phone: red, bytes: state), .init(phone: blue, bytes: state)])
    }

    /// The sound until now belongs to the time before the frame. After a pause, it would not count any more.
    @Test func whatTheHookChangesIsKeptAndTheFramesComeOnTopOfIt() {
        speaker.change { $0.apply(.setPlaying(true)) }
        _ = radio.newStates()
        speaker.beforeFrames = { [unowned speaker] in
            speaker.change { $0.drainBattery(afterPlayingFor: .seconds(120)) }
        }
        #expect(radio.write([1, 9, 1, 70], [1, 10, 4, 0]) == .success)
        let steps: [(UUID, [UInt8])] = [
            (red, [1, 0, 1, 30, 99, 0, 0, 0, 0, 0]), (blue, [1, 0, 1, 30, 99, 0, 0, 0, 0, 0]),
            (red, [1, 10, 0, 70, 99, 0, 0, 0, 0, 0]), (blue, [1, 0, 0, 70, 99, 0, 0, 0, 0, 0]),
        ]
        #expect(radio.newStates() == steps.map { .init(phone: $0, bytes: $1) })
    }

    @Test func aSpeakerThatTheHookStopsAppliesNothing() {
        speaker.beforeFrames = { [unowned speaker] in speaker.stop() }
        #expect(radio.write([1, 9, 1, 95]) == .unlikelyError)
        #expect(speaker.state.volume == Volume(percent: 30))
    }
}
