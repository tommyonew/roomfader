import SwiftUI

/// A slider that shows only what it is given, and passes on each new position.
struct Fader: View {
    let name: String
    let spoken: String
    let position: Double
    let range: ClosedRange<Double>
    /// How far one swipe of VoiceOver moves it.
    let step: Double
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
}

#if os(iOS)
/// This is not the slider of SwiftUI because of its size: that one is 31 points high, as measured on iOS 27.3,
/// takes no touches beside that, and can't be made higher. UISlider takes touches on its whole frame.
private struct TallSlider: UIViewRepresentable {
    let fader: Fader

    @MainActor final class Coordinator {
        var move: (Double) -> Void = { _ in }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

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
        let coordinator = context.coordinator
        slider.addAction(UIAction { action in
            (action.sender as? UISlider).map { coordinator.move(Double($0.value)) }
        }, for: .valueChanged)
        for (events, isHeld) in [
            (.touchDown, true), ([.touchUpInside, .touchUpOutside, .touchCancel], false),
        ] as [(UIControl.Event, Bool)] {
            slider.addAction(UIAction { ($0.sender as? SteppingSlider)?.isHeld = isHeld }, for: events)
        }
        return slider
    }

    func updateUIView(_ slider: SteppingSlider, context: Context) {
        context.coordinator.move = fader.move
        slider.sessionValue = Float(fader.position)
        slider.isEnabled = context.environment.isEnabled
        slider.minimumTrackTintColor = UIColor(Color(Paint.accent.resolve(in: context.environment)))
        slider.accessibilityLabel = fader.name
        slider.accessibilityValue = fader.spoken
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SteppingSlider, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 200, height: proposal.height ?? 44)
    }
}

/// By itself, a swipe of VoiceOver moves a slider by a tenth of its range. That is 2.4 decibels.
private final class SteppingSlider: UISlider {
    var step: Float = 0
    var sessionValue: Float = 0 { didSet { follow() } }
    /// The session rounds. So while a finger holds the knob, it would jump from step to step.
    var isHeld = false { didSet { follow() } }

    private func follow() {
        if !isHeld { value = sessionValue }
    }

    override func accessibilityIncrement() { move(by: step) }
    override func accessibilityDecrement() { move(by: -step) }

    private func move(by step: Float) {
        guard isEnabled else { return }
        let before = value
        value += step
        if value != before { sendActions(for: .valueChanged) }
    }
}
#endif
