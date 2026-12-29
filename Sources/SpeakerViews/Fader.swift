import SwiftUI

/// A slider that shows only what it is given, and passes on each new position.
struct Fader: View {
    let name: String
    let spoken: String
    let position: Double
    let range: ClosedRange<Double>
    /// How far one swipe of VoiceOver moves it.
    let step: Double
    /// The smallest difference that the speaker knows.
    let grain: Double
    /// Where the coloured part of the track begins, if not at the left end.
    var middle: Double?
    let move: (Double) -> Void

    var body: some View {
        #if os(iOS)
        TallSlider(fader: self).frame(height: 44)
        #else
        // Only for the package tests, which run on a Mac.
        Slider(value: Binding(get: { position }, set: { move($0) }), in: range) { Text(name) }
        #endif
    }

    /// A position as the speaker is going to show it. So rounding never ends a drag.
    func rounded(_ value: Double) -> Double { (value / grain).rounded() * grain }
}

#if os(iOS)
/// This is not the slider of SwiftUI because of its size: that one is 31 points high, as measured on iOS 27.3,
/// takes no touches beside that, and can't be made higher. UISlider takes touches on its whole frame.
private struct TallSlider: UIViewRepresentable {
    let fader: Fader

    func makeUIView(context: Context) -> SteppingSlider {
        let slider = SteppingSlider()
        slider.step = Float(fader.step)
        slider.minimumValue = Float(fader.range.lowerBound)
        slider.maximumValue = Float(fader.range.upperBound)
        if #available(iOS 26, *), let middle = fader.middle {
            // A share of the track, not a value.
            let share = (middle - fader.range.lowerBound) / (fader.range.upperBound - fader.range.lowerBound)
            slider.trackConfiguration = .init(allowsTickValuesOnly: false, neutralValue: Float(share), ticks: [])
        }
        let begin: UIControl.Event = [.touchDown, .touchDownRepeat]
        let end: UIControl.Event = [.touchUpInside, .touchUpOutside, .touchCancel]
        slider.addAction(UIAction { ($0.sender as? SteppingSlider)?.beginDrag() }, for: begin)
        slider.addAction(UIAction { ($0.sender as? SteppingSlider)?.drag() }, for: .valueChanged)
        slider.addAction(UIAction { ($0.sender as? SteppingSlider)?.endDrag() }, for: end)
        return slider
    }

    func updateUIView(_ slider: SteppingSlider, context: Context) {
        slider.ask = {
            let position = fader.rounded($0)
            fader.move(position)
            return position
        }
        slider.show(fader.position, isEnabled: context.environment.isEnabled)
        slider.minimumTrackTintColor = UIColor(Color(Paint.accent.resolve(in: context.environment)))
        slider.accessibilityLabel = fader.name
        slider.accessibilityValue = fader.spoken
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SteppingSlider, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 200, height: proposal.height ?? 44)
    }
}

/// A value of the finger counts only during its drag. The drag is over when the finger leaves, when the slider is
/// locked or disappears, or when the session shows a value that this finger didn't ask for. Otherwise a finger that
/// only rests there could send an old, louder value.
private final class SteppingSlider: UISlider {
    /// By itself, a swipe of VoiceOver moves a slider by a tenth of its range. That is 2.4 decibels.
    var step: Float = 0
    var ask: (Double) -> Double = { $0 }
    private var shown = 0.0
    /// What the finger asked for last, or nil when there is no drag.
    private var asked: Double?

    /// During a drag, the knob stays under the finger. With the rounded values, it would jump from step to step.
    func show(_ position: Double, isEnabled: Bool) {
        self.isEnabled = isEnabled
        shown = position
        if !isEnabled || asked != position { endDrag() }
    }

    func beginDrag() {
        asked = isEnabled ? shown : nil
    }

    /// UIKit goes on moving the knob when the drag is over and the finger is still there.
    func drag() {
        if asked != nil { asked = ask(Double(value)) } else { endDrag() }
    }

    func endDrag() {
        asked = nil
        value = Float(shown)
    }

    /// A message can replace the remote at once, and then the slider is never locked.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { endDrag() }
    }

    override func accessibilityIncrement() { move(by: step) }
    override func accessibilityDecrement() { move(by: -step) }

    /// Without a touch, so without a drag.
    private func move(by step: Float) {
        guard isEnabled else { return }
        let before = value
        value += step
        if value != before { _ = ask(Double(value)) }
    }
}
#endif
