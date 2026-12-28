import SpeakerProtocol
import Testing

private let quiet = SpeakerState(volume: Volume(percent: 20), equalizer: .flat, isPlaying: false, battery: Battery(percent: 80))

@Suite struct SpeakerStateTests {
    @Test func eachCommandChangesOnlyItsOwnPart() {
        let warm = Equalizer(bass: 4, treble: -2)
        let playing = SpeakerState(volume: Volume(percent: 20), equalizer: warm, isPlaying: true, battery: Battery(percent: 80))

        var expected = playing
        expected.volume = Volume(percent: 55)
        #expect(playing.applying([.setVolume(Volume(percent: 55))]) == expected)

        expected = playing
        expected.equalizer = Equalizer(bass: 4, mid: 6, treble: -2)
        #expect(playing.applying([.setGain(.mid, Gain(decibels: 6))]) == expected)

        expected = playing
        expected.equalizer = Equalizer(highMid: -3)
        #expect(playing.applying([.setEqualizer(Equalizer(highMid: -3))]) == expected)

        var paused = playing
        paused.isPlaying = false
        #expect(playing.applying([.setPlaying(false)]) == paused)
        #expect(paused.applying([.setPlaying(true)]) == playing)
        #expect(paused.applying([.setGain(.bass, Gain(decibels: 4))]) == paused)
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
    }

    @Test func aGainOfAnySizeStaysInsideTheRange() {
        #expect(Gain(decibels: .infinity).decibels == 12)
        #expect(Gain(decibels: -1e19).decibels == -12)
        #expect(Gain(decibels: .nan).decibels == 0)
        #expect(Battery(percent: -1).percent == 0)
    }

    @Test(arguments: [(.bass, 80), (.lowMid, 250), (.mid, 1000), (.highMid, 3500), (.treble, 10000)] as [(Band, Double)])
    func aBandHasTheFrequencyOfTheSpec(band: Band, frequency: Double) {
        #expect(band.frequency == frequency)
    }

    /// The gains are typed in from the table in SPEC 7.
    @Test(arguments: [
        (.flat, Equalizer(bass: 0, lowMid: 0, mid: 0, highMid: 0, treble: 0)),
        (.warm, Equalizer(bass: 4, lowMid: 2.5, mid: 0, highMid: -1.5, treble: -2)),
        (.vocal, Equalizer(bass: -3, lowMid: 0, mid: 3, highMid: 3.5, treble: 1)),
        (.punch, Equalizer(bass: 6, lowMid: 1, mid: -1.5, highMid: 2, treble: 4)),
        (.night, Equalizer(bass: -6, lowMid: -1, mid: 1, highMid: 0, treble: -3)),
    ] as [(Preset, Equalizer)])
    func aPresetIsRecognisedByItsGains(preset: Preset, gains: Equalizer) {
        #expect(preset.equalizer == gains)
        #expect(Preset(gains) == preset)
    }

    @Test func aSettingOfTheirOwnIsNoPreset() {
        #expect(Preset.allCases.count == 5)
        #expect(Preset(Equalizer(bass: 0.5)) == nil)
    }
}

@Suite struct CommandNumberTests {
    @Test func theNumberAfter255Is1() throws {
        #expect(CommandNumber.first.value == 1)
        #expect(CommandNumber.first.next.value == 2)
        #expect(try #require(CommandNumber(255)).next == .first)
        #expect(CommandNumber(0) == nil)
    }
}
