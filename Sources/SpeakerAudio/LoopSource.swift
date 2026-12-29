import AVFAudio

/// Plays the loop again and again.
///
/// The block runs on the audio thread. So it is made outside of any actor, and it neither waits nor takes memory.
func loopSource(_ loop: [Float]) -> AVAudioSourceNode {
    var position = 0
    return AVAudioSourceNode { _, _, _, buffers in
        let output = UnsafeMutableBufferPointer<Float>(UnsafeMutableAudioBufferListPointer(buffers)[0])
        for frame in output.indices {
            output[frame] = loop[position]
            position = (position + 1) % loop.count
        }
        return noErr
    }
}
