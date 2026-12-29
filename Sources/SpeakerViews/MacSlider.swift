#if os(macOS)
import AppKit

final class MouseSlider: NSSlider {
    func show(_ fader: Fader) {}
    func hold(_ drag: () -> Void) { drag() }
    @objc func send() {}
}
#endif
