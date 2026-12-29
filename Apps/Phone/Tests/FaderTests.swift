import SpeakerClient
import SpeakerProtocol
import SwiftUI
import Testing
import UIKit
@testable import RemoteFeature

/// The remote in a window. An interface test sees neither the knob of a slider nor the swipes of VoiceOver.
@MainActor private final class ShownRemote {
    private(set) var sent: [SpeakerCommand] = []
    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 414, height: 896))

    init(volume: Int = 30, bass: Double = 0, attempt: Int? = nil) {
        show(volume: volume, bass: bass, attempt: attempt)
        window.isHidden = false
        window.layoutIfNeeded()
    }

    func show(volume: Int, bass: Double, attempt: Int? = nil) {
        let state = SpeakerState(
            volume: Volume(percent: volume), equalizer: Equalizer(bass: bass), isPlaying: false,
            battery: Battery(percent: 88)
        )
        let view = RemoteView(
            remote: Remote(name: "Kitchen", speaker: state, attempt: attempt),
            send: { [weak self] in self?.sent.append($0) }, disconnect: {}
        )
        if let controller = window.rootViewController as? UIHostingController<RemoteView> {
            controller.rootView = view
        } else {
            window.rootViewController = UIHostingController(rootView: view)
        }
        window.layoutIfNeeded()
    }

    func slider(_ name: String) throws -> UISlider {
        var views: [UIView] = [window]
        while let view = views.popLast() {
            if let slider = view as? UISlider, slider.accessibilityLabel == name { return slider }
            views += view.subviews
        }
        throw NoSlider(name: name)
    }

    struct NoSlider: Error { let name: String }
}

@MainActor @Suite struct FaderTests {
    /// UISlider keeps a share of its range, so 30 of 100 comes back as 30.000002.
    private func expectKnob(of slider: UISlider, at value: Float, _ place: SourceLocation = #_sourceLocation) {
        #expect(abs(slider.value - value) < 0.001, "\(slider.value)", sourceLocation: place)
    }

    @Test func theKnobFollowsTheSessionWhileNobodyTouchesIt() throws {
        let remote = ShownRemote(volume: 30, bass: 0)
        expectKnob(of: try remote.slider("Volume"), at: 30)
        remote.show(volume: 80, bass: -4.5)
        expectKnob(of: try remote.slider("Volume"), at: 80)
        expectKnob(of: try remote.slider("Bass"), at: -4.5)
        #expect(try remote.slider("Volume").accessibilityValue == "80 percent")
        #expect(remote.sent.isEmpty)
    }

    @Test func theKnobStaysUnderTheFinger() throws {
        let remote = ShownRemote(bass: 0)
        let bass = try remote.slider("Bass")
        bass.sendActions(for: .touchDown)
        bass.value = 7.2
        remote.show(volume: 30, bass: 7)
        expectKnob(of: bass, at: 7.2)
    }

    /// No new state comes when the finger leaves, so nothing else would move the knob.
    @Test(arguments: [UIControl.Event.touchUpInside, .touchUpOutside, .touchCancel])
    func theKnobGoesToTheSessionWhenTheFingerLeaves(end: UIControl.Event) throws {
        let bass = try ShownRemote(bass: 7).slider("Bass")
        bass.sendActions(for: .touchDown)
        bass.value = 7.2
        bass.sendActions(for: end)
        expectKnob(of: bass, at: 7)
    }

    /// A share of the track, not a value: 0.5 is 0 decibels, in the middle.
    @Test func theColourOfABandBeginsInTheMiddle() throws {
        guard #available(iOS 26, *) else { return }
        let remote = ShownRemote(volume: 30, bass: 3)
        #expect(try remote.slider("Bass").trackConfiguration?.neutralValue == 0.5)
        #expect(try remote.slider("Volume").trackConfiguration == nil)
    }

    @Test func aDragSendsEachOfItsValues() throws {
        let remote = ShownRemote()
        let bass = try remote.slider("Bass")
        for value in [2.2, 5.9] as [Float] {
            bass.value = value
            bass.sendActions(for: .valueChanged)
        }
        #expect(remote.sent == [.setGain(.bass, Gain(decibels: 2)), .setGain(.bass, Gain(decibels: 6))])
    }

    @Test func voiceOverMovesInStepsThatMakeSense() throws {
        let remote = ShownRemote(volume: 30, bass: 2.5)
        try remote.slider("Volume").accessibilityIncrement()
        try remote.slider("Bass").accessibilityDecrement()
        #expect(remote.sent == [.setVolume(Volume(percent: 35)), .setGain(.bass, Gain(decibels: 1.5))])
    }

    @Test func voiceOverStopsAtTheEnd() throws {
        let remote = ShownRemote(volume: 98, bass: -12)
        try remote.slider("Volume").accessibilityIncrement()
        try remote.slider("Bass").accessibilityDecrement()
        #expect(remote.sent == [.setVolume(Volume(percent: 100))])
    }

    @Test func aLockedSliderSendsNothing() throws {
        let remote = ShownRemote(volume: 30, attempt: 2)
        let volume = try remote.slider("Volume")
        #expect(!volume.isEnabled)
        volume.accessibilityIncrement()
        #expect(remote.sent.isEmpty)
        remote.show(volume: 30, bass: 0)
        #expect(volume.isEnabled)
    }
}
