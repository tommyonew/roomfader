import SpeakerProtocol
import SwiftUI

/// The volume, with play and pause beside it.
package struct VolumeView: View {
    private let speaker: SpeakerState
    private let send: (SpeakerCommand) -> Void

    package init(speaker: SpeakerState, send: @escaping (SpeakerCommand) -> Void) {
        self.speaker = speaker
        self.send = send
    }

    package var body: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Volume").font(.subheadline).foregroundStyle(Paint.quiet)
                    Text(speaker.volume.text).font(.largeTitle.bold()).monospacedDigit()
                }
                .accessibilityHidden(true)
                Spacer()
                playButton
            }
            Fader(
                name: "Volume", spoken: speaker.volume.spoken,
                position: Double(speaker.volume.percent), range: 0...100, step: 5
            ) {
                let volume = Volume(position: $0)
                send(.setVolume(volume))
                return Double(volume.percent)
            }
        }
    }

    private var playButton: some View {
        Button { send(speaker.playButton.command) } label: {
            Image(systemName: speaker.playButton.symbol)
                .font(.system(size: 28))
                .foregroundStyle(Paint.onAccent)
                .frame(width: 72, height: 72)
                .background(Paint.accent, in: .circle)
                // The press ends with an animation, and the picture would fly to its new place in it.
                .transaction { $0.animation = nil }
        }
        .buttonStyle(PictureButton())
        .accessibilityLabel(speaker.playButton.label)
        .accessibilityValue(speaker.playButton.value)
    }
}

package struct PlayButton: Equatable {
    let label: String
    /// What the speaker does now. The label says what the button will do.
    let value: String
    let symbol: String
    let command: SpeakerCommand
}

package extension SpeakerState {
    var playButton: PlayButton {
        isPlaying
            ? PlayButton(label: "Pause", value: "Playing", symbol: "pause.fill", command: .setPlaying(false))
            : PlayButton(label: "Play", value: "Paused", symbol: "play.fill", command: .setPlaying(true))
    }
}
