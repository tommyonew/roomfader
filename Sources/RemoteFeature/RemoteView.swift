import SpeakerProtocol
import SpeakerViews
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
                VolumeView(speaker: remote.speaker, send: send).card()
                SoundView(speaker: remote.speaker, send: send).card()
            }
            .disabled(remote.isLocked)
        } buttons: {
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
            BatteryView(battery: remote.speaker.battery).disabled(remote.isLocked)
        }
        .font(.subheadline)
        .foregroundStyle(Paint.quiet)
    }
}
