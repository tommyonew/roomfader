import SpeakerViews
import SwiftUI

struct MessageView: View {
    let message: Message
    let perform: (Action) -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var symbolSize = 52

    var body: some View {
        Page(isCentered: true) {
            Image(systemName: message.symbol)
                .font(.system(size: min(symbolSize, 80), weight: .light))
                .foregroundStyle(Paint.accent)
                .symbolEffect(.pulse, isActive: message.isBusy)
                .padding(.bottom, 12)
                .accessibilityHidden(true)
            Text(message.title)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text(message.text)
                .foregroundStyle(Paint.quiet)
        } buttons: {
            ForEach(message.actions, id: \.self) { action in
                Button(action.rawValue) { perform(action) }
                    .buttonStyle(WideButton(isMain: action.isMain))
            }
        }
        .multilineTextAlignment(.center)
    }
}
