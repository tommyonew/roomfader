import SpeakerViews
import SwiftUI

/// The window of the Mac app. It keeps no value of its own, so a change of a phone appears here too.
public struct SpeakerWindow: View {
    private let speaker: MacSpeaker
    @Environment(\.openURL) private var openURL

    public init(speaker: MacSpeaker) { self.speaker = speaker }

    public var body: some View {
        let problems = speaker.problems.map(Advice.init)
        Page {
            header
            ForEach(problems, id: \.title) { AdviceView(advice: $0, perform: perform) }
            VolumeView(speaker: speaker.state, send: speaker.apply).card()
            SoundView(speaker: speaker.state, send: speaker.apply).card()
        } buttons: {
            Button("Charge", action: speaker.charge)
                .buttonStyle(WideButton())
                .disabled(!speaker.canBeCharged)
                .accessibilityValue(speaker.state.battery.spoken)
        }
        .frame(minWidth: 360, minHeight: 320)
        // Without this, only the picture says that something is wrong now.
        .onChange(of: problems.map(\.title)) { _, titles in
            titles.forEach { AccessibilityNotification.Announcement($0).post() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(speaker.name).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            HStack {
                Text(speaker.phones)
                Spacer()
                BatteryView(battery: speaker.state.battery)
            }
            .font(.subheadline)
            .foregroundStyle(Paint.quiet)
        }
    }

    private func perform(_ action: Advice.Action) {
        switch action {
        case .tryAgain: speaker.tryAgain()
        case .openSettings:
            let page = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Bluetooth"
            URL(string: page).map { openURL($0) }
        }
    }
}

private struct AdviceView: View {
    let advice: Advice
    let perform: (Advice.Action) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(advice.title).font(.headline)
            Text(advice.text).font(.subheadline).foregroundStyle(Paint.quiet)
            if let code = advice.code {
                Text(code).font(.caption).foregroundStyle(Paint.quiet).textSelection(.enabled)
            }
            if let action = advice.action {
                Button(action.rawValue) { perform(action) }.buttonStyle(WideButton(isMain: true)).padding(.top, 6)
            }
        }
        .card()
    }
}
