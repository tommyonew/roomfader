import Foundation
import SpeakerClient

/// The speakers that the radio finds, and the links to them.
@MainActor public final class BluetoothFinder: SpeakerFinder {
    public var onEvent: (@MainActor (FinderEvent) -> Void)?

    private let radio: any CentralRadio
    private var isReady = false
    private var isSearching = false
    private var found: [NearbySpeaker] = []
    /// iOS remembers the name of a device that it has met, and that one can be old.
    private var advertisedNames: [UUID: String] = [:]
    /// One for each speaker. They stay after a reset, because an old goodbye can still arrive.
    private var lines: [UUID: SpeakerLine<BluetoothLink>] = [:]

    /// The first search asks the person for permission, and not this call.
    public convenience init() { self.init(radio: SystemCentral()) }

    init(radio: any CentralRadio) {
        self.radio = radio
        radio.onEvent = { [weak self] in self?.receive($0) }
    }

    public func startSearch() {
        isSearching = true
        found = []
        radio.turnOn()
        if isReady { radio.scan() }
    }

    public func stopSearch() {
        if isReady, isSearching { radio.stopScan() }
        isSearching = false
    }

    public func link(to speaker: NearbySpeaker) -> any SpeakerLink {
        BluetoothLink(to: speaker.id, finder: self, radio: radio)
    }

    func connect(_ link: BluetoothLink) {
        let speaker = link.speaker
        guard isReady, radio.knows(speaker) else { return link.end() }
        let isOver = radio.isDisconnected(speaker)
        if lines[speaker, default: SpeakerLine()].open(link, isOver: isOver) { radio.connect(speaker) }
    }

    func disconnect(_ link: BluetoothLink) {
        if lines[link.speaker]?.close(link) == true { radio.cancel(link.speaker) }
    }

    private func receive(_ event: CentralEvent) {
        switch event {
        case .status(let status): follow(status)
        case .heard(let id, let advertisedName, let cachedName):
            if let advertisedName { advertisedNames[id] = advertisedName }
            list(NearbySpeaker(id: id, name: advertisedNames[id] ?? cachedName ?? "Speaker"))
        case .connected(let id): if isReady { take(lines[id]?.connected(), to: id) }
        case .goodbye(let id): take(lines[id]?.goodbye(), to: id)
        case .news(let news, let id): lines[id]?.connectedLink?.receive(news)
        }
    }

    private func take(_ step: SpeakerLine<BluetoothLink>.Step?, to speaker: UUID) {
        switch step {
        case .connect: radio.connect(speaker)
        case .cancel: radio.cancel(speaker)
        case .begin(let link): link.findService()
        case .end(let link): link.end()
        case nil: break
        }
    }

    private func follow(_ status: BluetoothStatus) {
        isReady = status == .ready
        // Cut before the report. The session closes its link in it, and by then nothing may be left to cancel.
        let deadLinks = isReady ? [] : lines.keys.compactMap { lines[$0]?.cut() }
        switch status {
        case .ready:
            if isSearching { radio.scan() }
            onEvent?(.ready)
        case .blocked(let problem): onEvent?(.blocked(problem))
        case .unclear: break
        }
        deadLinks.forEach { $0.end() }
    }

    private func list(_ speaker: NearbySpeaker) {
        guard isSearching, !found.contains(speaker) else { return }
        if let place = found.firstIndex(where: { $0.id == speaker.id }) {
            found[place] = speaker
        } else {
            found.append(speaker)
        }
        onEvent?(.found(found))
    }
}
