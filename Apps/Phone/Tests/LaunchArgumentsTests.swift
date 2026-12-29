import SpeakerClient
import SpeakerSimulator
import Testing

@MainActor @Suite struct LaunchArgumentsTests {
    /// A wait divided by 0 would crash the app.
    @Test(arguments: ["0", "-2", "fast"])
    func aSpeedThatMakesNoSenseIsIgnored(speed: String) {
        #expect(LaunchArguments(values: ["clockSpeed": speed]).clock is ContinuousClock)
    }

    @Test(arguments: [("YES", false), ("NO", true)])
    func onlyYesSilencesTheSpeaker(answer: String, isInReach: Bool) {
        let speaker = SimulatedSpeaker()
        let finder = SimulatedFinder(speaker: speaker)
        LaunchArguments(values: ["speakerSilent": answer]).apply(to: speaker, and: finder)
        #expect(speaker.isInReach == isInReach)
    }
}
