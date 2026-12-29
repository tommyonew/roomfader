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

    public mutating func apply(_ command: SpeakerCommand) {
        switch command {
        case .setVolume(let volume): self.volume = volume
        case .setGain(let band, let gain): equalizer[band] = gain
        case .setEqualizer(let equalizer): self.equalizer = equalizer
        case .setPlaying(let isPlaying): self.isPlaying = isPlaying
        }
    }

    public func applying(_ commands: some Sequence<SpeakerCommand>) -> SpeakerState {
        commands.reduce(into: self) { $0.apply($1) }
    }
}
