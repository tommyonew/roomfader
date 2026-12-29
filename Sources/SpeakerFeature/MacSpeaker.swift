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
    nonisolated static let clock: any Clock<Duration> = ContinuousClock()

    public var state: SpeakerState { bluetooth.state }
    public var phoneCount: Int { bluetooth.phoneCount }

    private let name: String
    private let bluetooth: BluetoothSpeaker
    private let sound: SpeakerSound
    private let clock: any Clock<Duration>
    /// The sound only shows what ended it later. What its start throws is kept here.
    private var startFailure: SoundError?
    @ObservationIgnored private var isOpen = false

    /// Makes the music, which takes a moment. So make one speaker, and keep it.
    public convenience init(name: String) {
        self.init(name: name, bluetooth: BluetoothSpeaker(), sound: SpeakerSound(), clock: Self.clock)
    }

    init(name: String, bluetooth: BluetoothSpeaker, sound: SpeakerSound, clock: any Clock<Duration>) {
        self.name = name
        self.bluetooth = bluetooth
        self.sound = sound
        self.clock = clock
    }

    /// Once, when the app opens. The system may then ask the person for Bluetooth.
    public func begin() {
        guard !isOpen else { return }
        isOpen = true
        startSound()
        followState()
        bluetooth.begin(name: name)
    }

    /// The speaker's own controls.
    public func apply(_ command: SpeakerCommand) {
        bluetooth.change { $0.apply(command) }
    }

    /// An empty speaker stays paused, so that charging makes no sound.
    public func charge() {
    }

    private func startSound() {
        do throws(SoundError) {
            try sound.start()
            startFailure = nil
        } catch {
            startFailure = error
        }
    }

    /// The sound gets every new state, whoever made it: a phone, a control of the Mac or the battery.
    /// Observation tells of a change just before it happens, so the new state is read one turn later.
    private func followState() {
        let state = withObservationTracking {
            bluetooth.state
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.followState() }
        }
        sound.apply(state)
    }
}
