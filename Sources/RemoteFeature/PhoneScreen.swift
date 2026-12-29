import SpeakerClient
import SwiftUI

/// The whole app: one screen for each state of the session.
public struct PhoneScreen: View {
    private let session: SpeakerSession

    public init(session: SpeakerSession) {
        self.session = session
    }

    public var body: some View {
        Color.clear
    }
}
