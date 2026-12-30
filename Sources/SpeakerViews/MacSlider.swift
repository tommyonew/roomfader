#if os(macOS)
import AppKit
import SwiftUI

/// This is not the slider of SwiftUI: nothing says in which order that one reports the last value and the end of
/// a drag. So an old, loud value could look like a new one. `mouseDown` returns when the button is up.
struct MacSlider: NSViewRepresentable {
    let fader: Fader

    func makeNSView(context: Context) -> MouseSlider {
        let slider = MouseSlider()
        slider.target = slider
        slider.action = #selector(MouseSlider.send)
        slider.isContinuous = true
        return slider
    }

    func updateNSView(_ slider: MouseSlider, context: Context) {
        slider.show(fader)
        slider.isEnabled = context.environment.isEnabled
        slider.trackFillColor = NSColor(Color(Paint.accent.resolve(in: context.environment)))
    }
}

final class MouseSlider: NSSlider {
    private var fader: Fader?
    private var isHeld = false
    /// What the speaker has while the mouse holds the knob. Nil when somebody else has changed it, or without a drag.
    private var expected: Double?

    func show(_ fader: Fader) {
        self.fader = fader
        minValue = fader.range.lowerBound
        maxValue = fader.range.upperBound
        if #available(macOS 26, *), let middle = fader.middle { neutralValue = middle }
        cell?.setAccessibilityLabel(fader.name)
        cell?.setAccessibilityValueDescription(fader.spoken)
        guard fader.position != expected else { return }
        expected = nil
        doubleValue = fader.position
    }

    override func mouseDown(with event: NSEvent) { hold { super.mouseDown(with: event) } }

    /// The knob stays under the mouse. In the end it goes to the value that the speaker has.
    func hold(_ drag: () -> Void) {
        isHeld = true
        expected = fader?.position
        drag()
        isHeld = false
        if let position = expected ?? fader?.position { doubleValue = position }
        expected = nil
    }

    @objc func send() {
        // Somebody else may have changed the value since the window was drawn.
        if isHeld { window?.contentView?.layoutSubtreeIfNeeded() }
        guard let fader else { return }
        let value = fader.rounded(doubleValue)
        if isHeld {
            guard expected != nil else {
                doubleValue = fader.position
                return
            }
            guard value != expected else { return }
            expected = value
        }
        fader.move(value)
    }

    override class var cellClass: AnyClass? {
        get { SteppingCell.self }
        set {}
    }

    /// One step of the fader, up or down.
    func step(_ direction: Double) -> Bool {
        // Somebody else may have changed the value since the window was drawn.
        window?.contentView?.layoutSubtreeIfNeeded()
        let next = min(max(doubleValue + direction * (fader?.step ?? 0), minValue), maxValue)
        guard isEnabled, next != doubleValue else { return false }
        doubleValue = next
        send()
        return true
    }
}

/// AppKit shows VoiceOver the cell and not the slider. By itself, the cell moves by a share of the range.
private final class SteppingCell: NSSliderCell {
    override func accessibilityPerformIncrement() -> Bool { (controlView as? MouseSlider)?.step(1) ?? false }
    override func accessibilityPerformDecrement() -> Bool { (controlView as? MouseSlider)?.step(-1) ?? false }
}
#endif
