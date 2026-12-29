import AVFAudio
import Synchronization

/// What the main actor tells the audio thread. The audio thread may not wait for a lock, so these are atomic values.
final class Playback: Sendable {
    /// What the samples are multiplied by, from 0 to 1.
    let loudness = Atomic<Float>(0)
    /// Set before each start, so that the music fades in from silence.
    let isStarting = Atomic(false)
}

/// Plays the loop again and again. While nothing is heard, the loop waits, so a pause keeps its place.
///
/// The block runs on the audio thread. So it is made outside of any actor, and it neither waits nor takes memory.
func loopSource(_ loop: [Float], following playback: Playback) -> AVAudioSourceNode {
    var position = 0
    var loudness = Slide()
    return AVAudioSourceNode { _, _, _, buffers in
        let output = UnsafeMutableBufferPointer<Float>(UnsafeMutableAudioBufferListPointer(buffers)[0])
        if playback.isStarting.exchange(false, ordering: .relaxed) { loudness = Slide() }
        loudness.move(to: playback.loudness.load(ordering: .relaxed))
        for frame in output.indices {
            output[frame] = loop[position] * loudness.next()
            if loudness.value > 0 { position = (position + 1) % loop.count }
        }
        return noErr
    }
}

/// Moves from 0 to its target and from one target to the next in a straight line, because a jump would click.
private struct Slide {
    /// A fiftieth of a second: too short to be heard as a delay.
    private static let length = SpeakerSound.sampleRate / 50

    private(set) var value: Float = 0
    private var target: Float = 0
    private var step: Float = 0
    private var framesLeft = 0

    mutating func move(to target: Float) {
        guard target != self.target else { return }
        self.target = target
        framesLeft = Self.length
        step = (target - value) / Float(Self.length)
    }

    mutating func next() -> Float {
        guard framesLeft > 0 else { return value }
        framesLeft -= 1
        value = framesLeft == 0 ? target : value + step
        return value
    }
}
