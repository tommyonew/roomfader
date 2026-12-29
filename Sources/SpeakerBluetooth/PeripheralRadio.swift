import CoreBluetooth

/// What the speaker side asks of CoreBluetooth. `SystemPeripheral` is the real one, and the tests have their own.
/// A phone is only its id here, because `CBCentral` and `CBATTRequest` can't be made in a test.
@MainActor protocol PeripheralRadio: AnyObject {
    var onEvent: ((PeripheralEvent) -> Void)? { get set }
    /// The state for this phone, from the byte at the offset on.
    var onRead: (_ phone: UUID, _ offset: Int) -> Result<Data, CBATTError> { get set }
    /// One answer for all writes of one callback.
    var onWrite: ([PhoneWrite]) -> CBATTError.Code { get set }

    /// Makes the manager, and the system may then ask for permission. Only this call may come before Bluetooth is on.
    func turnOn()
    /// Removes what is left of an earlier offer first.
    func offerService()
    func advertise(as name: String)
    /// Ends the advertising and removes the service.
    func withdraw()
    /// False if the queue of the system is full. It reports `readyToSend` later.
    func send(_ state: Data, to phone: UUID) -> Bool
}

enum PeripheralEvent {
    case status(BluetoothStatus)
    case serviceAdded((any Error)?), advertisingStarted((any Error)?)
    case subscribed(UUID), unsubscribed(UUID)
    case readyToSend
}

struct PhoneWrite {
    let phone: UUID, offset: Int, value: Data
}
