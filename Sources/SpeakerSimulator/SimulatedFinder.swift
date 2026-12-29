import SpeakerClient

/// Puts the simulated speaker at the end of the list, behind the speakers that the radio finds.
@MainActor public final class SimulatedFinder: SpeakerFinder {
    public var onEvent: (@MainActor (FinderEvent) -> Void)?

    private let speaker: SimulatedSpeaker
    private let radio: (any SpeakerFinder)?

    /// Without a radio, as in the iOS Simulator, the simulated speaker is the only one.
    public init(speaker: SimulatedSpeaker, radio: (any SpeakerFinder)? = nil) {
        self.speaker = speaker
        self.radio = radio
        radio?.onEvent = { [weak self] in self?.passOn($0) }
    }

    public func startSearch() {
        onEvent?(.found([speaker.nearby]))
        radio?.startSearch()
    }

    public func stopSearch() {
        radio?.stopSearch()
    }

    public func link(to other: NearbySpeaker) -> any SpeakerLink {
        guard let radio, other != speaker.nearby else { return SimulatedLink(to: speaker) }
        return radio.link(to: other)
    }

    private func passOn(_ event: FinderEvent) {
        guard case .found(let speakers) = event else { onEvent?(event); return }
        onEvent?(.found(speakers + [speaker.nearby]))
    }
}
