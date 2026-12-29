import AVFAudio
import SpeakerProtocol
import Testing
@testable import SpeakerAudio

/// Plugging in headphones makes the system stop the engine and send a notice. Here the tests do both.
@MainActor @Suite struct OutputTests {
    private static let noDevice = NSError(domain: NSOSStatusErrorDomain, code: -10875)

    @Test func anErrorOfTheAudioSystemReachesTheCaller() {
        let sound = SpeakerSound(output: .memory, loop: tone(1000)) { _ in throw Self.noDevice }
        #expect(throws: SoundError.cannotStart(code: -10875)) { try sound.start() }
    }

    /// -80802 is `AVAudioEngineManualRenderingErrorNotRunning`.
    @Test func aStoppedSpeakerHasNoSamples() throws {
        let sound = try speaker(playing: tone(1000), state())
        _ = try sound.render(frames: second / 4)
        sound.stop()
        #expect(throws: SoundError.cannotRender(code: -80802)) { try sound.render(frames: 512) }
    }

    @Test func aSecondStartChangesNothing() throws {
        let sound = try speaker(playing: tone(100), state())
        var samples = try sound.render(frames: second / 4)
        try sound.start()
        samples += try sound.render(frames: second / 4)
        #expect(largestJump(in: samples) < 0.001)
    }

    /// Each sample of this loop is its own place in the loop, as a share of a second.
    @Test func afterAStopTheMusicFadesInWhereItStopped() throws {
        let sound = try speaker(playing: (0..<second).map { Float($0) / Float(second) }, state())
        _ = try sound.render(frames: second / 2)
        sound.stop()
        try sound.start()
        let samples = try sound.render(frames: second / 4)
        #expect(abs(samples[0]) < 0.001)
        #expect(abs(samples[second / 4 - 1] - 0.75) < 0.001)
    }

    /// The loudspeaker asks for its first samples before `start()` has returned.
    @Test func everyStartFadesInFromTheFirstSample() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: Double(second), channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512))
        let sound = SpeakerSound(output: .memory, loop: [0.2]) { engine in
            try engine.start()
            _ = try engine.renderOffline(512, to: buffer)
        }
        sound.apply(state())
        for _ in 1...2 {
            try sound.start()
            var samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData?[0], count: 512))
            samples += try sound.render(frames: second / 4)
            #expect(abs(samples[0]) < 0.001)
            #expect(largestJump(in: samples) < 0.001)
            sound.stop()
        }
    }

    @Test func theMusicComesBackWhenTheOutputChanges() async throws {
        let sound = try speaker(playing: tone(1000), state(volume: 50))
        _ = try sound.render(frames: second / 4)
        await changeTheOutput(of: sound)
        #expect(sound.failure == nil)
        let samples = try sound.render(frames: second / 2)
        #expect(abs(peak(of: samples) - 0.05) < 0.001)
    }

    @Test func aStoppedSpeakerStaysStoppedWhenTheOutputChanges() async throws {
        let sound = try speaker(playing: tone(1000), state())
        sound.stop()
        await changeTheOutput(of: sound)
        #expect(!sound.engine.isRunning)
    }

    @Test func aFailureStaysUntilTheMusicIsBack() async throws {
        var isDeviceThere = true
        let sound = SpeakerSound(output: .memory, loop: tone(1000)) { engine in
            guard isDeviceThere else { throw Self.noDevice }
            try engine.start()
        }
        try sound.start()
        isDeviceThere = false
        await changeTheOutput(of: sound)
        #expect(sound.failure == .cannotStart(code: -10875))
        isDeviceThere = true
        await changeTheOutput(of: sound)
        #expect(sound.failure == nil)
        #expect(sound.engine.isRunning)
    }

    @Test func aStartThatFailsIsShownUntilTheStop() {
        let sound = SpeakerSound(output: .memory, loop: tone(1000)) { _ in throw Self.noDevice }
        #expect(throws: SoundError.cannotStart(code: -10875)) { try sound.start() }
        #expect(sound.failure == .cannotStart(code: -10875))
        sound.stop()
        #expect(sound.failure == nil)
    }

    /// Whoever listens may have paused in the meantime. So the old state is never heard again.
    @Test(arguments: [true, false])
    func afterAFailureTheSoundTellsOfItAndIsSilentUntilItGetsAState(byItself: Bool) async throws {
        var isDeviceThere = true
        let sound = SpeakerSound(output: .memory, loop: tone(1000)) { engine in
            guard isDeviceThere else { throw Self.noDevice }
            try engine.start()
        }
        sound.apply(state())
        try sound.start()
        _ = try sound.render(frames: second / 4)
        var heard: [SoundError?] = []
        sound.whenItBreaksOff = { [weak sound] in heard.append(sound?.failure) }
        isDeviceThere = false
        await changeTheOutput(of: sound)
        #expect(heard == [.cannotStart(code: -10875)])
        isDeviceThere = true
        if byItself { await changeTheOutput(of: sound) } else { try sound.start() }
        #expect(peak(of: try sound.render(frames: second / 4)) < 0.000001)
        sound.apply(state())
        _ = try sound.render(frames: second / 4)
        #expect(abs(peak(of: try sound.render(frames: second / 4)) - 0.2) < 0.001)
        #expect(heard.count == 1)
    }

    /// The loudspeaker asks for samples from a thread of its own, and not from the main actor.
    @Test func anotherThreadMayAskForSamples() async throws {
        let engine = try speaker(playing: tone(1000), state()).engine
        let samples = try await Task.detached {
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 512))
            for _ in 0..<4 { _ = try engine.renderOffline(512, to: buffer) }
            return Array(UnsafeBufferPointer(start: buffer.floatChannelData?[0], count: 512))
        }.value
        #expect(peak(of: samples) > 0.1)
    }

    /// The notice comes from a thread of the system. The speaker then needs a turn on the main actor.
    private func changeTheOutput(of sound: SpeakerSound) async {
        let engine = sound.engine
        engine.stop()
        await Task.detached {
            NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: engine)
        }.value
        for _ in 0..<100 { await Task.yield() }
    }
}
