import CoreBluetooth
import SpeakerClient
import SpeakerProtocol
import Testing
@testable import SpeakerBluetooth

/// The real session on the finder. The radio is still played by the test.
@MainActor @Suite(.timeLimit(.minutes(1))) struct SessionTests {
    private let radio = FakeCentral()
    private let clock = TestClock()
    private let session: SpeakerSession

    init() {
        session = SpeakerSession(finder: BluetoothFinder(radio: radio), clock: clock)
        session.startSearch()
        radio.report(.status(.ready))
        radio.report(.heard(kitchen.id, advertisedName: "Kitchen", cachedName: nil))
    }

    private func connect() {
        session.connect(to: kitchen)
        radio.finishOpening()
        radio.report(.news(.value(Data([1, 0, 0, 30, 100, 0, 0, 0, 0, 0])), from: kitchen.id))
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

    /// A speaker out of reach is the normal case. Here nothing is ever heard of a cancelled attempt, and the
    /// peripheral doesn't call itself disconnected either. The times are the waits of SPEC 5 and
    /// 8 seconds for each try.
    @Test func allFiveTriesReachTheRadioAlsoWhenItStaysSilent() async {
        connect()
        radio.report(.goodbye(kitchen.id))
        radio.saysDisconnected = false
        var times: [Double] = []
        for halfSeconds in 1...120 {
            await clock.advance(by: .milliseconds(500))
            if radio.newCalls().contains(.connect(kitchen.id)) { times.append(Double(halfSeconds) / 2) }
        }
        #expect(times == [0.5, 9.5, 19.5, 31.5, 47.5])
        #expect(session.state == .lost(kitchen))
    }
}
