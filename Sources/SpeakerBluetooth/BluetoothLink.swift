import Foundation
import SpeakerClient

@MainActor final class BluetoothLink: SpeakerLink {
    func open(onEvent: @escaping @MainActor (LinkEvent) -> Void) {}
    func write(_ command: Data) {}
    func close() {}
}
