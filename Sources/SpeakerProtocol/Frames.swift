import Foundation

public enum FrameError: Error, Equatable {
    case wrongLength(Int)
    case unsupportedVersion(UInt8)
    case unknownCommand(UInt8)
    case valueOutOfRange(UInt8)
}

private let version: UInt8 = 1

/// Phone to speaker: version, sequence, code, value.
public struct CommandFrame: Equatable, Sendable {
    private enum Code: UInt8 {
        case volume = 1, gain, equalizer, playing

        var frameLength: Int {
            switch self {
            case .volume, .playing: 4
            case .gain: 5
            case .equalizer: 3 + Band.allCases.count
            }
        }
    }

    public let number: CommandNumber
    public let command: SpeakerCommand

    public init(number: CommandNumber, command: SpeakerCommand) {
        self.number = number
        self.command = command
    }

    public init(data: Data) throws(FrameError) {
        let bytes = [UInt8](data)
        guard bytes.count >= 3 else { throw .wrongLength(bytes.count) }
        guard bytes[0] == version else { throw .unsupportedVersion(bytes[0]) }
        guard let number = CommandNumber(bytes[1]) else { throw .valueOutOfRange(bytes[1]) }
        guard let code = Code(rawValue: bytes[2]) else { throw .unknownCommand(bytes[2]) }
        guard bytes.count == code.frameLength else { throw .wrongLength(bytes.count) }
        self.number = number
        command = switch code {
        case .volume: .setVolume(try Volume(byte: bytes[3]))
        case .gain: .setGain(try Band(byte: bytes[3]), try Gain(byte: bytes[4]))
        case .equalizer: .setEqualizer(try Equalizer(bytes: bytes[3...]))
        case .playing: .setPlaying(try Bool(byte: bytes[3]))
        }
    }

    public var data: Data {
        let (code, value): (Code, [UInt8]) = switch command {
        case .setVolume(let volume): (.volume, [volume.byte])
        case .setGain(let band, let gain): (.gain, [band.rawValue, gain.byte])
        case .setEqualizer(let equalizer): (.equalizer, equalizer.bytes)
        case .setPlaying(let isPlaying): (.playing, [isPlaying ? 1 : 0])
        }
        return Data([version, number.value, code.rawValue] + value)
    }
}

/// Speaker to phone: version, acknowledged, playing, volume, battery, five gains.
public struct StateFrame: Equatable, Sendable {
    private static let length = 5 + Band.allCases.count

    /// The last command that the speaker applied for this phone. In the frame, 0 means none.
    public let acknowledged: CommandNumber?
    public let state: SpeakerState

    public init(acknowledged: CommandNumber?, state: SpeakerState) {
        self.acknowledged = acknowledged
        self.state = state
    }

    public init(data: Data) throws(FrameError) {
        let bytes = [UInt8](data)
        guard bytes.count == Self.length else { throw .wrongLength(bytes.count) }
        guard bytes[0] == version else { throw .unsupportedVersion(bytes[0]) }
        acknowledged = CommandNumber(bytes[1])
        state = SpeakerState(
            volume: try Volume(byte: bytes[3]),
            equalizer: try Equalizer(bytes: bytes[5...]),
            isPlaying: try Bool(byte: bytes[2]),
            battery: try Battery(byte: bytes[4])
        )
    }

    public var data: Data {
        let state = [state.isPlaying ? 1 : 0, state.volume.byte, state.battery.byte] + state.equalizer.bytes
        return Data([version, acknowledged?.value ?? 0] + state)
    }
}

// The initialisers below refuse a byte that is out of range. The public ones of the
// same types move it into the range, which is right for a finger but not for a radio.

private extension Bool {
    init(byte: UInt8) throws(FrameError) {
        guard byte <= 1 else { throw .valueOutOfRange(byte) }
        self = byte == 1
    }
}

private extension Volume {
    init(byte: UInt8) throws(FrameError) {
        guard Self.range.contains(Int(byte)) else { throw .valueOutOfRange(byte) }
        self.init(percent: Int(byte))
    }

    var byte: UInt8 { UInt8(percent) }
}

private extension Battery {
    init(byte: UInt8) throws(FrameError) {
        guard Self.range.contains(Int(byte)) else { throw .valueOutOfRange(byte) }
        self.init(percent: Int(byte))
    }

    var byte: UInt8 { UInt8(percent) }
}

private extension Band {
    init(byte: UInt8) throws(FrameError) {
        guard let band = Band(rawValue: byte) else { throw .valueOutOfRange(byte) }
        self = band
    }
}

private extension Gain {
    init(byte: UInt8) throws(FrameError) {
        let steps = Int(Int8(bitPattern: byte))
        guard Self.range.contains(steps) else { throw .valueOutOfRange(byte) }
        self.init(steps: steps)
    }

    var byte: UInt8 { UInt8(bitPattern: Int8(steps)) }
}

private extension Equalizer {
    init(bytes: ArraySlice<UInt8>) throws(FrameError) {
        self = .flat
        for (band, byte) in zip(Band.allCases, bytes) {
            self[band] = try Gain(byte: byte)
        }
    }

    var bytes: [UInt8] { Band.allCases.map { self[$0].byte } }
}
