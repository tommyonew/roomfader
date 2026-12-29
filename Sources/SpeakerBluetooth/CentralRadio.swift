import CoreBluetooth

/// What the phone side asks of CoreBluetooth. `SystemCentral` is the real one, and the tests have their own.
/// A speaker is only its id here, because `CBPeripheral` can't be made in a test.
@MainActor protocol CentralRadio: AnyObject {
    var onEvent: ((CentralEvent) -> Void)? { get set }

    /// The first call makes the manager, and the system may then ask the person for permission.
    /// This is the only call that is allowed before Bluetooth is ready.
    func turnOn()
    func scan()
    func stopScan()
    /// False if the system has no peripheral for this id any more.
    func knows(_ speaker: UUID) -> Bool
    func isDisconnected(_ speaker: UUID) -> Bool
    func connect(_ speaker: UUID)
    func cancel(_ speaker: UUID)
    func carryOut(_ order: LinkOrder, on speaker: UUID)
}

enum CentralEvent {
    case status(BluetoothStatus)
    case heard(UUID, advertisedName: String?, cachedName: String?)
    case connected(UUID)
    /// A connection is over, or an attempt has failed.
    case goodbye(UUID)
    case news(LinkNews, from: UUID)
}

enum LinkOrder: Equatable {
    case findService, findCharacteristics, subscribe, read
    case write(Data)
}

/// The answers on a connection. After an error, the lists are empty and the value is nil.
enum LinkNews {
    case services([CBUUID])
    case characteristics([CBUUID])
    case subscribed(Bool)
    /// A notification or the answer to a read. CoreBluetooth doesn't say which.
    case value(Data?)
    case written((any Error)?)
    case servicesRemoved([CBUUID])
}
