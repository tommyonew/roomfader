import CoreBluetooth
import Observation
import SpeakerClient
import SpeakerHost
import SpeakerProtocol

@MainActor @Observable public final class BluetoothSpeaker {
    public enum Advertising: Equatable, Sendable {
        case stopped, starting, running
        case failed(code: Int)
    }

    public var state: SpeakerState { SpeakerHost<UUID>().state }
    public var phoneCount: Int { -1 }
    public private(set) var problem: BluetoothProblem?
    public private(set) var advertising = Advertising.failed(code: -1)
    @ObservationIgnored public var beforeEachFrame: (@MainActor (inout SpeakerHost<UUID>) -> Void)?

    init(radio: any PeripheralRadio) {}

    public func begin(name: String) {}
    public func stop() {}
    public func change(_ change: (inout SpeakerHost<UUID>) -> Void) {}
}
