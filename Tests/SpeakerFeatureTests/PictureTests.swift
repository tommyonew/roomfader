import Foundation
import SpeakerProtocol
import Testing
@testable import SpeakerBluetooth
@testable import SpeakerFeature

private let folder = ProcessInfo.processInfo.environment["PICTURES"]

/// Draws the window into files, so that a person can look at it. `make pictures` asks for them. The radio is played
/// and the sound goes into memory, so the pictures show no real phone.
@MainActor @Suite(.enabled(if: folder != nil)) struct PictureTests {
    private func draw(
        _ name: String, _ bench: Bench, size: CGSize = CGSize(width: 420, height: 700), isDark: Bool = false
    ) throws {
        let url = URL(filePath: try #require(folder))
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let window = DrawnWindow(bench.speaker, size: size, isDark: isDark)
        try window.png().write(to: url.appending(path: "\(name).png"))
    }

    @Test func aNewSpeakerInLightAndDark() throws {
        let bench = Bench()
        bench.speaker.begin()
        try draw("new-light", bench)
        try draw("new-dark", bench, isDark: true)
    }

    @Test func twoPhonesAndMusic() throws {
        let bench = Bench(name: "Maria’s MacBook Air")
        bench.open()
        bench.speaker.apply(.setPlaying(true))
        bench.clock.jump(by: .seconds(4_400))
        bench.speaker.apply(.setVolume(Volume(percent: 65)))
        bench.speaker.apply(.setEqualizer(Preset.punch.equalizer))
        try draw("two-phones-light", bench)
        try draw("two-phones-dark", bench, isDark: true)
        try draw("two-phones-small", bench, size: CGSize(width: 360, height: 320))
    }

    @Test func twoProblemsAtOnce() throws {
        let bench = Bench(isOutputThere: false)
        bench.open()
        bench.radio.report(.status(.blocked(.notAllowed)))
        try draw("problems-light", bench, size: CGSize(width: 420, height: 1000))
        try draw("problems-dark", bench, size: CGSize(width: 420, height: 1000), isDark: true)
    }
}
