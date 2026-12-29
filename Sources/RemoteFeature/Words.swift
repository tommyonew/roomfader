import SpeakerProtocol

extension Volume {
    init(position: Double) { self.init(percent: 0) }
    var text: String { "" }
    var spoken: String { "" }
}

extension Battery {
    var text: String { "" }
    var spoken: String { "" }
    var symbol: String { "" }
}

extension Gain {
    var text: String { "" }
    var spoken: String { "" }
}

extension Band {
    var name: String { "" }
}

extension Preset {
    var name: String { "" }
}
