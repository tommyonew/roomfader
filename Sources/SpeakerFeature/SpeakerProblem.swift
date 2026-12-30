import SpeakerAudio
import SpeakerClient

/// Why the speaker is silent, or why no phone finds it. Two can be true at once.
public enum SpeakerProblem: Equatable, Sendable {
    /// Repaired by `tryAgain`. If the sound has worked before, also by itself, when the system reports a new output.
    case sound(SoundError)
    /// Repaired by itself when Bluetooth is back. Until then, the speaker's own controls work.
    case bluetooth(BluetoothProblem)
    /// The system refused to make the speaker visible, with this code. Repaired by `tryAgain`.
    case advertising(code: Int)
}
