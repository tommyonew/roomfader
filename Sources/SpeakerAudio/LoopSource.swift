import AVFAudio
import Synchronization

/// What the main actor tells the audio thread. The audio thread may not wait for a lock, so this is an atomic value.
final class Playback: Sendable {
    /// What the samples are multiplied by, from 0 to 1.
    let loudness = Atomic<Float>(0)
}

/// Plays the loop again and again.
///
/// The block runs on the audio thread. So it is made outside of any actor, and it neither waits nor takes memory.
func loopSource(_ loop: [Float], following playback: Playback) -> AVAudioSourceNode {
    var position = 0
    return AVAudioSourceNode { _, _, _, buffers in
        let output = UnsafeMutableBufferPointer<Float>(UnsafeMutableAudioBufferListPointer(buffers)[0])
        let loudness = playback.loudness.load(ordering: .relaxed)
        for frame in output.indices {
            output[frame] = loop[position] * loudness
            position = (position + 1) % loop.count
        }
        return noErr
    }
}
