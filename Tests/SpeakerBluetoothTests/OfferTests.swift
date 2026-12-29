import CoreBluetooth
import Observation
import SpeakerClient
import SpeakerHost
import SpeakerProtocol
import Synchronization
import Testing
@testable import SpeakerBluetooth

@MainActor @Suite struct OfferTests {
    private let radio = FakePeripheral()
    private let speaker: BluetoothSpeaker

    init() { speaker = BluetoothSpeaker(radio: radio) }

    @Test func offersTheServiceFirstAndThenAdvertisesTheName() {
        #expect(speaker.advertising == .stopped)
        #expect(radio.newCalls() == [])
        speaker.begin(name: "Kitchen")
        #expect(radio.newCalls() == [.turnOn])
        #expect(speaker.advertising == .starting)
        radio.report(.status(.ready))
        #expect(radio.newCalls() == [.offerService])
        radio.report(.serviceAdded(nil))
        #expect(radio.newCalls() == [.advertise("Kitchen")])
        #expect(speaker.advertising == .starting)
        radio.report(.advertisingStarted(nil))
        #expect(speaker.advertising == .running)
    }

    @Test func beginsAtOnceWhileBluetoothIsOnAndOnlyOnce() {
        speaker.begin(name: "Garden")
        radio.report(.status(.ready))
        speaker.stop()
        _ = radio.newCalls()
        speaker.begin(name: "Kitchen")
        speaker.begin(name: "Bath")
        #expect(radio.newCalls() == [.turnOn, .offerService])
        radio.report(.serviceAdded(nil))
        #expect(radio.newCalls() == [.advertise("Kitchen")])
    }

    @Test func stoppingTakesTheServiceAwayAndForgetsThePhones() {
        speaker.stop()
        #expect(radio.newCalls() == [])
        speaker.begin(name: "Kitchen")
        radio.report(.status(.ready))
        radio.report(.serviceAdded(nil))
        radio.report(.advertisingStarted(nil))
        radio.report(.subscribed(red))
        _ = radio.newCalls()
        speaker.stop()
        #expect(radio.newCalls() == [.withdraw])
        #expect(speaker.advertising == .stopped)
        #expect(speaker.phoneCount == 0)
        speaker.stop()
        #expect(radio.newCalls() == [])
    }

    @Test func aCallbackThatComesAfterTheStopChangesNothing() {
        radio.report(.status(.ready))
        speaker.begin(name: "Kitchen")
        speaker.stop()
        _ = radio.newCalls()
        radio.report(.serviceAdded(nil))
        radio.report(.serviceAdded(CBError(.unknown)))
        radio.report(.advertisingStarted(nil))
        radio.report(.advertisingStarted(CBError(.unknown)))
        radio.report(.subscribed(red))
        #expect(radio.newCalls() == [])
        #expect(speaker.advertising == .stopped)
        #expect(speaker.phoneCount == 0)
    }

    /// The fake radio fails the test when it is called while Bluetooth is off.
    @Test func withoutBluetoothTheRadioIsLeftAlone() {
        speaker.begin(name: "Kitchen")
        radio.report(.status(.ready))
        radio.report(.status(.blocked(.off)))
        _ = radio.newCalls()
        radio.report(.serviceAdded(nil))
        radio.report(.advertisingStarted(nil))
        radio.report(.subscribed(red))
        #expect(speaker.advertising == .starting)
        #expect(speaker.phoneCount == 0)
        speaker.change { $0.apply(.setVolume(Volume(percent: 50))) }
        speaker.stop()
        speaker.begin(name: "Bath")
        #expect(radio.newCalls() == [.turnOn])
        #expect(speaker.advertising == .starting)
        #expect(speaker.state.volume == Volume(percent: 50))
    }

