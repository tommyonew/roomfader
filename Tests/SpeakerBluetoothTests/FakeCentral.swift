import CoreBluetooth
import SpeakerClient
import Testing
@testable import SpeakerBluetooth

let kitchen = NearbySpeaker(id: UUID(), name: "Kitchen")
let bath = NearbySpeaker(id: UUID(), name: "Bath")

/// Stands in for CoreBluetooth and does only what a test tells it to do. It proves the order of our own steps,
/// and nothing about a radio.
@MainActor final class FakeCentral: CentralRadio {
    enum Call: Equatable {
        case turnOn, scan, stopScan
        case connect(UUID), cancel(UUID)
        case carryOut(LinkOrder, UUID)
    }

    var onEvent: ((CentralEvent) -> Void)?
    var known: Set<UUID> = [kitchen.id, bath.id]
    /// What the peripheral says about itself. Cancelling doesn't wait, so it can stay false for a while.
    var saysDisconnected = true
    private var calls: [Call] = []
    private var isOn = false

    /// The calls since the last time that somebody asked.
    func newCalls() -> [Call] {
        defer { calls = [] }
        return calls
    }

    func report(_ event: CentralEvent) {
        if case .status(let status) = event { isOn = status == .ready }
        onEvent?(event)
    }

    /// Everything until the link is subscribed and has asked for the state.
    func finishOpening() {
        report(.connected(kitchen.id))
        report(.news(.services([.speakerService]), from: kitchen.id))
        report(.news(.characteristics([.command, .state]), from: kitchen.id))
        report(.news(.subscribed(true), from: kitchen.id))
        calls = []
    }

    func turnOn() { calls.append(.turnOn) }
    func scan() { note(.scan) }
    func stopScan() { note(.stopScan) }
    func connect(_ speaker: UUID) { note(.connect(speaker)) }
    func cancel(_ speaker: UUID) { note(.cancel(speaker)) }
    func carryOut(_ order: LinkOrder, on speaker: UUID) { note(.carryOut(order, speaker)) }
    func isDisconnected(_ speaker: UUID) -> Bool { saysDisconnected }

    func knows(_ speaker: UUID) -> Bool {
        checkIsOn("knows")
        return known.contains(speaker)
    }

    private func note(_ call: Call) {
        checkIsOn("\(call)")
        calls.append(call)
    }

    /// The header of CBCentralManager: commands should only be issued when the state is "powered on".
    private func checkIsOn(_ call: String) {
        if !isOn { Issue.record("\(call) was called while Bluetooth is not on") }
    }
}

/// Collects what a finder or a link reports.
@MainActor final class Log<Event> {
    private var events: [Event] = []

    func add(_ event: Event) { events.append(event) }

    /// The events since the last time that somebody asked.
    func new() -> [Event] {
        defer { events = [] }
        return events
    }
}
