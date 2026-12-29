import SpeakerProtocol
import SwiftUI

struct RemoteView: View {
    let remote: Remote
    let send: (SpeakerCommand) -> Void
    let disconnect: () -> Void

    private var dimming: Double { remote.isLocked ? 0.6 : 1 }

    var body: some View {
        Page {
            header
            Group {
                volume.card()
                SoundView(remote: remote, send: send).card()
            }
            .disabled(remote.isLocked)
            .opacity(dimming)
            Spacer(minLength: 0)
            Button("Disconnect", action: disconnect).buttonStyle(WideButton())
        }
        // Without this, only the picture says that the controls are locked now.
        .onChange(of: remote.status) { AccessibilityNotification.Announcement(remote.status).post() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(remote.name)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            HStack {
                if remote.isLocked { ProgressView().controlSize(.small).accessibilityHidden(true) }
                Text(remote.status).fontWeight(remote.isLocked ? .semibold : .regular)
                Spacer()
                battery.opacity(dimming)
            }
            .font(.subheadline)
            .foregroundStyle(Paint.quiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var battery: some View {
        HStack(spacing: 6) {
            Text(remote.speaker.battery.text).monospacedDigit()
            Image(systemName: remote.speaker.battery.symbol)
        }
        .accessibilityElement()
        .accessibilityLabel("Battery")
        .accessibilityValue(remote.speaker.battery.spoken)
    }

    private var volume: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Volume").font(.subheadline).foregroundStyle(Paint.quiet)
                    Text(remote.speaker.volume.text).font(.largeTitle.bold()).monospacedDigit()
                }
                .accessibilityHidden(true)
                Spacer()
                playButton
            }
            Fader(
                name: "Volume", spoken: remote.speaker.volume.spoken,
                position: Double(remote.speaker.volume.percent), range: 0...100
            ) { send(.setVolume(Volume(position: $0))) }
        }
    }

    private var playButton: some View {
        Button { send(remote.playButton.command) } label: {
            Image(systemName: remote.playButton.symbol)
                .font(.system(size: 28))
                .foregroundStyle(Paint.onAccent)
                .frame(width: 72, height: 72)
                .background(Paint.accent, in: .circle)
        }
        .buttonStyle(PictureButton())
        .accessibilityLabel(remote.playButton.label)
        .accessibilityValue(remote.playButton.value)
    }
}
