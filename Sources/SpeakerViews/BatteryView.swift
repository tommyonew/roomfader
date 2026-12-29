import SpeakerProtocol
import SwiftUI

package struct BatteryView: View {
    private let battery: Battery

    package init(battery: Battery) { self.battery = battery }

    package var body: some View {
        HStack(spacing: 6) {
            Text(battery.text).monospacedDigit()
            Image(systemName: battery.symbol)
        }
        .accessibilityElement()
        .accessibilityLabel("Battery")
        .accessibilityValue(battery.spoken)
        .accessibilityAddTraits(.isStaticText)
    }
}
