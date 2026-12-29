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
    private enum Phase { case new, open, ended }

    /// It stands still while the Mac sleeps, as the music does. So a night with the lid closed costs no battery.
    nonisolated static let clock: any Clock<Duration> = SuspendingClock()
    /// An empty battery ends the music at most this much too late.
    private static let timeBetweenReports = Duration.seconds(1)
    /// Fading takes a fiftieth of a second. The rest is for the system, which asks for its samples in advance.
    private static let timeToFadeOut = Duration.milliseconds(100)

    public var state: SpeakerState { bluetooth.state }
    public var phoneCount: Int { bluetooth.phoneCount }
    public var problems: [SpeakerProblem] {
        var problems: [SpeakerProblem] = []
        if let soundFailure { problems.append(.sound(soundFailure)) }
        if let reason = bluetooth.problem { problems.append(.bluetooth(reason)) }
        if case .failed(let code) = bluetooth.advertising { problems.append(.advertising(code: code)) }
        return problems
    }

    private let name: String
    private let bluetooth: BluetoothSpeaker
    private let sound: SpeakerSound
    private let clock: any Clock<Duration>
    /// The time since this speaker was made.
    private let time: () -> Duration
    /// The sound only shows what ended it later. What its start throws is kept here.
    private var startFailure: SoundError?
    private var soundFailure: SoundError? { startFailure ?? sound.failure }
    @ObservationIgnored private var phase = Phase.new
    @ObservationIgnored private var lastReport = Duration.zero
    @ObservationIgnored private var nextReport: Task<Void, Never>?

    /// Makes the music, which takes a moment. So make one speaker, and keep it.
    public convenience init(name: String) {
        self.init(name: name, bluetooth: BluetoothSpeaker(), sound: SpeakerSound(), clock: Self.clock)
    }

    init(name: String, bluetooth: BluetoothSpeaker, sound: SpeakerSound, clock: any Clock<Duration>) {
        self.name = name
        self.bluetooth = bluetooth
        self.sound = sound
        self.clock = clock
        time = clock.stopwatch()
        bluetooth.beforeEachFrame = { [weak self] host in self?.reportSound(to: &host) }
    }

    /// Once, when the app opens. The system may then ask the person for Bluetooth.
    public func begin() {
        guard phase == .new else { return }
        phase = .open
        startSound()
        followState()
        bluetooth.begin(name: name)
        reportRegularly()
    }

    /// Once, before the app quits. It returns when the music has faded out, because a sudden end clicks.
    public func end() async {
        guard phase == .open else { return }
        phase = .ended
        nextReport?.cancel()
        bluetooth.stop()
        var silence = state
        silence.isPlaying = false
        sound.apply(silence)
        await clock.after(Self.timeToFadeOut) { [sound] in sound.stop() }.value
    }

    /// The speaker's own controls.
    public func apply(_ command: SpeakerCommand) {
        change { $0.apply(command) }
    }

    /// An empty speaker stays paused, so that charging makes no sound.
    public func charge() {
        change { $0.chargeBattery() }
    }

    /// Repairs only what is broken, because a new start of Bluetooth sends the phones away.
    public func tryAgain() {
        if soundFailure != nil { startSound() }
        if case .failed = bluetooth.advertising {
            bluetooth.stop()
            bluetooth.begin(name: name)
        }
    }

    private func startSound() {
        do throws(SoundError) {
            try sound.start()
            startFailure = nil
        } catch {
            // A failure that the sound shows itself also ends there, when the music comes back.
            startFailure = sound.failure == nil ? error : nil
        }
    }

    /// The sound gets every new state, whoever made it: a phone, a control of the Mac or the battery.
    /// Observation tells of a change just before it happens, so the new state is read one turn later.
    private func followState() {
        guard phase == .open else { return }
        let (state, isBroken) = withObservationTracking {
            (bluetooth.state, soundFailure != nil)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.followState() }
        }
        sound.apply(state)
        // No phone may show music that nobody hears. After the repair it stays paused, so it isn't loud by surprise.
        if isBroken, state.isPlaying { apply(.setPlaying(false)) }
    }

    private func change(_ change: (inout SpeakerHost<UUID>) -> Void) {
        bluetooth.change { host in
            reportSound(to: &host)
            change(&host)
        }
    }

    /// Comes before every change, because any of them can be a pause. The time of a pause is reported too,
    /// and a paused speaker loses nothing. So each moment is reported once.
    private func reportSound(to host: inout SpeakerHost<UUID>) {
        let now = time()
        host.drainBattery(afterPlayingFor: now - lastReport)
        lastReport = now
    }

    /// Otherwise the battery would stand still until somebody touches a control.
    private func reportRegularly() {
        nextReport = clock.after(Self.timeBetweenReports) { [weak self] in
            guard let self else { return }
            if state.isPlaying { change { _ in } }
            reportRegularly()
        }
    }
}

private extension Clock<Duration> {
    /// Tells the time since this call. The instants of `any Clock` have no common type that could be stored.
    func stopwatch() -> () -> Duration {
        let start = now
        return { start.duration(to: self.now) }
    }
}
