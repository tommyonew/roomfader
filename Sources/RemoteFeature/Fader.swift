import SwiftUI

/// A slider that shows only what it is given, and passes on each new position.
struct Fader: View {
    let name: String
    let spoken: String
    let position: Double
    let range: ClosedRange<Double>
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
/// The slider of SwiftUI is 31 points high, and it takes no touches beside that. This one fills its frame.
private struct TallSlider: UIViewRepresentable {
    let fader: Fader

    @MainActor final class Coordinator {
        var move: (Double) -> Void = { _ in }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UISlider {
        let slider = UISlider()
        slider.minimumValue = Float(fader.range.lowerBound)
        slider.maximumValue = Float(fader.range.upperBound)
        if #available(iOS 26, *), let middle = fader.middle {
            slider.trackConfiguration = .init(
                allowsTickValuesOnly: false, neutralValue: Float(middle),
                enabledRange: slider.minimumValue...slider.maximumValue, ticks: []
            )
        }
        let coordinator = context.coordinator
        slider.addAction(UIAction { action in
            (action.sender as? UISlider).map { coordinator.move(Double($0.value)) }
        }, for: .valueChanged)
        return slider
    }

    func updateUIView(_ slider: UISlider, context: Context) {
        context.coordinator.move = fader.move
        slider.value = Float(fader.position)
        slider.isEnabled = context.environment.isEnabled
        slider.minimumTrackTintColor = UIColor(Color(Paint.accent.resolve(in: context.environment)))
        slider.accessibilityLabel = fader.name
        slider.accessibilityValue = fader.spoken
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISlider, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 200, height: proposal.height ?? 44)
    }
}
#endif