    @Test(arguments: [BluetoothStatus.blocked(.off), .unclear])
    func afterBluetoothWasAwayEverythingIsOfferedAgainAndThePhonesAreForgotten(status: BluetoothStatus) {
        speaker.begin(name: "Kitchen")
        radio.report(.status(.ready))
        radio.report(.serviceAdded(nil))
        radio.report(.advertisingStarted(nil))
        radio.report(.subscribed(red))
        radio.report(.subscribed(blue))
        #expect(radio.write([1, 9, 1, 70]) == .success)
        #expect(speaker.phoneCount == 2)
        _ = radio.newCalls()
        _ = radio.newStates()

        radio.report(.status(status))
        #expect(speaker.phoneCount == 0)
        #expect(speaker.advertising == .starting)
        radio.report(.status(.ready))
        #expect(radio.newCalls() == [.offerService])
        radio.report(.serviceAdded(nil))
        #expect(radio.newCalls() == [.advertise("Kitchen")])

        speaker.change { $0.apply(.setVolume(Volume(percent: 50))) }
        #expect(radio.newStates() == [])
        #expect(radio.onRead(red, 0) == .success(Data([1, 0, 0, 50, 100, 0, 0, 0, 0, 0])))
    }

    @Test func anErrorOfTheSystemIsShownAndANewBeginTriesAgain() {
        radio.report(.status(.ready))
        speaker.begin(name: "Kitchen")
        _ = radio.newCalls()
        radio.report(.serviceAdded(CBError(.operationNotSupported)))
        #expect(speaker.advertising == .failed(code: 13))
        #expect(radio.newCalls() == [])

        speaker.stop()
        speaker.begin(name: "Kitchen")
        #expect(radio.newCalls() == [.withdraw, .turnOn, .offerService])
        radio.report(.serviceAdded(nil))
        radio.report(.advertisingStarted(CBError(.alreadyAdvertising)))
        #expect(speaker.advertising == .failed(code: 9))
    }

    /// Stopped and begun again before the first answer came. So there are two answers, and the last one counts.
    @Test func withoutAServiceItIsNeverCalledRunning() {
        beginTwice()
        radio.report(.serviceAdded(nil))
        radio.report(.serviceAdded(CBError(.operationNotSupported)))
        radio.report(.advertisingStarted(nil))
        #expect(speaker.advertising == .failed(code: 13))
        #expect(radio.write([1, 9, 1, 95]) == .unlikelyError)
    }

    @Test func anErrorOfTheFirstOfferDoesNotHideTheSecondOne() {
        beginTwice()
        radio.report(.serviceAdded(CBError(.operationNotSupported)))
        radio.report(.serviceAdded(nil))
        radio.report(.advertisingStarted(CBError(.alreadyAdvertising)))
        radio.report(.advertisingStarted(nil))
        #expect(speaker.advertising == .running)
    }

    private func beginTwice() {
        speaker.begin(name: "Kitchen")
        radio.report(.status(.ready))
        speaker.stop()
        speaker.begin(name: "Kitchen")
    }

    @Test func showsWhyBluetoothCannotBeUsed() {
        #expect(speaker.problem == nil)
        let steps: [(BluetoothStatus, BluetoothProblem?)] = [
            (.unclear, nil), (.blocked(.notAllowed), .notAllowed), (.blocked(.off), .off), (.unclear, .off),
            (.ready, nil), (.unclear, nil), (.blocked(.notSupported), .notSupported),
        ]
        for (status, problem) in steps {
            radio.report(.status(status))
            #expect(speaker.problem == problem)
        }
    }

    /// The window of the Mac app follows these four.
    @Test func everythingThatAWindowShowsIsObserved() {
        speaker.begin(name: "Kitchen")
        radio.report(.status(.ready))
        radio.report(.serviceAdded(nil))
        #expect(changes({ _ = $0.advertising }) { radio.report(.advertisingStarted(nil)) })
        #expect(changes({ _ = $0.phoneCount }) { radio.report(.subscribed(red)) })
        #expect(changes({ _ = $0.state }) { _ = radio.write([1, 9, 1, 70]) })
        #expect(changes({ _ = $0.problem }) { radio.report(.status(.blocked(.off))) })
    }

    private func changes(_ read: (BluetoothSpeaker) -> Void, when act: () -> Void) -> Bool {
        let isChanged = Mutex(false)
        withObservationTracking { read(speaker) } onChange: { isChanged.withLock { $0 = true } }
        act()
        return isChanged.withLock { $0 }
    }
}
