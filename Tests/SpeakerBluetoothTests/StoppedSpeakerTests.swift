import CoreBluetooth
import SpeakerHost
import SpeakerProtocol
import Testing
@testable import SpeakerBluetooth

private let volume95: [UInt8] = [1, 9, 1, 95]
private let play: [UInt8] = [1, 9, 4, 1]

/// The speaker must never get loud by surprise. So a phone that is still connected can't use one that was stopped.
@MainActor @Suite struct StoppedSpeakerTests {
    private let radio = FakePeripheral()
    private let speaker: BluetoothSpeaker

    init() { speaker = BluetoothSpeaker(radio: radio) }

    private func begin() {
        speaker.begin(name: "Kitchen")
        radio.report(.status(.ready))
        radio.report(.serviceAdded(nil))
        radio.report(.advertisingStarted(nil))
        radio.report(.subscribed(red))
        _ = radio.newCalls()
    }

    private func expectNobodyIsServed() {
        var hookRuns = 0
        speaker.beforeFrames = { hookRuns += 1 }
        for frame in [volume95, play] { #expect(radio.write(frame) == .unlikelyError) }
        #expect(hookRuns == 0)
        #expect(radio.onRead(red, 0) == .failure(CBATTError(.unlikelyError)))
        #expect(speaker.state == SpeakerHost<UUID>().state)
        #expect(radio.newStates() == [])
    }

    @Test func aCommandThatComesAfterTheStopIsRefused() {
        begin()
        speaker.stop()
        expectNobodyIsServed()
    }

    /// While Bluetooth is off, the service can't be taken away, and it is still there afterwards.
    @Test(arguments: [BluetoothStatus.blocked(.off), .unclear])
    func aSpeakerThatWasStoppedWithoutBluetoothIsTakenAwayLater(status: BluetoothStatus) {
        begin()
        radio.report(.status(status))
        expectNobodyIsServed()
        speaker.stop()
        #expect(radio.newCalls() == [])
        radio.report(.status(.ready))
        #expect(radio.newCalls() == [.withdraw])
        #expect(speaker.advertising == .stopped)
        expectNobodyIsServed()
    }

    /// The command was on the way to the speaker of before, and the new one isn't there yet.
    @Test func aCommandFromBeforeTheNewBeginIsRefused() {
        begin()
        speaker.stop()
        speaker.begin(name: "Bath")
        expectNobodyIsServed()
        radio.report(.serviceAdded(nil))
        #expect(radio.write(volume95) == .success)
    }

    /// Every order of seven steps. The fake radio also fails the test when it is called while Bluetooth is off.
    @Test func noOrderOfStepsLeavesAStoppedSpeakerBehind() {
        let fault = (0..<(5 * 5 * 5 * 5 * 5 * 5 * 5)).lazy.compactMap { faultAfterSevenSteps(in: $0) }.first
        #expect(fault == nil)
    }

    private func faultAfterSevenSteps(in order: Int) -> String? {
        let radio = FakePeripheral(), speaker = BluetoothSpeaker(radio: radio)
        var isBegun = false, isOn = false, rest = order, volume = 30
        for step in 1...7 {
            switch rest % 5 {
            case 0: speaker.begin(name: "Kitchen"); isBegun = true
            case 1: speaker.stop(); isBegun = false
            case 2: radio.report(.status(.ready)); isOn = true
            case 3: radio.report(.status(.blocked(.off))); isOn = false
            default: radio.report(.status(.unclear)); isOn = false
            }
            rest /= 5
            if radio.newCalls().contains(.offerService) { radio.report(.serviceAdded(nil)) }
            let isOffered = isBegun && isOn
            if isOn, radio.hasService != isBegun { return "order \(order), step \(step): the service is wrong" }
            let answer = radio.write([1, 9, 1, UInt8(volume + step)])
            if isOffered { volume += step }
            if answer != (isOffered ? .success : .unlikelyError) || speaker.state.volume != Volume(percent: volume) {
                return "order \(order), step \(step): the write got \(answer.rawValue)"
            }
        }
        return nil
    }
}
