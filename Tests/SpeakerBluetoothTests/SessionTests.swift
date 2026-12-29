import CoreBluetooth
import SpeakerClient
import SpeakerProtocol
import Testing
@testable import SpeakerBluetooth

/// Time stands still, so no limit of the session ever passes. Every sleep ends as if it was cancelled.
private struct StoppedClock: Clock {
    struct Instant: InstantProtocol {
        var time = Duration.zero

        func advanced(by duration: Duration) -> Instant { Instant(time: time + duration) }
        func duration(to other: Instant) -> Duration { other.time - time }
        static func < (left: Instant, right: Instant) -> Bool { left.time < right.time }
    }

    var now: Instant { Instant() }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        throw CancellationError()
    }
}

/// The real session on the finder. The radio is still played by the test.
@MainActor @Suite struct SessionTests {
    private let radio = FakeCentral()
    private let session: SpeakerSession

    init() {
        session = SpeakerSession(finder: BluetoothFinder(radio: radio), clock: StoppedClock())
        session.startSearch()
        radio.report(.status(.ready))
        radio.report(.heard(kitchen.id, advertisedName: "Kitchen", cachedName: nil))
    }

    private func connect() {
        session.connect(to: kitchen)
        radio.report(.connected(kitchen.id))
        radio.report(.news(.services([.speakerService]), from: kitchen.id))
        radio.report(.news(.characteristics([.command, .state]), from: kitchen.id))
        radio.report(.news(.subscribed(true), from: kitchen.id))
        radio.report(.news(.value(Data([1, 0, 0, 30, 100, 0, 0, 0, 0, 0])), from: kitchen.id))
        _ = radio.newCalls()
    }

    private func speaker(volume: Int) -> SpeakerState {
        SpeakerState(
            volume: Volume(percent: volume), equalizer: .flat, isPlaying: false, battery: Battery(percent: 100)
        )
    }

    @Test func aCommandGoesOutAndItsAnswerComesBack() {
        connect()
        #expect(session.state == .connected(to: kitchen, showing: speaker(volume: 30)))
        session.send(.setVolume(Volume(percent: 70)))
        #expect(radio.newCalls() == [.carryOut(.write(Data([1, 1, 1, 70])), kitchen.id)])
        radio.report(.news(.written(nil), from: kitchen.id))
        radio.report(.news(.value(Data([1, 1, 0, 70, 100, 0, 0, 0, 0, 0])), from: kitchen.id))
        #expect(session.state == .connected(to: kitchen, showing: speaker(volume: 70)))
        session.disconnect()
        #expect(radio.newCalls() == [.cancel(kitchen.id)])
    }

    @Test(arguments: [true, false]) func bluetoothOffBlocksThePhoneAndLeavesTheRadioAlone(wasConnected: Bool) {
        if wasConnected { connect() } else { session.connect(to: kitchen) }
        _ = radio.newCalls()
        radio.report(.status(.blocked(.off)))
        #expect(session.state == .blocked(.off))
        #expect(radio.newCalls() == [])
        session.disconnect()
        #expect(radio.newCalls() == [])
    }

    @Test func aResetWhileConnectedStartsTheTries() {
        connect()
        radio.report(.status(.unclear))
        #expect(session.state == .reconnecting(to: kitchen, last: speaker(volume: 30), attempt: 1))
        #expect(radio.newCalls() == [])
        session.disconnect()
    }
}
