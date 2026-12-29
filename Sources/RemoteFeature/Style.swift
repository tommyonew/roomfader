import SwiftUI

/// The colours of the app. Each one has a light and a dark version, with enough contrast for text.
struct Paint: ShapeStyle {
    static let accent = Paint(light: 0x0B6B66, dark: 0x6FD6CB)
    static let onAccent = Paint(light: 0xFFFFFF, dark: 0x06201E)
    static let background = Paint(light: 0xF1F5F4, dark: 0x0D1211)
    static let card = Paint(light: 0xFFFFFF, dark: 0x1A2120)
    static let quiet = Paint(light: 0x4C5957, dark: 0xAAB7B5)

    let light: UInt32
    let dark: UInt32

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let hex = environment.colorScheme == .dark ? dark : light
        func part(_ shift: UInt32) -> Float { Float(hex >> shift & 0xFF) / 255 }
        return Color.Resolved(red: part(16), green: part(8), blue: part(0))
    }
}

struct WideButton: ButtonStyle {
    var isMain = false

    func makeBody(configuration: Configuration) -> some View {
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

/// Unlike the plain style, it doesn't dim a locked button once more.
struct PictureButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Fills the screen, and scrolls when the text is too large for it.
struct Page<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(spacing: 16) { content }
                    .padding(20)
                    .frame(maxWidth: .infinity, minHeight: space.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Paint.background)
    }
}

extension View {
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Paint.card, in: .rect(cornerRadius: 24))
    }
}
