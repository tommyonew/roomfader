import SpeakerClient

@MainActor public final class BluetoothFinder: SpeakerFinder {
    public var onEvent: (@MainActor (FinderEvent) -> Void)?

    init(radio: any CentralRadio) {}

    public func startSearch() {}
    public func stopSearch() {}
    public func link(to speaker: NearbySpeaker) -> any SpeakerLink { BluetoothLink() }
}
