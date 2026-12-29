import Foundation
import Observation
import SpeakerAudio
import SpeakerBluetooth
import SpeakerClient
import SpeakerHost
import SpeakerProtocol

/// The speaker of this Mac: Bluetooth, sound and battery together.
/// It has no state of its own. The only one is in `BluetoothSpeaker`, and the sound follows it.
@MainActor @Observable public final class MacSpeaker {
    public var state: SpeakerState { bluetooth.state }
    public var phoneCount: Int { bluetooth.phoneCount }

    private let name: String
    private let bluetooth: BluetoothSpeaker
    private let sound: SpeakerSound
    private let clock: any Clock<Duration>

    /// Makes the music, which takes a moment. So make one speaker, and keep it.
    public convenience init(name: String) {
        self.init(name: name, bluetooth: BluetoothSpeaker(), sound: SpeakerSound(), clock: SuspendingClock())
    }

    init(name: String, bluetooth: BluetoothSpeaker, sound: SpeakerSound, clock: any Clock<Duration>) {
        self.name = name
        self.bluetooth = bluetooth
        self.sound = sound
        self.clock = clock
    }

    /// Once, when the app opens. The system may then ask the person for Bluetooth.
    public func begin() {
    }

    /// The speaker's own controls.
    public func apply(_ command: SpeakerCommand) {
    }
}
