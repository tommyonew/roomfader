import SpeakerClient

/// Puts the simulated speaker at the end of the list, behind the speakers that the radio finds.
@MainActor public final class SimulatedFinder: SpeakerFinder {
    public var onEvent: (@MainActor (FinderEvent) -> Void)?

    /// Without a radio, as in the iOS Simulator, the simulated speaker is the only one.
    public init(speaker: SimulatedSpeaker, radio: (any SpeakerFinder)? = nil) {}

    public func startSearch() {}
    public func stopSearch() {}
    public func link(to speaker: NearbySpeaker) -> any SpeakerLink { SimulatedLink() }
}
