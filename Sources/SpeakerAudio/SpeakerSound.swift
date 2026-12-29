import AVFAudio
import SpeakerProtocol

public enum SoundError: Error, Equatable {
    case cannotStart(code: Int)
    case cannotRender(code: Int)
}

/// The sound of the speaker. It follows the state that it is given.
@MainActor public final class SpeakerSound {
    public enum Output: Sendable {
        case loudspeaker
        /// Nothing is heard. `render(frames:)` returns the samples instead.
        case memory
    }

    public nonisolated static let sampleRate = 48_000
    private static let widthInOctaves: Float = 1.5
    private static let framesPerRender: AVAudioFrameCount = 512
    private static let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 1)

    private let output: Output
    private let loop: [Float]
    let engine = AVAudioEngine()
    private let filters = AVAudioUnitEQ(numberOfBands: Band.allCases.count)
    private let playback = Playback()

    public private(set) var failure: SoundError?

    public convenience init(output: Output = .loudspeaker) {
        self.init(output: output, loop: Music.loop())
    }

    init(
        output: Output, loop: [Float],
        startEngine: @escaping (AVAudioEngine) throws -> Void = { try $0.start() }
    ) {
        self.output = output
        self.loop = loop
        for (band, filter) in zip(Band.allCases, filters.bands) {
            filter.filterType = .parametric
            filter.frequency = Float(band.frequency)
            filter.bandwidth = Self.widthInOctaves
            filter.bypass = false
        }
        engine.attach(filters)
    }

    public func apply(_ state: SpeakerState) {
        for (band, filter) in zip(Band.allCases, filters.bands) {
            filter.gain = Float(state.equalizer[band].decibels)
        }
        let share = Float(state.volume.percent) / 100
        playback.loudness.store(state.isPlaying ? share * share : 0, ordering: .relaxed)
    }

    public func start() throws(SoundError) {
        guard let format = Self.format else { throw .cannotStart(code: Int(kAudioFormatUnsupportedDataFormatError)) }
        do {
            // Before the mixer is touched, because the mixer would open the loudspeaker.
            if output == .memory {
                try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: Self.framesPerRender)
            }
            let source = loopSource(loop, following: playback)
            engine.attach(source)
            engine.connect(source, to: filters, format: format)
            engine.connect(filters, to: engine.mainMixerNode, format: format)
            try engine.start()
        } catch {
            throw .cannotStart(code: (error as NSError).code)
        }
    }

    public func stop() {}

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
}
