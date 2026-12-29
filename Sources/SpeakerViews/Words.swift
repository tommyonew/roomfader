import SpeakerProtocol

package extension Volume {
    /// A slider stands between two values most of the time.
    init(position: Double) { self.init(percent: Int(position.rounded())) }

    var text: String { "\(percent)%" }
    var spoken: String { "\(percent) percent" }
}

package extension Battery {
    var text: String { "\(percent)%" }
    var spoken: String { "\(percent) percent" }

    /// There is a picture for each quarter.
    var symbol: String { "battery.\((percent + 12) / 25 * 25)percent" }
}

package extension Gain {
    private var amount: String { "\(abs(steps) / 2)" + (steps.isMultiple(of: 2) ? "" : ".5") }

    /// The minus is the real sign, which is as wide as the plus.
    var text: String { (steps > 0 ? "+" : steps < 0 ? "−" : "") + "\(amount) dB" }
    var spoken: String { (steps > 0 ? "plus " : steps < 0 ? "minus " : "") + "\(amount) decibel" + (abs(steps) == 2 ? "" : "s") }
}

package extension Band {
    var name: String {
        switch self {
        case .bass: "Bass"
        case .lowMid: "Low mid"
        case .mid: "Mid"
        case .highMid: "High mid"
        case .treble: "Treble"
        }
    }
}

package extension Preset {
    var name: String {
        switch self {
        case .flat: "Flat"
        case .warm: "Warm"
        case .vocal: "Vocal"
        case .punch: "Punch"
        case .night: "Night"
        }
    }
}
