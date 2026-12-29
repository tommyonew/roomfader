import SpeakerProtocol
import SwiftUI

struct RemoteView: View {
    let remote: Remote
    let send: (SpeakerCommand) -> Void
    let disconnect: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Page {
            header
            Group {
                volume.card()
                SoundView(remote: remote, send: send).card()
            }
            .disabled(remote.isLocked)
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
            status
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var status: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return layout {
            HStack {
                if remote.isLocked { ProgressView().controlSize(.small).accessibilityHidden(true) }
                Text(remote.status).fontWeight(remote.isLocked ? .semibold : .regular)
            }
            if !textSize.isAccessibilitySize { Spacer() }
            battery.disabled(remote.isLocked)
        }
        .font(.subheadline)
        .foregroundStyle(Paint.quiet)
    }

    private var battery: some View {
        HStack(spacing: 6) {
            Text(remote.speaker.battery.text)
                .monospacedDigit()
                .accessibilityLabel("Battery")
                .accessibilityValue(remote.speaker.battery.spoken)
            Image(systemName: remote.speaker.battery.symbol).accessibilityHidden(true)
        }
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
