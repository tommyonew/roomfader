import Foundation

/// Four bars of drums, bass and chords. The code plays them itself, so there is no sound file and no licence.
enum Music {
    static func loop() -> [Float] {
        var tape = Tape()
        var noise = Noise()
        let kick = note(lasting: 0.4, kick)
        let snare = note(lasting: 0.3) { snare($0, &noise) }
        let hat = note(lasting: 0.1) { hat($0, &noise) }
        for (bar, harmony) in harmonies.enumerated() {
            let bass = note(lasting: 0.6) { bass($0, harmony.bass) }
            let chord = note(lasting: 1.2) { time in harmony.chord.reduce(0) { $0 + key(time, $1) } }
            tape.add(kick, bar: bar, beats: [0, 2.5])
            tape.add(snare, bar: bar, beats: [1, 3])
            tape.add(hat, bar: bar, beats: [0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5])
            tape.add(bass, bar: bar, beats: [0, 1.5, 2.5, 3.5])
            tape.add(chord, bar: bar, beats: [0.5, 2])
        }
        return tape.samples
    }

    /// A minor 7, F major 7, C and G 7, in hertz.
    private static let harmonies: [(bass: Double, chord: [Double])] = [
        (110, [220, 261.63, 329.63, 392]),
        (87.31, [220, 261.63, 329.63, 349.23]),
        (65.41, [196, 261.63, 329.63, 392]),
        (98, [196, 246.94, 293.66, 349.23]),
    ]

    /// Every sound begins and ends at zero, because a sudden start or end would click.
    private static func note(lasting seconds: Double, _ instrument: (Double) -> Double) -> [Float] {
        let rate = Double(SpeakerSound.sampleRate)
        return (0..<Int(seconds * rate)).map { frame in
            let time = Double(frame) / rate
            return Float(min(time / 0.002, 1) * (1 - time / seconds) * instrument(time))
        }
    }

    // One instrument each. They get the seconds since the note began.

    private static func kick(_ time: Double) -> Double {
        // It falls from 150 to 50 hertz.
        0.1 * exp(-time / 0.12) * sin(2 * .pi * (50 * time + 3 * (1 - exp(-time / 0.03))))
    }

    private static func snare(_ time: Double, _ noise: inout Noise) -> Double {
        0.06 * exp(-time / 0.07) * (sin(2 * .pi * 190 * time) + noise.next())
    }

    private static func hat(_ time: Double, _ noise: inout Noise) -> Double {
        0.09 * exp(-time / 0.03) * noise.nextHigh()
    }

    private static func bass(_ time: Double, _ hertz: Double) -> Double {
        let phase = 2 * .pi * hertz * time
        return 0.08 * exp(-time / 0.6) * sin(phase + 0.8 * sin(phase))
    }

    /// An electric piano: bright at first, then softer.
    private static func key(_ time: Double, _ hertz: Double) -> Double {
        let phase = 2 * .pi * hertz * time
        return 0.05 * exp(-time / 0.6) * sin(phase + 5 * exp(-time / 0.5) * sin(phase))
    }
}

/// The samples of the loop. A note that is longer than the rest of the loop goes on at its beginning,
/// so the loop starts again without a step.
private struct Tape {
    private static let framesPerBeat = 28_800 // 100 beats a minute
    private static let beatsPerBar = 4

    private(set) var samples = [Float](repeating: 0, count: 4 * beatsPerBar * framesPerBeat)

    mutating func add(_ note: [Float], bar: Int, beats: [Double]) {
        for beat in beats {
            let start = Int((Double(bar * Self.beatsPerBar) + beat) * Double(Self.framesPerBeat))
            for frame in note.indices {
                samples[(start + frame) % samples.count] += note[frame]
            }
        }
    }
}

/// Noise that is the same every time, because it starts from a fixed number.
private struct Noise {
    private var bits: UInt32 = 1
    private var last = 0.0

    /// From -1 to 1.
    mutating func next() -> Double {
        bits ^= bits << 13
        bits ^= bits >> 17
        bits ^= bits << 5
        return Double(bits) / Double(UInt32.max) * 2 - 1
    }

    /// Only the high part, which is what two neighbours do not have in common.
    mutating func nextHigh() -> Double {
        let previous = last
        last = next()
        return (last - previous) / 2
    }
}
