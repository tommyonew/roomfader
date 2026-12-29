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

    func show(volume: Int = 30, bass: Double = 0, attempt: Int? = nil) {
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

    /// Another screen takes the place of the remote.
    func leave() {
        window.rootViewController = UIViewController()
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

private extension UISlider {
    /// What UIKit does when a finger moves the knob.
    func drag(to value: Float) {
        self.value = value
        sendActions(for: .valueChanged)
    }
}

@MainActor @Suite struct FaderTests {
    /// UISlider keeps a share of its range, so 30 of 100 comes back as 30.000002.
    private func expectKnob(of slider: UISlider, at value: Float, _ place: SourceLocation = #_sourceLocation) {
        #expect(abs(slider.value - value) < 0.001, "\(slider.value)", sourceLocation: place)
    }

    private func volumes(_ percents: Int...) -> [SpeakerCommand] {
        percents.map { .setVolume(Volume(percent: $0)) }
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

    /// UIKit has an event of its own for a second touch that comes quickly after the first.
    @Test(arguments: [UIControl.Event.touchDown, .touchDownRepeat])
    func theKnobStaysUnderTheFinger(begin: UIControl.Event) throws {
        let remote = ShownRemote(bass: 0)
        let bass = try remote.slider("Bass")
        bass.sendActions(for: begin)
        bass.drag(to: 7.2)
        remote.show(bass: 7)
        expectKnob(of: bass, at: 7.2)
        #expect(remote.sent == [.setGain(.bass, Gain(decibels: 7))])
    }

    /// UISlider sends one more value after the end of the touch, and it can be shifted by a point.
    @Test(arguments: [UIControl.Event.touchUpInside, .touchUpOutside, .touchCancel])
    func aDragIsOverWhenTheFingerLeaves(end: UIControl.Event) throws {
        let remote = ShownRemote(bass: 7)
        let bass = try remote.slider("Bass")
        bass.sendActions(for: .touchDown)
        bass.drag(to: 7.2)
        bass.sendActions(for: end)
        expectKnob(of: bass, at: 7)
        bass.drag(to: 7.8)
        #expect(remote.sent == [.setGain(.bass, Gain(decibels: 7))])
        expectKnob(of: bass, at: 7)
    }

    /// The value stays the same here, so only the lock can end the drag.
    @Test func aDragIsOverWhenTheLinkEnds() throws {
        let remote = ShownRemote(volume: 30)
        let volume = try remote.slider("Volume")
        volume.sendActions(for: .touchDown)
        volume.drag(to: 80.3)
        remote.show(volume: 80)
        remote.show(volume: 80, attempt: 1)
        expectKnob(of: volume, at: 80)
        remote.show(volume: 80)
        volume.drag(to: 81)
        #expect(remote.sent == volumes(80))
        expectKnob(of: volume, at: 80)
        volume.sendActions(for: .touchDown)
        volume.drag(to: 82)
        #expect(remote.sent == volumes(80, 82))
    }

    /// When Bluetooth goes off, a message replaces the remote at once. So the slider is never locked.
    @Test func aDragIsOverWhenTheSliderDisappears() throws {
        let remote = ShownRemote(volume: 30)
        let volume = try remote.slider("Volume")
        volume.sendActions(for: .touchDown)
        volume.drag(to: 80)
        remote.leave()
        #expect(volume.window == nil)
        volume.drag(to: 81)
        #expect(remote.sent == volumes(80))
    }

    @Test func aDragIsOverWhenSomebodyElseChangesTheValue() throws {
        let remote = ShownRemote(volume: 30)
        let volume = try remote.slider("Volume")
        volume.sendActions(for: .touchDown)
        volume.drag(to: 60.3)
        remote.show(volume: 60)
        remote.show(volume: 10)
        expectKnob(of: volume, at: 10)
        volume.drag(to: 61)
        volume.sendActions(for: .touchUpInside)
        volume.drag(to: 61)
        #expect(remote.sent == volumes(60))
        expectKnob(of: volume, at: 10)
        volume.sendActions(for: .touchDown)
        volume.drag(to: 12)
        #expect(remote.sent == volumes(60, 12))
    }

    /// The finger has not asked for anything yet, but it was on the old value.
    @Test func aFingerThatOnlyRestsLosesTheKnobToo() throws {
        let remote = ShownRemote(volume: 60)
        let volume = try remote.slider("Volume")
        volume.sendActions(for: .touchDown)
        remote.show(volume: 10)
        expectKnob(of: volume, at: 10)
        volume.drag(to: 61)
        #expect(remote.sent.isEmpty)
        expectKnob(of: volume, at: 10)
    }

    /// A share of the track, not a value: 0.5 is 0 decibels, in the middle.
    @Test func theColourOfABandBeginsInTheMiddle() throws {
        guard #available(iOS 26, *) else { return }
        let remote = ShownRemote(volume: 30, bass: 3)
        #expect(try remote.slider("Bass").trackConfiguration?.neutralValue == 0.5)
        #expect(try remote.slider("Volume").trackConfiguration == nil)
    }

    /// The session shows rounded values, and that must not end the drag.
    @Test func aDragSendsEachOfItsValues() throws {
        let remote = ShownRemote(volume: 30, bass: 0)
        let volume = try remote.slider("Volume")
        let bass = try remote.slider("Bass")
        volume.sendActions(for: .touchDown)
        bass.sendActions(for: .touchDown)
        var expected: [SpeakerCommand] = []
        for (finger, percent, gain, decibels) in [
            (41.4, 41, 0.3, 0.5), (60.6, 61, 2.2, 2), (99.7, 100, 5.8, 6), (0.4, 0, -3.3, -3.5),
        ] as [(Float, Int, Float, Double)] {
            volume.drag(to: finger)
            bass.drag(to: gain)
            remote.show(volume: percent, bass: decibels)
            expected += [.setVolume(Volume(percent: percent)), .setGain(.bass, Gain(decibels: decibels))]
        }
        #expect(remote.sent == expected)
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
        volume.sendActions(for: .touchDown)
        volume.drag(to: 80)
        #expect(remote.sent.isEmpty)
        expectKnob(of: volume, at: 30)
        // The finger is still there, but it came down when the slider was locked.
        remote.show(volume: 30)
        #expect(volume.isEnabled)
        volume.drag(to: 80)
        #expect(remote.sent.isEmpty)
    }
}
