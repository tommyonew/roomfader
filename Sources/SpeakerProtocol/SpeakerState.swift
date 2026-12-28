public enum SpeakerCommand: Hashable, Sendable {
    case setVolume(Volume)
    case setGain(Band, Gain)
    case setEqualizer(Equalizer)
    case setPlaying(Bool)
}

public struct SpeakerState: Hashable, Sendable {
    public var volume: Volume
    public var equalizer: Equalizer
    public var isPlaying: Bool
    public var battery: Battery

    public init(volume: Volume, equalizer: Equalizer, isPlaying: Bool, battery: Battery) {
        self.volume = volume
        self.equalizer = equalizer
        self.isPlaying = isPlaying
        self.battery = battery
    }

    public mutating func apply(_ command: SpeakerCommand) {}

    public func applying(_ commands: some Sequence<SpeakerCommand>) -> SpeakerState { self }
}
