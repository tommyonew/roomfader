import SwiftUI
import Testing
@testable import RemoteFeature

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
}
