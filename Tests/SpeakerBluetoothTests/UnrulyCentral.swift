import CoreBluetooth
import Testing
@testable import SpeakerBluetooth

/// A central manager for one speaker that does the unpleasant things that the headers allow: late callbacks,
/// silence after a cancel, attempts that go through all the same, failed steps and lost connections.
/// Where the headers leave something open, the seed decides. Every callback waits in one line, as on the main queue,
/// and remembers for which link it was made. The finder is never told that.
///
/// It leaves out the search, and a `didConnect` that comes after the next link has opened. `SpeakerLine` assumes
/// that this doesn't happen, and only an iPhone can show whether that is true.
@MainActor final class UnrulyCentral: CentralRadio {
    struct Delivery {
        let event: CentralEvent
        let link: Int?
    }

    private enum Phase {
        case over, connecting, connected
        /// Cancelled, and perhaps nothing will ever say that it is over.
        case cancelled(saysDisconnected: Bool)
    }

    var onEvent: ((CentralEvent) -> Void)?
    /// The test sets it before it opens a link. A connection belongs to the newest link at that time.
    var newestLink = 0
    /// Nothing fails any more, so that the end of a run can show that the speaker is still in reach.
    var isCalm = false
    private(set) var underWay: Delivery?
    private(set) var isOn = false
    private(set) var silentCancels = 0
    private(set) var lateGoodbyes = 0
    private(set) var failedSteps = 0
    private var phase = Phase.over
    private var owner = 0
    private var line: [Delivery] = []
    private var unanswered: [LinkOrder] = []
    private var random: SeededRandom

    init(random: SeededRandom) { self.random = random }

    var hasCallbacks: Bool { !line.isEmpty }
    var newestLinkHasConnected: Bool { owner == newestLink }

    func deliverNext() {
        guard !line.isEmpty else { return }
        let next = line.removeFirst()
        if case .goodbye = next.event {
            if next.link != newestLink { lateGoodbyes += 1 }
            if next.link == owner { phase = .over }
        }
        underWay = next
        onEvent?(next.event)
        underWay = nil
    }

    /// The speaker or the air does something by itself.
    func somethingHappens() {
        guard isOn else { return }
        switch phase {
        case .connecting:
            if isCalm || random.chance(3, of: 4) {
                phase = .connected
                enqueue(.connected(kitchen.id))
            } else {
                enqueue(.goodbye(kitchen.id))
                phase = .cancelled(saysDisconnected: random.chance(1, of: 2))
            }
        case .connected:
            if !unanswered.isEmpty {
                answer(unanswered.removeFirst())
            } else if !isCalm, random.chance(1, of: 4) {
                enqueue(.goodbye(kitchen.id))
                phase = .cancelled(saysDisconnected: random.chance(1, of: 2))
            }
        case .over, .cancelled: break
        }
    }

    /// Everything that was connected is dead. The headers don't say whether a goodbye still comes for it.
    func switchTo(_ status: BluetoothStatus) {
        while hasCallbacks { deliverNext() }
        isOn = status == .ready
        if !isOn {
            if case .over = phase {} else if random.chance(1, of: 2) { enqueue(.goodbye(kitchen.id)) }
            phase = .over
            unanswered = []
        }
        underWay = Delivery(event: .status(status), link: nil)
        onEvent?(.status(status))
        underWay = nil
    }

    func turnOn() {}
    func scan() {}
    func stopScan() {}
    func knows(_ speaker: UUID) -> Bool { isOn }

    func isDisconnected(_ speaker: UUID) -> Bool {
        switch phase {
        case .over: true
        case .connecting, .connected: false
        case .cancelled(let saysDisconnected): saysDisconnected
        }
    }

    func connect(_ speaker: UUID) {
        expectIsOn("connect")
        switch phase {
        case .connecting, .connected: Issue.record("a second connection was started while the first one is open")
        case .over, .cancelled: break
        }
        phase = .connecting
        owner = newestLink
        unanswered = []
    }

    func cancel(_ speaker: UUID) {
        expectIsOn("cancel")
        switch phase {
        case .over, .cancelled: break
        case .connected:
            // Commands that are pending may or may not complete.
            while !unanswered.isEmpty, random.chance(1, of: 2) { answer(unanswered.removeFirst()) }
            enqueue(.goodbye(kitchen.id))
            phase = .cancelled(saysDisconnected: random.chance(1, of: 2))
        case .connecting: cancelAttempt()
        }
    }

    func carryOut(_ order: LinkOrder, on speaker: UUID) {
        expectIsOn("\(order)")
        if case .connecting = phase { Issue.record("\(order) before the connection") }
        unanswered.append(order)
    }

    var isConnectionStillReported: Bool {
        line.contains { if case .connected = $0.event { true } else { false } }
    }

    private func cancelAttempt() {
        switch random.next(below: 3) {
        case 0:
            silentCancels += 1
            phase = .cancelled(saysDisconnected: random.chance(1, of: 2))
        case 1:
            enqueue(.goodbye(kitchen.id))
            phase = .cancelled(saysDisconnected: random.chance(1, of: 2))
        default:
            enqueue(.connected(kitchen.id))
            enqueue(.goodbye(kitchen.id))
            phase = .cancelled(saysDisconnected: random.chance(1, of: 2))
        }
    }

    /// The bytes of a state name the link, so that a test can see whose state it was. One of eight steps fails.
    private func answer(_ order: LinkOrder) {
        let isGood = isCalm || random.chance(7, of: 8)
        if !isGood { failedSteps += 1 }
        let error: any Error = random.chance(1, of: 2) ? CBATTError(.requestNotSupported) : CBError(.notConnected)
        let news: LinkNews = switch order {
        case .findService: .services(isGood ? [.speakerService] : [])
        case .findCharacteristics: .characteristics(isGood ? [.command, .state] : [])
        case .subscribe: .subscribed(isGood)
        case .read: .value(isGood ? Data([UInt8(owner)]) : nil)
        case .write: .written(isGood ? nil : error)
        }
        enqueue(.news(news, from: kitchen.id))
    }

    private func enqueue(_ event: CentralEvent) {
        line.append(Delivery(event: event, link: owner))
    }

    private func expectIsOn(_ call: String) {
        if !isOn { Issue.record("\(call) was called while Bluetooth is not on") }
    }
}

struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    mutating func next(below limit: Int) -> Int { Int.random(in: 0..<limit, using: &self) }
    mutating func chance(_ wanted: Int, of all: Int) -> Bool { next(below: all) < wanted }
}
