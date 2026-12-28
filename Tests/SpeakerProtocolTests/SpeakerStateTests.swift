import SpeakerProtocol
import Testing

private let quiet = SpeakerState(volume: Volume(percent: 20), equalizer: .flat, isPlaying: false, battery: 80)

@Suite struct SpeakerStateTests {
    @Test func eachCommandChangesOnlyItsOwnPart() {
        var state = quiet
        state.apply(.setVolume(Volume(percent: 55)))
        #expect(state == SpeakerState(volume: Volume(percent: 55), equalizer: .flat, isPlaying: false, battery: 80))

        state.apply(.setGain(.bass, Gain(decibels: 6)))
        #expect(state.equalizer == Equalizer(bass: 6))

        state.apply(.setEqualizer(Equalizer(treble: -3)))
        #expect(state.equalizer == Equalizer(treble: -3))

        state.apply(.setPlaying(true))
        #expect(state.isPlaying)
        #expect(state.volume.percent == 55)
    }

    @Test func commandsApplyInOrder() {
        let state = quiet.applying([
            .setGain(.mid, Gain(decibels: 2)), .setEqualizer(.flat), .setGain(.bass, Gain(decibels: 1)),
        ])
        #expect(state.equalizer == Equalizer(bass: 1))
        #expect(quiet.equalizer == .flat)
    }

    @Test func valuesStayInsideTheirRange() {
        #expect(Gain(decibels: 40).decibels == 12)
        #expect(Gain(decibels: -40).decibels == -12)
        #expect(Gain(decibels: 1.3).decibels == 1.5)
        #expect(Volume(percent: 140).percent == 100)
        #expect(Volume(percent: -3).percent == 0)
        #expect(Battery(percent: 101).percent == 100)
        #expect(Volume(percent: 50).amplitude == 0.25)
    }

    @Test func aPresetIsRecognisedByItsGains() {
        for preset in Preset.allCases {
            #expect(Preset(preset.equalizer) == preset)
        }
        #expect(Preset(Equalizer(bass: 0.5)) == nil)
    }
}
