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
        _ = NSApplication.shared
        view = NSHostingView(rootView: SpeakerWindow(speaker: speaker))
        window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
    }

    /// As with the mouse. AppKit calls the same two functions.
    func drag(_ name: String, to value: Double) throws {
        var views = [view]
        while let next = views.popLast() {
            views += next.subviews
            guard let slider = next as? MouseSlider, slider.accessibilityLabel() == name else { continue }
            slider.hold {
                slider.doubleValue = value
                slider.send()
            }
            return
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
