import CoreBluetooth
import SpeakerClient

/// What a state of CoreBluetooth means for both sides.
enum BluetoothStatus: Equatable {
    case ready
    case blocked(BluetoothProblem)
    /// The system doesn't know yet, or not any more. Nobody is told, but every connection is dead.
    case unclear

    init(_ state: CBManagerState, _ authorization: CBManagerAuthorization) {
        self = switch state {
        case .poweredOn: .ready
        case .poweredOff: .blocked(.off)
        case .unsupported: .blocked(.notSupported)
        // The person may still be looking at the question.
        case .unauthorized: authorization == .notDetermined ? .unclear : .blocked(.notAllowed)
        case .unknown, .resetting: .unclear
        @unknown default: .unclear
        }
    }

    /// Below "powered off", the system makes every peripheral invalid.
    var keepsPeripherals: Bool { self == .ready || self == .blocked(.off) }
}
