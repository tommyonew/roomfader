import CoreBluetooth

/// Passes the calls of the speaker side on to CoreBluetooth, and its callbacks back. It decides nothing.
/// No test covers this file, because a test must not make a manager. Only a real iPhone can show that it works.
@MainActor final class SystemPeripheral: NSObject, PeripheralRadio {
    var onEvent: ((PeripheralEvent) -> Void)?
    var onRead: (UUID, Int) -> Result<Data, CBATTError> = { _, _ in .failure(CBATTError(.unlikelyError)) }
    var onWrite: ([PhoneWrite]) -> CBATTError.Code = { _ in .unlikelyError }
    private var manager: CBPeripheralManager?
    private var state: CBMutableCharacteristic?
    private var phones: [UUID: CBCentral] = [:]

    func turnOn() {
        guard manager == nil else { return }
        // The app says itself that Bluetooth is off, so the system doesn't have to.
        let options = [CBPeripheralManagerOptionShowPowerAlertKey: false]
        manager = CBPeripheralManager(delegate: self, queue: .main, options: options)
    }

    /// The values are nil, so that the system asks for them each time.
    func offerService() {
        let command = CBMutableCharacteristic(type: .command, properties: .write, value: nil, permissions: .writeable)
        let state = CBMutableCharacteristic(
            type: .state, properties: [.read, .notify], value: nil, permissions: .readable
        )
        let service = CBMutableService(type: .speakerService, primary: true)
        service.characteristics = [command, state]
        self.state = state
        withdraw()
        manager?.add(service)
    }

    /// Stops first, because starting a second time is an error.
    func advertise(as name: String) {
        manager?.stopAdvertising()
        let services = [CBUUID.speakerService]
        manager?.startAdvertising([CBAdvertisementDataLocalNameKey: name, CBAdvertisementDataServiceUUIDsKey: services])
    }

    func withdraw() {
        manager?.stopAdvertising()
        manager?.removeAllServices()
    }

    /// Without a phone there is nothing to send, so nothing has to wait either.
    func send(_ data: Data, to phone: UUID) -> Bool {
        guard let manager, let state, let central = phones[phone] else { return true }
        return manager.updateValue(data, for: state, onSubscribedCentrals: [central])
    }
}

extension SystemPeripheral: @MainActor CBPeripheralManagerDelegate {
    func peripheralManagerDidUpdateState(_ manager: CBPeripheralManager) {
        onEvent?(.status(BluetoothStatus(manager.state, CBPeripheralManager.authorization)))
    }

    func peripheralManager(_: CBPeripheralManager, didAdd _: CBService, error: (any Error)?) {
        logError(error, in: "didAddService")
        onEvent?(.serviceAdded(error))
    }

    func peripheralManagerDidStartAdvertising(_: CBPeripheralManager, error: (any Error)?) {
        logError(error, in: "didStartAdvertising")
        onEvent?(.advertisingStarted(error))
    }

    func peripheralManager(_: CBPeripheralManager, central phone: CBCentral, didSubscribeTo _: CBCharacteristic) {
        phones[phone.identifier] = phone
        onEvent?(.subscribed(phone.identifier))
    }

    func peripheralManager(_: CBPeripheralManager, central phone: CBCentral, didUnsubscribeFrom _: CBCharacteristic) {
        phones[phone.identifier] = nil
        onEvent?(.unsubscribed(phone.identifier))
    }

    func peripheralManagerIsReady(toUpdateSubscribers _: CBPeripheralManager) {
        onEvent?(.readyToSend)
    }

    func peripheralManager(_ manager: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        switch onRead(request.central.identifier, request.offset) {
        case .success(let value):
            request.value = value
            manager.respond(to: request, withResult: .success)
        case .failure(let error): manager.respond(to: request, withResult: error.code)
        }
    }

    /// The whole list gets one answer. After a failure, the header wants it for the request that failed. Apple's page
    /// for this callback wants it for the first one in every case, and this follows the page.
    func peripheralManager(_ manager: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        let writes = requests.map {
            PhoneWrite(phone: $0.central.identifier, offset: $0.offset, value: $0.value ?? Data())
        }
        requests.first.map { manager.respond(to: $0, withResult: onWrite(writes)) }
    }
}
