import SwiftUI

/// The colours of both apps. Each one has a light and a dark version, with enough contrast for text.
package struct Paint: ShapeStyle {
    package static let accent = Paint(light: 0x0B6B66, dark: 0x6FD6CB, isDimmable: true)
    package static let ink = Paint(light: 0x0A1413, dark: 0xF2F7F6, isDimmable: true)
    package static let quiet = Paint(light: 0x4C5957, dark: 0xAAB7B5, isDimmable: true)
    package static let onAccent = Paint(light: 0xFFFFFF, dark: 0x06201E)
    package static let background = Paint(light: 0xF1F5F4, dark: 0x0D1211)
    package static let card = Paint(light: 0xFFFFFF, dark: 0x1A2120)
    private static let dimmed = Paint(light: 0x616C6A, dark: 0x8D9997)

    let light: UInt32
    let dark: UInt32
    var isDimmable = false

    /// What is locked loses its colour. Less opacity would make its values hard to read.
    package func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let paint = isDimmable && !environment.isEnabled ? Self.dimmed : self
        let hex = environment.colorScheme == .dark ? paint.dark : paint.light
        func part(_ shift: UInt32) -> Float { Float(hex >> shift & 0xFF) / 255 }
        return Color.Resolved(red: part(16), green: part(8), blue: part(0))
    }
}

package struct WideButton: ButtonStyle {
    let isMain: Bool

    package init(isMain: Bool = false) { self.isMain = isMain }

    package func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(isMain ? Paint.onAccent : Paint.accent)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(isMain ? Paint.accent : Paint.card, in: .rect(cornerRadius: 18))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Unlike the plain style, it leaves the colours of a locked button to `Paint`.
package struct PictureButton: ButtonStyle {
    package init() {}

    package func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Fills the screen with the buttons at its end, and scrolls when the text is too large for that.
package struct Page<Content: View, Buttons: View>: View {
    private let isCentered: Bool
    private let content: Content
    private let buttons: Buttons

    package init(
        isCentered: Bool = false, @ViewBuilder content: () -> Content, @ViewBuilder buttons: () -> Buttons
    ) {
        self.isCentered = isCentered
        self.content = content()
        self.buttons = buttons()
    }

    package var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(spacing: 16) {
                    if isCentered { Spacer(minLength: 0) }
                    inFullHeight(content)
                    Spacer(minLength: 0)
                    inFullHeight(buttons)
                }
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: space.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(Paint.ink)
        .background(Paint.background)
    }

    /// Otherwise the stack offers each part only a share of the screen, and large text is cut off.
    private func inFullHeight(_ part: some View) -> some View {
        VStack(spacing: 16) { part }.fixedSize(horizontal: false, vertical: true)
    }
}

package extension View {
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Paint.card, in: .rect(cornerRadius: 24))
    }
}
