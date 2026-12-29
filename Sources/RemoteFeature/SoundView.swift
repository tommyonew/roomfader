import SpeakerProtocol
import SwiftUI

/// The presets and the five bands.
struct SoundView: View {
    let remote: Remote
    let send: (SpeakerCommand) -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Sound").font(.headline).accessibilityAddTraits(.isHeader)
            presets
            bands
        }
    }

    /// Side by side as long as the names fit.
    private var presets: some View {
        let layout = textSize > .xxLarge ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout { ForEach(Preset.allCases, id: \.self, content: button) }
    }

    private func button(for preset: Preset) -> some View {
        let isMarked = preset == remote.preset
        return Button { send(.setEqualizer(preset.equalizer)) } label: {
            Text(preset.name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isMarked ? Paint.onAccent : Paint.accent)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isMarked ? Paint.accent : Paint.background, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(PictureButton())
        .accessibilityAddTraits(isMarked ? .isSelected : [])
    }

    /// Side by side in columns, or the name above its slider when the text is large.
    private var bands: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 0) {
            ForEach(Band.allCases, id: \.self) { band in
                if textSize.isAccessibilitySize {
                    HStack { Text(band.name); Spacer(); value(of: band) }.accessibilityHidden(true)
                    fader(for: band)
                } else {
                    GridRow {
                        Text(band.name).accessibilityHidden(true)
                        fader(for: band)
                        column(for: band).accessibilityHidden(true)
                    }
                }
            }
        }
        .font(.subheadline)
    }

    private func value(of band: Band) -> some View {
        Text(remote.speaker.equalizer[band].text).foregroundStyle(Paint.quiet).monospacedDigit()
    }

    /// As wide as the longest value, so that the slider beside it keeps its width while it moves.
    private func column(for band: Band) -> some View {
        Text("−10.5 dB").monospacedDigit().hidden().overlay(alignment: .trailing) { value(of: band) }
    }

    private func fader(for band: Band) -> some View {
        let gain = remote.speaker.equalizer[band]
        return Fader(
            name: band.name, spoken: gain.spoken, position: gain.decibels, range: -12...12, middle: 0
        ) { send(.setGain(band, Gain(decibels: $0))) }
    }
}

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
        let position = Binding(get: { self.position }, set: { move($0) })
        Group {
            if #available(iOS 26, macOS 26, *) {
                Slider(value: position, in: range, neutralValue: middle) { Text(name) }
            } else {
                Slider(value: position, in: range) { Text(name) }
            }
        }
        .accessibilityValue(spoken)
        .frame(minHeight: 44)
    }
}
