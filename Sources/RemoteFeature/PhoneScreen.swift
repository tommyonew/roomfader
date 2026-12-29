import SpeakerClient
import SpeakerViews
import SwiftUI

/// The whole app: one screen for each state of the session. It keeps no value of its own.
public struct PhoneScreen: View {
    private let session: SpeakerSession
    @Environment(\.openURL) private var openURL

    public init(session: SpeakerSession) {
        self.session = session
    }

    public var body: some View {
        let screen = Screen(session.state)
        // Without a fade: the buttons of a screen that fades in take no touches yet, and a quick tap gets lost.
        Group {
            switch screen {
            case .message(let message):
                MessageView(message: message, perform: perform).id(screen.id)
            case .list(let speakers, let problem):
                SpeakerListView(
                    speakers: speakers, problem: problem, connect: session.connect, stop: session.stopSearch
                )
            case .remote(let remote):
                RemoteView(remote: remote, send: session.send, disconnect: session.disconnect)
            }
        }
        .tint(Paint.accent)
        // Otherwise VoiceOver stays silent when a screen replaces another by itself, as after a failed connection.
        .onChange(of: screen.id) { AccessibilityNotification.ScreenChanged().post() }
    }

    private func perform(_ action: Action) {
        switch action {
        case .findSpeakers, .chooseAnother: session.startSearch()
        case .tryAgain: session.tryAgain()
        case .cancel, .back: session.disconnect()
        case .openSettings: openSettings()
        }
    }

    private func openSettings() {
        #if os(iOS)
        URL(string: UIApplication.openSettingsURLString).map { openURL($0) }
        #endif
    }
}
