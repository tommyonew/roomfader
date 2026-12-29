import CoreBluetooth

/// Passes the calls of the phone side on to CoreBluetooth, and its callbacks back. It decides nothing.
/// No test covers this file, because a test must not make a manager. Only a real iPhone can show that it works.
@MainActor final class SystemCentral: NSObject, CentralRadio {
    var onEvent: ((CentralEvent) -> Void)?
    private var manager: CBCentralManager?
    /// A peripheral that nobody holds disappears, and its connection with it.
    private var peripherals: [UUID: CBPeripheral] = [:]

    func turnOn() {
        guard manager == nil else { return }
        // The app says itself that Bluetooth is off, so the system doesn't have to.
        let options = [CBCentralManagerOptionShowPowerAlertKey: false]
        manager = CBCentralManager(delegate: self, queue: .main, options: options)
    }

    func scan() { manager?.scanForPeripherals(withServices: [.speakerService]) }
    func stopScan() { manager?.stopScan() }

    func knows(_ speaker: UUID) -> Bool {
        peripherals[speaker] = peripherals[speaker] ?? manager?.retrievePeripherals(withIdentifiers: [speaker]).first
        return peripherals[speaker] != nil
    }

    func isDisconnected(_ speaker: UUID) -> Bool { peripherals[speaker]?.state == .disconnected }

    func connect(_ speaker: UUID) {
        guard let peripheral = peripherals[speaker] else { return }
        peripheral.delegate = self
        manager?.connect(peripheral)
    }

    func cancel(_ speaker: UUID) {
        if let peripheral = peripherals[speaker] { manager?.cancelPeripheralConnection(peripheral) }
    }

    func carryOut(_ order: LinkOrder, on speaker: UUID) {
        guard let peripheral = peripherals[speaker] else { return }
        let service = peripheral.services?.first { $0.uuid == .speakerService }
        let state = service?.characteristics?.first { $0.uuid == .state }
        let command = service?.characteristics?.first { $0.uuid == .command }
        switch order {
        case .findService: peripheral.discoverServices([.speakerService])
        case .findCharacteristics: service.map { peripheral.discoverCharacteristics([.command, .state], for: $0) }
        case .subscribe: state.map { peripheral.setNotifyValue(true, for: $0) }
        case .read: state.map { peripheral.readValue(for: $0) }
        case .write(let data): command.map { peripheral.writeValue(data, for: $0, type: .withResponse) }
        }
    }
}

extension SystemCentral: @MainActor CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let status = BluetoothStatus(central.state, CBCentralManager.authorization)
        if !status.keepsPeripherals { peripherals = [:] }
        onEvent?(.status(status))
    }

    func centralManager(
        _: CBCentralManager, didDiscover speaker: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber
    ) {
        peripherals[speaker.identifier] = speaker
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        onEvent?(.heard(speaker.identifier, advertisedName: advertisedName, cachedName: speaker.name))
    }

    func centralManager(_: CBCentralManager, didConnect speaker: CBPeripheral) {
        onEvent?(.connected(speaker.identifier))
    }

    func centralManager(_: CBCentralManager, didFailToConnect speaker: CBPeripheral, error: (any Error)?) {
        logError(error, in: "didFailToConnect")
        onEvent?(.goodbye(speaker.identifier))
    }

    func centralManager(_: CBCentralManager, didDisconnectPeripheral speaker: CBPeripheral, error: (any Error)?) {
        logError(error, in: "didDisconnect")
        onEvent?(.goodbye(speaker.identifier))
    }
}

extension SystemCentral: @MainActor CBPeripheralDelegate {
    func peripheral(_ speaker: CBPeripheral, didDiscoverServices error: (any Error)?) {
        logError(error, in: "didDiscoverServices")
        report(.services(error == nil ? speaker.services?.map(\.uuid) ?? [] : []), from: speaker)
    }

    func peripheral(_ speaker: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
        logError(error, in: "didDiscoverCharacteristics")
        report(.characteristics(error == nil ? service.characteristics?.map(\.uuid) ?? [] : []), from: speaker)
    }

    func peripheral(
        _ speaker: CBPeripheral, didUpdateNotificationStateFor state: CBCharacteristic, error: (any Error)?
    ) {
        logError(error, in: "didUpdateNotificationState")
        report(.subscribed(error == nil && state.isNotifying), from: speaker)
    }

    func peripheral(_ speaker: CBPeripheral, didUpdateValueFor state: CBCharacteristic, error: (any Error)?) {
        logError(error, in: "didUpdateValue")
        report(.value(error == nil ? state.value : nil), from: speaker)
    }

    func peripheral(_ speaker: CBPeripheral, didWriteValueFor command: CBCharacteristic, error: (any Error)?) {
        logError(error, in: "didWriteValue")
        report(.written(error), from: speaker)
    }

    func peripheral(_ speaker: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        report(.servicesRemoved(invalidatedServices.map(\.uuid)), from: speaker)
    }

    private func report(_ news: LinkNews, from speaker: CBPeripheral) {
        onEvent?(.news(news, from: speaker.identifier))
    }
}
