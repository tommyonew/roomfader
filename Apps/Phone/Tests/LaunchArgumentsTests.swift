import SpeakerClient
import SpeakerSimulator
import Testing

@MainActor @Suite struct LaunchArgumentsTests {
    /// A wait divided by 0 would crash the app.
    @Test(arguments: ["0", "-2", "fast"])
    func aSpeedThatMakesNoSenseIsIgnored(speed: String) {
        #expect(LaunchArguments(values: ["clockSpeed": speed]).clock is ContinuousClock)
    }

    /// Without a sensible number, the app must not send anything by itself.
    @Test(arguments: [("200", 200), ("0", nil), ("-5", nil), ("many", nil), (nil, nil)] as [(String?, Int?)])
    func onlyARealNumberOfCommandsIsTimed(argument: String?, count: Int?) {
        #expect(LaunchArguments(values: argument.map { ["timeCommands": $0] } ?? [:]).commandsToTime == count)
    }

    @Test(arguments: [("YES", false), ("NO", true)])
    func onlyYesSilencesTheSpeaker(answer: String, isInReach: Bool) {
        let speaker = SimulatedSpeaker()
        let finder = SimulatedFinder(speaker: speaker)
        LaunchArguments(values: ["speakerSilent": answer]).apply(to: speaker, and: finder)
        #expect(speaker.isInReach == isInReach)
    }
}
