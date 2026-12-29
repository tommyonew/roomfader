import CoreBluetooth
import SpeakerHost
import Testing
@testable import SpeakerBluetooth

let red = UUID()
let blue = UUID()

/// Stands in for CoreBluetooth on the speaker side and does only what a test tells it to do.
/// It proves the order of our own steps, and nothing about a radio.
@MainActor final class FakePeripheral: PeripheralRadio {
    enum Call: Equatable {
        case turnOn, offerService, withdraw
        case advertise(String)
    }

    struct Sent: Equatable {
        let phone: UUID
        let bytes: [UInt8]
    }

    var onEvent: ((PeripheralEvent) -> Void)?
    var onRead: (UUID, Int) -> Result<Data, CBATTError> = { _, _ in .failure(CBATTError(.unlikelyError)) }
    var onWrite: ([PhoneWrite]) -> CBATTError.Code = { _ in .unlikelyError }
    /// How many states still fit in the queue of the system.
    var room = Int.max
    private(set) var refusals = 0
    /// What a phone finds. By the header, "powered off" only pauses the advertising, and the services stay.
    /// Every state below that clears them.
    private(set) var hasService = false
    private var calls: [Call] = []
    private var sent: [Sent] = []
    private var isOn = false

    /// The calls since the last time that somebody asked. The same goes for the states.
    func newCalls() -> [Call] {
        defer { calls = [] }
        return calls
    }

    func newStates() -> [Sent] {
        defer { sent = [] }
        return sent
    }

    func report(_ event: PeripheralEvent) {
        if case .status(let status) = event {
            isOn = status == .ready
            if !isOn, status != .blocked(.off) { hasService = false }
        }
        onEvent?(event)
    }

    func makeRoom(for states: Int) {
        room = states
        report(.readyToSend)
    }

    func write(_ frames: [UInt8]..., from phone: UUID = red) -> CBATTError.Code {
        onWrite(frames.map { PhoneWrite(phone: phone, offset: 0, value: Data($0)) })
    }

    func turnOn() { calls.append(.turnOn) }
    func offerService() {
        note(.offerService)
        hasService = true
    }

    func withdraw() {
        note(.withdraw)
        hasService = false
    }

    func advertise(as name: String) { note(.advertise(name)) }

    func send(_ state: Data, to phone: UUID) -> Bool {
        checkIsOn("send")
        guard room > 0 else {
            refusals += 1
            return false
        }
        room -= 1
        sent.append(Sent(phone: phone, bytes: [UInt8](state)))
        return true
    }

    private func note(_ call: Call) {
        checkIsOn("\(call)")
        calls.append(call)
    }

    private func checkIsOn(_ call: String) {
        if !isOn { Issue.record("\(call) was called while Bluetooth is not on") }
    }
}
