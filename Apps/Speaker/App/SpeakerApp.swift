import SpeakerFeature
import SwiftUI

@main struct SpeakerApp: App {
    @NSApplicationDelegateAdaptor private var delegate: SpeakerDelegate

    var body: some Scene {
        Window("Roomfader Speaker", id: "speaker") { SpeakerWindow(speaker: delegate.speaker) }
            .defaultSize(width: 420, height: 700)
    }
}

/// The speaker belongs to the app and not to the window, because the music has to fade out after the window is gone.
@MainActor final class SpeakerDelegate: NSObject, NSApplicationDelegate {
    let speaker = MacSpeaker(name: Host.current().localizedName ?? "")

    func applicationDidFinishLaunching(_ notification: Notification) { speaker.begin() }

    /// Without its window, nobody could see that the Mac still plays for every phone nearby.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await speaker.end()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
