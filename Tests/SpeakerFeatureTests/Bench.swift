import AVFAudio
import SpeakerProtocol
@testable import SpeakerAudio
@testable import SpeakerBluetooth
@testable import SpeakerFeature

/// The real speaker with a radio, an output and a clock that the test plays. Its music is one tone,
/// and it goes into memory.
@MainActor final class Bench {
    let radio = PlayedRadio()
    let clock = TestClock()
    let sound: SpeakerSound
    let speaker: MacSpeaker
    private let output: Output

    /// What the engine finds when it starts.
    @MainActor private final class Output {
        var isThere: Bool
        var nextFailures: [Int] = []
        init(isThere: Bool) { self.isThere = isThere }

        func open() throws {
            let failure: Int? = nextFailures.isEmpty ? (isThere ? nil : -10875) : nextFailures.removeFirst()
            if let failure { throw NSError(domain: NSOSStatusErrorDomain, code: failure) }
        }
    }

    var isOutputThere: Bool {
        get { output.isThere }
        set { output.isThere = newValue }
    }

    /// The codes with which the next starts fail, one for each start.
    var nextFailures: [Int] {
        get { output.nextFailures }
        set { output.nextFailures = newValue }
    }

    /// A whole number of hertz, so that the tone repeats without a step.
    init(hertz: Int = 1000, isOutputThere: Bool = true, name: String = "Kitchen") {
        let tone = (0..<48_000).map { frame in
            let angle = 2 * Double.pi * Double(hertz * frame % 48_000) / 48_000
            return Float(0.2 * sin(angle))
        }
        let output = Output(isThere: isOutputThere)
        self.output = output
        sound = SpeakerSound(output: .memory, loop: tone) { engine in
            try output.open()
            try engine.start()
        }
        speaker = MacSpeaker(name: name, bluetooth: BluetoothSpeaker(radio: radio), sound: sound, clock: clock)
    }

    /// As on a good day: the app opens, Bluetooth is on, and two phones connect.
    func open() {
        speaker.begin()
        radio.report(.status(.ready))
        radio.report(.serviceAdded(nil))
        radio.report(.subscribed(red))
        radio.report(.subscribed(blue))
    }

    /// The amplitude of the tone now, to a thousandth, or nil while the output is closed.
    /// A change slides to its new value, so the first quarter of a second doesn't count.
    func loudness() async throws -> Double? {
        await clock.letTasksRun()
        guard sound.engine.isRunning else { return nil }
        _ = try sound.render(frames: 12_000)
        let loudest = try sound.render(frames: 4_800).map(abs).max() ?? 0
        return (Double(loudest) * 1000).rounded() / 1000
    }

    /// The samples of the first turn after the output has opened again. A turn later, a fault could be gone.
    func firstSamples() async throws -> [Float] {
        for _ in 0..<10 where !sound.engine.isRunning { await Task.yield() }
        return try sound.render(frames: 4_800)
    }

    /// The system has stopped the engine and has sent its notice, but the speaker had no turn yet.
    func announceAnotherOutput() {
        sound.engine.stop()
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: sound.engine)
    }

    /// What the system does when headphones come or go. Its notice comes from a thread of its own.
    func changeTheOutput() async {
        let engine = sound.engine
        engine.stop()
        await Task.detached {
            NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: engine)
        }.value
        await clock.letTasksRun()
    }
}
