import SwiftUI
import Testing
@testable import SpeakerViews

/// Red, green and blue from 0 to 255, as they are written in the code.
private func parts(_ paint: Paint, isEnabled: Bool, _ scheme: ColorScheme) -> [Int] {
    var environment = EnvironmentValues()
    environment.isEnabled = isEnabled
    environment.colorScheme = scheme
    let color = paint.resolve(in: environment)
    return [color.red, color.green, color.blue].map { Int(($0 * 255).rounded()) }
}

@Suite struct PaintTests {
    @Test func eachColourHasALightAndADarkVersion() {
        #expect(parts(.accent, isEnabled: true, .light) == [0x0B, 0x6B, 0x66])
        #expect(parts(.accent, isEnabled: true, .dark) == [0x6F, 0xD6, 0xCB])
    }

    @Test func whatIsLockedTurnsGrey() {
        for paint in [Paint.accent, .ink, .quiet] {
            #expect(parts(paint, isEnabled: false, .light) == [0x61, 0x6C, 0x6A])
            #expect(parts(paint, isEnabled: false, .dark) == [0x8D, 0x99, 0x97])
        }
        #expect(parts(.card, isEnabled: false, .light) == [0xFF, 0xFF, 0xFF])
    }

    /// Apple's audit doesn't see the texts beside the sliders, because they are hidden from VoiceOver.
    @Test(arguments: [ColorScheme.light, .dark], [true, false])
    func eachTextCanBeReadOnWhatIsBehindIt(scheme: ColorScheme, isEnabled: Bool) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        environment.isEnabled = isEnabled
        func light(_ paint: Paint) -> Double {
            let color = paint.resolve(in: environment)
            return Double(0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue)
        }
        let pairs: [(String, Paint, Paint)] = [
            ("ink on card", .ink, .card), ("ink on background", .ink, .background),
            ("quiet on card", .quiet, .card), ("quiet on background", .quiet, .background),
            ("accent on card", .accent, .card), ("accent on background", .accent, .background),
            ("the text of a marked button", .onAccent, .accent),
        ]
        for (name, text, behind) in pairs {
            let both = [light(text), light(behind)].sorted()
            #expect((both[1] + 0.05) / (both[0] + 0.05) >= 4.5, "\(name)")
        }
    }
}
