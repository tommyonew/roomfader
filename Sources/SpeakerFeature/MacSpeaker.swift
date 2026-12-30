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
        if let failure = sound.failure { problems.append(.sound(failure)) }
        if let reason = bluetooth.problem { problems.append(.bluetooth(reason)) }
        if case .failed(let code) = bluetooth.advertising { problems.append(.advertising(code: code)) }
        return problems
    }

    /// As phones see it.
    let name: String
    private let bluetooth: BluetoothSpeaker
    private let sound: SpeakerSound
    private let clock: any Clock<Duration>
    /// The time since this speaker was made.
    private let time: () -> Duration
    @ObservationIgnored private var phase = Phase.new
    @ObservationIgnored private var lastReport = Duration.zero
    @ObservationIgnored private var nextReport: Task<Void, Never>?
    @ObservationIgnored private var fadeOut: Task<Void, Never>?

    /// Makes the music, which takes a moment. So make one speaker, and keep it.
    public convenience init(name: String) {
        self.init(name: name, bluetooth: BluetoothSpeaker(), sound: SpeakerSound(), clock: Self.clock)
    }

    init(name: String, bluetooth: BluetoothSpeaker, sound: SpeakerSound, clock: any Clock<Duration>) {
        self.name = name.shortenedForAdvertising
        self.bluetooth = bluetooth
        self.sound = sound
        self.clock = clock
        time = clock.stopwatch()
        bluetooth.beforeFrames = { [weak self] in self?.reportSound() }
        sound.whenItBreaksOff = { [weak self] in self?.pauseAtOnce() }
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

    /// Before the app quits. It returns when the music has faded out, because a sudden end clicks.
    /// Called a second time, it waits for the same fade. Nothing opens again after it.
    public func end() async {
        if phase == .open { close() }
        phase = .ended
        await fadeOut?.value
    }

    private func close() {
        nextReport?.cancel()
        bluetooth.stop()
        pauseAtOnce()
        fadeOut = clock.after(Self.timeToFadeOut) { [sound] in sound.stop() }
    }

    /// The speaker's own controls. Before the beginning and after the end nothing is heard, so they do nothing.
    public func apply(_ command: SpeakerCommand) {
        guard phase == .open else { return }
        reportSound()
        bluetooth.change { $0.apply(command) }
    }

    /// An empty speaker stays paused, so that charging makes no sound.
    public func charge() {
        guard phase == .open else { return }
        reportSound()
        bluetooth.change { $0.chargeBattery() }
    }

    /// Repairs only what is broken, because a new start of Bluetooth sends the phones away.
    public func tryAgain() {
        guard phase == .open else { return }
        if sound.failure != nil { startSound() }
        if case .failed = bluetooth.advertising {
            bluetooth.stop()
            bluetooth.begin(name: name)
        }
    }

    /// The error is not lost: `problems` shows it as the failure of the sound.
    private func startSound() {
        try? sound.start()
    }

    /// The sound gets every new state, whoever made it: a phone, a control of the Mac or the battery.
    /// Observation tells of a change just before it happens, so the new state is read one turn later.
    private func followState() {
        let state = withObservationTracking {
            bluetooth.state
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.followState() }
        }
        // A broken sound never gets a state that plays. It would be heard after the repair.
        if state.isPlaying, sound.failure != nil { pauseAtOnce() } else { sound.apply(state) }
    }

    /// No phone may show music that nobody hears. After a repair it stays paused, so it isn't loud by surprise.
    /// The sound knows of the pause before this returns, because the fade at the end has only 0.1 seconds.
    private func pauseAtOnce() {
        apply(.setPlaying(false))
        sound.apply(state)
    }

    /// Comes before every change, because any of them can be a pause. The time of a pause is reported too,
    /// and a paused speaker loses nothing. So each moment is reported once.
    private func reportSound() {
        let now = time()
        let played = now - lastReport
        lastReport = now
        bluetooth.change { $0.drainBattery(afterPlayingFor: played) }
    }

    /// Otherwise the battery would stand still until somebody touches a control.
    private func reportRegularly() {
        nextReport = clock.after(Self.timeBetweenReports) { [weak self] in
            guard let self else { return }
            if state.isPlaying { reportSound() }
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
