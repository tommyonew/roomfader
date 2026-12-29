import CoreBluetooth
import SpeakerHost
import Testing
@testable import SpeakerBluetooth

let red = UUID()
let blue = UUID()

/// Stands in for CoreBluetooth and does only what a test tells it to do. It is a smaller copy of the one
/// in SpeakerBluetoothTests, because two test targets can't share a file. It proves nothing about a radio.
@MainActor final class PlayedRadio: PeripheralRadio {
    var onEvent: ((PeripheralEvent) -> Void)?
    var onRead: (UUID, Int) -> Result<Data, CBATTError> = { _, _ in .failure(CBATTError(.unlikelyError)) }
    var onWrite: ([PhoneWrite]) -> CBATTError.Code = { _ in .unlikelyError }
    private var calls: [String] = []
    private var states: [UUID: [[UInt8]]] = [:]

    /// The calls since the last time that somebody asked. The same goes for the states.
    func newCalls() -> [String] {
        defer { calls = [] }
        return calls
    }

    func newStates(for phone: UUID) -> [[UInt8]] {
        defer { states[phone] = nil }
        return states[phone] ?? []
    }

    func report(_ event: PeripheralEvent) { onEvent?(event) }

    /// The frames of one callback, which the speaker has to take.
    func write(_ frames: [UInt8]..., from phone: UUID = red) {
        #expect(isTaken(frames, from: phone))
    }

    func isTaken(_ frames: [[UInt8]], from phone: UUID = red) -> Bool {
        onWrite(frames.map { PhoneWrite(phone: phone, offset: 0, value: Data($0)) }) == .success
    }

    /// The answer goes to the states of the phone.
    func readState(for phone: UUID) {
        if case .success(let state) = onRead(phone, 0) { _ = send(state, to: phone) }
    }

    func turnOn() { calls.append("turnOn") }
    func offerService() { calls.append("offerService") }
    func advertise(as name: String) { calls.append("advertise \(name)") }
    func withdraw() { calls.append("withdraw") }

    func send(_ state: Data, to phone: UUID) -> Bool {
        states[phone, default: []].append([UInt8](state))
        return true
    }
}
