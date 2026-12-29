import CoreBluetooth
import SpeakerClient

/// The steps from a connection to the first state, and then the commands and states on it.
@MainActor final class BluetoothLink: SpeakerLink, Equatable {
    let speaker: UUID
    private let finder: BluetoothFinder
    private let radio: any CentralRadio
    /// Nil before the link is opened and after its end.
    private var onEvent: (@MainActor (LinkEvent) -> Void)?
    private var isSubscribed = false

    init(to speaker: UUID, finder: BluetoothFinder, radio: any CentralRadio) {
        self.speaker = speaker
        self.finder = finder
        self.radio = radio
    }

    nonisolated static func == (one: BluetoothLink, other: BluetoothLink) -> Bool { one === other }

    func open(onEvent: @escaping @MainActor (LinkEvent) -> Void) {
        self.onEvent = onEvent
        finder.connect(self)
    }

    /// After its end, the link must not write, because a new link may use the same peripheral.
    func write(_ command: Data) {
        guard let onEvent else { return }
        guard isSubscribed else { return onEvent(.writeRefused) }
        radio.carryOut(.write(command), on: speaker)
    }

    func close() {
        onEvent = nil
        finder.disconnect(self)
    }

    /// Closes first, so that the link is already over when somebody hears it.
    func end() {
        let report = onEvent
        close()
        report?(.ended)
    }

    func findService() {
        radio.carryOut(.findService, on: speaker)
    }

    func receive(_ news: LinkNews) {
        switch news {
        case .services(let ids): goOn(if: ids.contains(.speakerService), with: .findCharacteristics)
        case .characteristics(let ids): goOn(if: ids.contains(.command) && ids.contains(.state), with: .subscribe)
        case .subscribed(let isOn):
            isSubscribed = isOn
            goOn(if: isOn, with: .read)
        // Before the subscription, a state could still name a number of the last connection.
        case .value(let data?): if isSubscribed { onEvent?(.state(data)) }
        case .value(nil): end()
        case .written(nil): onEvent?(.writeConfirmed)
        // The speaker answers with an ATT error. Any other error says that the connection is broken.
        case .written(is CBATTError): onEvent?(.writeRefused)
        case .written: end()
        case .servicesRemoved(let ids): if ids.contains(.speakerService) { end() }
        }
    }

    private func goOn(if isGood: Bool, with order: LinkOrder) {
        isGood ? radio.carryOut(order, on: speaker) : end()
    }
}
