import CoreBluetooth
import Observation
import SpeakerClient
import SpeakerHost
import SpeakerProtocol

/// The speaker for every phone nearby. It owns the state, and each phone gets every change of it.
@MainActor @Observable public final class BluetoothSpeaker {
    public enum Advertising: Equatable, Sendable {
        case stopped, running
        /// Begun, but Bluetooth or the system is not ready yet.
        case starting
        /// The system refused, with this code. After `stop`, `begin` tries again.
        case failed(code: Int)
    }

    public var state: SpeakerState { host.state }
    /// The phones that subscribed to the state. CoreBluetooth doesn't tell a speaker about any other connection.
    public var phoneCount: Int { phones.count }
    /// Why Bluetooth can't be used, or nil. While the system doesn't know, the last answer stays.
    public private(set) var problem: BluetoothProblem?
    public private(set) var advertising = Advertising.stopped
    /// Runs before each frame of a phone is applied, and not for a refused one. Report the sound until now here:
    /// the frame can be a pause. Change only the host that it gets.
    @ObservationIgnored public var beforeEachFrame: (@MainActor (inout SpeakerHost<UUID>) -> Void)?

    private let radio: any PeripheralRadio
    private var host = SpeakerHost<UUID>()
    private var phones: [UUID] = []
    /// The phones that don't have the newest state yet. It is made when it is sent, so an old one never waits.
    @ObservationIgnored private var phonesInLine: [UUID] = []
    @ObservationIgnored private var isRadioBusy = false
    @ObservationIgnored private var isReady = false
    /// Nil while the speaker is stopped.
    @ObservationIgnored private var name: String?
    private var isOffering: Bool { isReady && name != nil }

    /// `begin` asks the person for permission, and not this call.
    public convenience init() { self.init(radio: SystemPeripheral()) }

    init(radio: any PeripheralRadio) {
        self.radio = radio
        radio.onEvent = { [weak self] in self?.receive($0) }
        radio.onRead = { [weak self] in self?.read(by: $0, from: $1) ?? .failure(CBATTError(.unlikelyError)) }
        radio.onWrite = { [weak self] in self?.apply($0) ?? .unlikelyError }
    }

    /// Phones find the speaker by this name. There is room for about ten letters, and the system cuts a longer one.
    public func begin(name: String) {
        guard self.name == nil else { return }
        self.name = name
        radio.turnOn()
        offer()
    }

    public func stop() {
        if isOffering { radio.withdraw() }
        name = nil
        advertising = .stopped
        forgetPhones()
    }

    /// For the speaker's own controls and its battery. The phones hear of it only when the state is another one.
    public func change(_ change: (inout SpeakerHost<UUID>) -> Void) {
        // A copy, so that the change may also read this speaker.
        var next = host
        change(&next)
        let isNew = next.state != host.state
        host = next
        if isNew { sendToEveryPhone() }
    }

    private func receive(_ event: PeripheralEvent) {
        switch event {
        case .status(let status): follow(status)
        case .serviceAdded(nil): if isReady, let name { radio.advertise(as: name) }
        case .advertisingStarted(nil) where isOffering: advertising = .running
        case .serviceAdded(let error?) where isOffering, .advertisingStarted(let error?) where isOffering:
            advertising = .failed(code: (error as NSError).code)
        case .subscribed(let phone) where isOffering:
            host.subscribe(phone)
            if !phones.contains(phone) { phones.append(phone) }
        // It was on the way when the speaker stopped or Bluetooth went off.
        case .serviceAdded, .advertisingStarted, .subscribed: break
        case .unsubscribed(let phone): forget(phone)
        case .readyToSend:
            isRadioBusy = false
            sendToPhonesInLine()
        }
    }

    private func follow(_ status: BluetoothStatus) {
        isReady = status == .ready
        if case .blocked(let reason) = status { problem = reason } else if isReady { problem = nil }
        forgetPhones()
        if name != nil { offer() }
    }

    private func offer() {
        advertising = .starting
        if isReady { radio.offerService() }
    }

    /// All frames of one callback or none, as the header of `CBPeripheralManager` asks.
    private func apply(_ writes: [PhoneWrite]) -> CBATTError.Code {
        // No frame needs a second packet, so nothing may start in the middle.
        guard writes.allSatisfy({ $0.offset == 0 }) else { return .invalidOffset }
        var next = host
        do {
            // All are read once before, so that the hook doesn't run for a frame that is refused.
            for write in writes { _ = try CommandFrame(data: write.value) }
            for write in writes {
                beforeEachFrame?(&next)
                try next.receive(write.value, from: write.phone)
            }
        } catch { return .requestNotSupported }
        host = next
        sendToEveryPhone()
        return .success
    }

    private func read(by phone: UUID, from offset: Int) -> Result<Data, CBATTError> {
        let state = host.stateFrame(for: phone).data
        guard (0...state.count).contains(offset) else { return .failure(CBATTError(.invalidOffset)) }
        return .success(Data(state.dropFirst(offset)))
    }

    /// A phone that already waits keeps its place. Otherwise the first ones would be served again and again.
    private func sendToEveryPhone() {
        phonesInLine += phones.filter { !phonesInLine.contains($0) }
        sendToPhonesInLine()
    }

    private func sendToPhonesInLine() {
        while !isRadioBusy, let phone = phonesInLine.first {
            isRadioBusy = !radio.send(host.stateFrame(for: phone).data, to: phone)
            if !isRadioBusy { phonesInLine.removeFirst() }
        }
    }

    private func forget(_ phone: UUID) {
        host.unsubscribe(phone)
        phones.removeAll { $0 == phone }
        phonesInLine.removeAll { $0 == phone }
    }

    private func forgetPhones() {
        phones.forEach(forget)
        // The notice that there is room again belonged to the queue of before.
        isRadioBusy = false
    }
}
