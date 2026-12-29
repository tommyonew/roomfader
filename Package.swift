// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RoomfaderKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "PhoneKit", targets: ["RemoteFeature", "SpeakerBluetooth", "SpeakerSimulator"]),
        .library(name: "SpeakerKit", targets: ["SpeakerHost", "SpeakerAudio", "SpeakerBluetooth"]),
    ],
    targets: [
        .target(name: "SpeakerProtocol"),
        .target(name: "SpeakerHost", dependencies: ["SpeakerProtocol"]),
        .target(name: "SpeakerClient", dependencies: ["SpeakerProtocol"]),
        .target(name: "SpeakerSimulator", dependencies: ["SpeakerClient", "SpeakerHost"]),
        .target(name: "SpeakerAudio", dependencies: ["SpeakerProtocol"]),
        .target(name: "SpeakerBluetooth", dependencies: ["SpeakerClient", "SpeakerHost"]),
        .target(name: "SpeakerViews", dependencies: ["SpeakerProtocol"]),
        .target(name: "RemoteFeature", dependencies: ["SpeakerClient", "SpeakerViews"]),
        .target(
            name: "SpeakerFeature",
            dependencies: ["SpeakerViews", "SpeakerClient", "SpeakerHost", "SpeakerAudio", "SpeakerBluetooth"]
        ),
        .testTarget(name: "SpeakerProtocolTests", dependencies: ["SpeakerProtocol"]),
        .testTarget(name: "SpeakerHostTests", dependencies: ["SpeakerHost"]),
        .testTarget(name: "SpeakerClientTests", dependencies: ["SpeakerClient", "SpeakerSimulator"]),
        .testTarget(name: "SpeakerAudioTests", dependencies: ["SpeakerAudio"]),
        .testTarget(name: "SpeakerBluetoothTests", dependencies: ["SpeakerBluetooth"]),
        .testTarget(name: "SpeakerViewsTests", dependencies: ["SpeakerViews"]),
        .testTarget(name: "RemoteFeatureTests", dependencies: ["RemoteFeature", "SpeakerSimulator"]),
        .testTarget(name: "SpeakerFeatureTests", dependencies: ["SpeakerFeature"]),
    ],
    swiftLanguageModes: [.v6]
)
