import SpeakerClient
import SpeakerViews
import SwiftUI

struct SpeakerListView: View {
    let speakers: [NearbySpeaker]
    let problem: String?
    let connect: (NearbySpeaker) -> Void
    let stop: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Page {
            HStack {
                Text("Speakers nearby")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                ProgressView().accessibilityLabel("Searching")
            }
            if let problem { failure(problem) }
            ForEach(speakers) { speaker in
                Button { connect(speaker) } label: { row(speaker) }.buttonStyle(PictureButton())
            }
            Text("Your speaker must be on and close to you.")
                .font(.subheadline)
                .foregroundStyle(Paint.quiet)
                .frame(maxWidth: .infinity, alignment: .leading)
        } buttons: {
            Button("Stop", action: stop).buttonStyle(WideButton())
        }
    }

    /// Large text gets the whole width, so that a name isn't cut into syllables.
    private func row(_ speaker: NearbySpeaker) -> some View {
        let isLarge = textSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            Image(systemName: "hifispeaker").foregroundStyle(Paint.accent)
            Text(speaker.name)
            if !isLarge {
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Paint.quiet)
            }
        }
        .font(.headline)
        .card()
    }

    private func failure(_ reason: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Couldn’t connect").font(.headline)
            Text(reason).font(.subheadline).foregroundStyle(Paint.quiet)
        }
        .card()
    }
}
