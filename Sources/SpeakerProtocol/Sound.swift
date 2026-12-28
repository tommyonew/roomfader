/// How far one band is raised or lowered, in steps of half a decibel.
public struct Gain: Hashable, Sendable {
    public static let range = -24...24

    public let steps: Int

    /// A value outside the range becomes the nearest one inside it.
    public init(steps: Int) {
        self.steps = min(max(steps, Self.range.lowerBound), Self.range.upperBound)
    }

    /// Infinity becomes the end of the range, and a value that is no number becomes 0.
    public init(decibels: Double) {
        let limit = Double(Self.range.upperBound)
        let steps = decibels.isNaN ? 0 : min(max(decibels * 2, -limit), limit)
        self.init(steps: Int(steps.rounded()))
    }

    public var decibels: Double { Double(steps) / 2 }
}

public struct Volume: Hashable, Sendable {
    public static let range = 0...100

    public let percent: Int

    /// A value outside the range becomes the nearest one inside it.
    public init(percent: Int) {
        self.percent = min(max(percent, Self.range.lowerBound), Self.range.upperBound)
    }
}

public struct Battery: Hashable, Sendable {
    public static let range = 0...100

    public let percent: Int

    /// A value outside the range becomes the nearest one inside it.
    public init(percent: Int) {
        self.percent = min(max(percent, Self.range.lowerBound), Self.range.upperBound)
    }
}

public enum Band: UInt8, CaseIterable, Sendable {
    case bass, lowMid, mid, highMid, treble

    /// The middle of the band, in hertz.
    public var frequency: Double {
        switch self {
        case .bass: 80
        case .lowMid: 250
        case .mid: 1000
        case .highMid: 3500
        case .treble: 10000
        }
    }
}

public struct Equalizer: Hashable, Sendable {
    public static let flat = Equalizer()

    private var gains: [Gain]

    /// Gains in decibels.
    public init(bass: Double = 0, lowMid: Double = 0, mid: Double = 0, highMid: Double = 0, treble: Double = 0) {
        gains = [bass, lowMid, mid, highMid, treble].map(Gain.init(decibels:))
    }

    public subscript(band: Band) -> Gain {
        get { gains[Int(band.rawValue)] }
        set { gains[Int(band.rawValue)] = newValue }
    }
}

public enum Preset: CaseIterable, Sendable {
    case flat, warm, vocal, punch, night

    public var equalizer: Equalizer {
        switch self {
        case .flat: .flat
        case .warm: Equalizer(bass: 4, lowMid: 2.5, mid: 0, highMid: -1.5, treble: -2)
        case .vocal: Equalizer(bass: -3, lowMid: 0, mid: 3, highMid: 3.5, treble: 1)
        case .punch: Equalizer(bass: 6, lowMid: 1, mid: -1.5, highMid: 2, treble: 4)
        case .night: Equalizer(bass: -6, lowMid: -1, mid: 1, highMid: 0, treble: -3)
        }
    }

    /// The preset with exactly these gains, or nil for a setting of the person's own.
    public init?(_ equalizer: Equalizer) {
        guard let match = Self.allCases.first(where: { $0.equalizer == equalizer }) else { return nil }
        self = match
    }
}
