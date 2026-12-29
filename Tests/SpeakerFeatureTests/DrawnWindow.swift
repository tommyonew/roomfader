import AppKit
import SwiftUI
import Testing
@testable import SpeakerFeature
@testable import SpeakerViews

/// The content of the window, laid out but never on the screen. No app runs here.
@MainActor final class DrawnWindow {
    private let window: NSWindow
    private let view: NSView

    init(_ speaker: MacSpeaker, size: CGSize = CGSize(width: 420, height: 700), isDark: Bool = false) {
        // AppKit wants its object before the first window. Nobody runs it.
        // SwiftUI describes its controls only after an app like VoiceOver has announced itself with this.
        NSApplication.shared.perform(
            NSSelectorFromString("accessibilitySetValue:forAttribute:"),
            with: true as NSNumber, with: "AXEnhancedUserInterface" as NSString
        )
        view = NSHostingView(rootView: SpeakerWindow(speaker: speaker))
        window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
    }

    /// Down on the knob, to each value and up. `change` runs while the button is down, before the last value.
    func drag(_ name: String, to values: [Double], beforeTheLast change: @escaping () -> Void = {}) throws {
        let slider = try slider(name)
        slider.cell = HeldCell(slider, values: values, beforeTheLast: change)
        let middle = slider.convert(CGPoint(x: slider.bounds.midX, y: slider.bounds.midY), to: nil)
        slider.mouseDown(with: try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: middle, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )))
        view.layoutSubtreeIfNeeded()
    }

    /// As AppKit does it for a key: the knob has moved, and the slider calls its action.
    func move(_ name: String, to value: Double) throws {
        let slider = try slider(name)
        slider.doubleValue = value
        slider.sendAction(slider.action, to: slider.target)
        view.layoutSubtreeIfNeeded()
    }

    /// As VoiceOver does it.
    func press(_ name: String) throws {
        let button = try #require(elements.first { $0.accessibilityRole?() == .button && Self.name(of: $0) == name })
        #expect(button.accessibilityPerformPress?() == true, "\(name)")
        view.layoutSubtreeIfNeeded()
    }

    /// What VoiceOver finds, in its order.
    var names: [String] { elements.compactMap(Self.name) }
    var selected: [String] { elements.filter { $0.isAccessibilitySelected?() == true }.compactMap(Self.name) }

    /// The name and the value of each slider. For the value, VoiceOver prefers the description.
    var sliders: [String] {
        elements.filter { $0.accessibilityRole?() == .slider }.map { slider in
            let value = slider.accessibilityValueDescription?() ?? nil
            return "\(Self.name(of: slider) ?? "no name"), \(value ?? "no value")"
        }
    }

    /// One swipe of VoiceOver.
    func step(_ name: String, isUp: Bool) throws {
        let slider = try #require(elements.first { $0.accessibilityRole?() == .slider && Self.name(of: $0) == name })
        let isDone = isUp ? slider.accessibilityPerformIncrement?() : slider.accessibilityPerformDecrement?()
        #expect(isDone == true, "\(name)")
        view.layoutSubtreeIfNeeded()
    }

    /// The elements of SwiftUI answer the questions of `NSAccessibilityProtocol`, but don’t say that they are one.
    private var elements: [AnyObject] {
        func below(_ element: AnyObject) -> [AnyObject] {
            let children = (element.accessibilityChildren?() ?? nil) ?? []
            return [element] + children.flatMap { below($0 as AnyObject) }
        }
        return below(view)
    }

    /// A text has no label, only a value.
    private static func name(of element: AnyObject) -> String? {
        if let label = element.accessibilityLabel?() ?? nil, !label.isEmpty { return label }
        let value = #selector(NSAccessibilityElement.accessibilityValue)
        guard element.responds(to: value) else { return nil }
        return element.perform(value)?.takeUnretainedValue() as? String
    }

    private func slider(_ name: String) throws -> MouseSlider {
        var views = [view]
        while let next = views.popLast() {
            if let slider = next as? MouseSlider, slider.cell?.accessibilityLabel() == name { return slider }
            views += next.subviews
        }
        throw NoSlider(name: name)
    }

    func png() throws -> Data {
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        return try #require(picture.representation(using: .png, properties: [:]))
    }

    private struct NoSlider: Error { let name: String }
}

/// AppKit gives the mouse to the cell of a slider, and `mouseDown` returns when the button is up. In a window that
/// nobody sees, AppKit ends a drag at once. So this cell moves the knob, and calls the action as AppKit does.
private final class HeldCell: NSSliderCell {
    private let values: [Double]
    private let change: () -> Void

    init(_ slider: NSSlider, values: [Double], beforeTheLast change: @escaping () -> Void) {
        self.values = values
        self.change = change
        super.init()
        minValue = slider.minValue
        maxValue = slider.maxValue
        doubleValue = slider.doubleValue
        isContinuous = slider.isContinuous
        target = slider.target
        action = slider.action
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError("not from a file") }

    override func trackMouse(
        with event: NSEvent, in frame: NSRect, of view: NSView, untilMouseUp: Bool
    ) -> Bool {
        for (index, value) in values.enumerated() {
            let isLast = index == values.count - 1
            if isLast { change() }
            doubleValue = value
            if isContinuous || isLast { (view as? NSControl)?.sendAction(action, to: target) }
        }
        return true
    }
}
