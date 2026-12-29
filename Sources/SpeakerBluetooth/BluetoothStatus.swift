import CoreBluetooth
import SpeakerClient

enum BluetoothStatus: Equatable {
    case ready
    case blocked(BluetoothProblem)
    case unclear

    init(_ state: CBManagerState, _ authorization: CBManagerAuthorization) {
        self = .unclear
    }

    var keepsPeripherals: Bool { false }
}
