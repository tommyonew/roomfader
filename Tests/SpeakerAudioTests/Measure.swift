import Accelerate
import Foundation
import SpeakerProtocol
@testable import SpeakerAudio

let second = 48_000
let raised = Equalizer(bass: 12, lowMid: 12, mid: 12, highMid: 12, treble: 12)

/// One second of a sine. A whole number of hertz fits into it, so it repeats without a step.
func tone(_ hertz: Int, amplitude: Double = 0.2) -> [Float] {
    (0..<second).map { Float(amplitude * sin(2 * .pi * Double(hertz * $0 % second) / Double(second))) }
}

/// The amplitude of one frequency in a whole number of its cycles.
func amplitude(of hertz: Int, in samples: [Float]) -> Double {
    var (sine, cosine) = (0.0, 0.0)
    for (index, sample) in samples.enumerated() {
        let angle = 2 * .pi * Double(hertz * index % second) / Double(second)
        sine += Double(sample) * sin(angle)
        cosine += Double(sample) * cos(angle)
    }
    return 2 * (sine * sine + cosine * cosine).squareRoot() / Double(samples.count)
}

func peak(of samples: [Float]) -> Double { Double(vDSP.maximumMagnitude(samples)) }

/// The level of a whole sound, whatever its frequencies are.
func level(of samples: [Float]) -> Double { Double(vDSP.rootMeanSquare(samples)) }

func decibels(_ ratio: Double) -> Double { 20 * log10(ratio) }

func state(volume: Int = 100, _ equalizer: Equalizer = .flat, isPlaying: Bool = true) -> SpeakerState {
    SpeakerState(volume: Volume(percent: volume), equalizer: equalizer, isPlaying: isPlaying, battery: Battery(percent: 100))
}

/// A speaker in memory that has started and follows the state.
@MainActor func speaker(playing loop: [Float], _ state: SpeakerState) throws -> SpeakerSound {
    let sound = SpeakerSound(output: .memory, loop: loop)
    sound.apply(state)
    try sound.start()
    return sound
}

/// The largest jump away from the line through the two samples before. A smooth sound stays close to that line,
/// a click doesn't: the ear hears a jump of a sample as a click, however quiet the music is.
func largestJump(in samples: some Collection<Float>) -> Double {
    zip(samples, zip(samples.dropFirst(), samples.dropFirst(2)))
        .map { Double(abs($1.1 - 2 * $1.0 + $0)) }.max() ?? .infinity
}
