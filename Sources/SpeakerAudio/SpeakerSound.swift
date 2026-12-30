import AVFAudio
import Observation
import SpeakerProtocol

/// The code is the one that the audio system gave.
public enum SoundError: Error, Equatable {
    case cannotStart(code: Int)
    case cannotRender(code: Int)
}

/// The sound of the speaker. It follows the state that it is given, and it is silent until it gets one.
@MainActor @Observable public final class SpeakerSound {
    public enum Output: Sendable {
        case loudspeaker
        /// Nothing is heard. `render(frames:)` returns the samples instead.
        case memory
    }

    public nonisolated static let sampleRate = 48_000
    private static let widthInOctaves: Float = 1.5
    private static let framesPerRender: AVAudioFrameCount = 512
    private static let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 1)

    /// Why the output is closed. It is nil again when the output opens, and after `stop`.
    public private(set) var failure: SoundError?
    /// Called in the turn in which the music can't go on by itself, because the headphones are gone, for example.
    /// A turn later, a new output could be there already.
    @ObservationIgnored public var whenItBreaksOff: (@MainActor () -> Void)?

    let engine = AVAudioEngine()
    private let filters = AVAudioUnitEQ(numberOfBands: Band.allCases.count)
    private let playback = Playback()
    private let output: Output
    private let loop: [Float]
    private let startEngine: (AVAudioEngine) throws -> Void
    private var isStarted = false

    public convenience init(output: Output = .loudspeaker) {
        self.init(output: output, loop: Music.loop())
    }

    init(
        output: Output, loop: [Float],
        startEngine: @escaping (AVAudioEngine) throws -> Void = { try $0.start() }
    ) {
        self.output = output
        self.loop = loop
        self.startEngine = startEngine
        for (band, filter) in zip(Band.allCases, filters.bands) {
            filter.filterType = .parametric
            filter.frequency = Float(band.frequency)
            filter.bandwidth = Self.widthInOctaves
            filter.bypass = false
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(outputChanged), name: .AVAudioEngineConfigurationChange, object: engine
        )
    }

    /// Volume, equalizer and pause. A change slides to its new value, so it doesn't click.
    public func apply(_ state: SpeakerState) {
        for (band, filter) in zip(Band.allCases, filters.bands) {
            filter.gain = Float(state.equalizer[band].decibels)
        }
        let share = Float(state.volume.percent) / 100
        playback.loudness.store(state.isPlaying ? share * share : 0, ordering: .relaxed)
    }

    /// Opens the output. The music plays when the state says so.
    /// After a failure it is silent until it gets a state again, because the one from before may be old.
    public func start() throws(SoundError) {
        guard !engine.isRunning else { return }
        do throws(SoundError) {
            try open()
        } catch {
            playback.loudness.store(0, ordering: .relaxed)
            failure = error
            throw error
        }
        isStarted = true
        failure = nil
    }

    /// Closes the output at once. To fade out first, apply a paused state.
    public func stop() {
        isStarted = false
        failure = nil
        engine.stop()
    }

    /// The next samples, for an output in memory only.
    public func render(frames: Int) throws(SoundError) -> [Float] {
        guard let format = Self.format,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: Self.framesPerRender)
        else { throw .cannotRender(code: Int(kAudioFormatUnsupportedDataFormatError)) }
        var samples: [Float] = []
        while samples.count < frames {
            let count = min(Self.framesPerRender, AVAudioFrameCount(frames - samples.count))
            let status: AVAudioEngineManualRenderingStatus
            do {
                status = try engine.renderOffline(count, to: buffer)
            } catch {
                throw .cannotRender(code: (error as NSError).code)
            }
            guard status == .success else { throw .cannotRender(code: status.rawValue) }
            samples += UnsafeBufferPointer(start: buffer.floatChannelData?[0], count: Int(buffer.frameLength))
        }
        return samples
    }

    private func open() throws(SoundError) {
        guard let format = Self.format else { throw .cannotStart(code: Int(kAudioFormatUnsupportedDataFormatError)) }
        do {
            try connect(format)
            playback.isStarting.store(true, ordering: .relaxed)
            try startEngine(engine)
        } catch {
            throw .cannotStart(code: (error as NSError).code)
        }
    }

    /// Only before the first start. Connected a second time, the mixer would play 3 dB quieter.
    private func connect(_ format: AVAudioFormat) throws {
        guard !engine.attachedNodes.contains(filters) else { return }
        // Before the mixer is touched, because the mixer would open the loudspeaker.
        if output == .memory {
            try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: Self.framesPerRender)
        }
        let source = loopSource(loop, following: playback)
        engine.attach(source)
        engine.attach(filters)
        engine.connect(source, to: filters, format: format)
        engine.connect(filters, to: engine.mainMixerNode, format: format)
    }

    /// The system has stopped the engine, because headphones came or went, for example.
    /// It says so on a thread of its own, which must not wait for the engine.
    @objc nonisolated private func outputChanged() {
        Task { @MainActor in
            guard isStarted else { return }
            do throws(SoundError) { try start() } catch { whenItBreaksOff?() }
        }
    }
}
