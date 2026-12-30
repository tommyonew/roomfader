import SpeakerClient
import SpeakerProtocol
import Testing
@testable import RemoteFeature
@testable import SpeakerViews

private func speaker(_ equalizer: Equalizer = .flat, isPlaying: Bool = false) -> SpeakerState {
    SpeakerState(
        volume: Volume(percent: 45), equalizer: equalizer, isPlaying: isPlaying, battery: Battery(percent: 88)
    )
}

/// The remote of a state, or nil when the state shows something else.
private func remote(_ state: SessionState) -> Remote? {
    guard case .remote(let remote) = Screen(state) else { return nil }
    return remote
}

@Suite struct RemoteTests {
    @Test func showsWhatTheSessionSays() {
        let remote = remote(.connected(to: kitchen, showing: speaker(isPlaying: true)))
        #expect(remote?.name == "Kitchen")
        #expect(remote?.speaker == speaker(isPlaying: true))
        #expect(remote?.isLocked == false)
        #expect(remote?.status == "Connected")
    }

    @Test func controlsAreLockedWhileReconnecting() {
        let remote = remote(.reconnecting(to: kitchen, last: speaker(isPlaying: true), attempt: 2))
        #expect(remote?.isLocked == true)
        #expect(remote?.name == "Kitchen")
        #expect(remote?.speaker == speaker(isPlaying: true))
        #expect(remote?.status == "Reconnecting, try 2 of 5")
    }

    @Test(arguments: [
        (Equalizer(), .flat),
        (Equalizer(bass: 4, lowMid: 2.5, mid: 0, highMid: -1.5, treble: -2), .warm),
        (Equalizer(bass: -3, lowMid: 0, mid: 3, highMid: 3.5, treble: 1), .vocal),
        (Equalizer(bass: 6, lowMid: 1, mid: -1.5, highMid: 2, treble: 4), .punch),
        (Equalizer(bass: -6, lowMid: -1, mid: 1, highMid: 0, treble: -3), .night),
        (Equalizer(bass: 4, lowMid: 2.5, mid: 0, highMid: -1.5, treble: -2.5), nil),
    ] as [(Equalizer, Preset?)])
    func aPresetIsMarkedWhenItsGainsMatch(equalizer: Equalizer, preset: Preset?) {
        #expect(remote(.connected(to: kitchen, showing: speaker(equalizer)))?.speaker.preset == preset)
        #expect(remote(.reconnecting(to: kitchen, last: speaker(equalizer), attempt: 1))?.speaker.preset == preset)
    }

    @Test func theButtonAsksForTheOppositeAndSaysWhatIsNow() {
        let paused = remote(.connected(to: kitchen, showing: speaker()))?.speaker.playButton
        #expect(paused == PlayButton(label: "Play", value: "Paused", symbol: "play.fill", command: .setPlaying(true)))
        let playing = remote(.connected(to: kitchen, showing: speaker(isPlaying: true)))?.speaker.playButton
        #expect(playing == PlayButton(label: "Pause", value: "Playing", symbol: "pause.fill", command: .setPlaying(false)))
    }
}
