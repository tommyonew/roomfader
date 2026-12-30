import Foundation
import Testing

@Suite struct BoundaryTests {
    /// The last one has the imports only as examples, in its strings.
    private static let allowed = [
        "Sources/SpeakerBluetooth/", "Tests/SpeakerBluetoothTests/", "Tests/SpeakerProtocolTests/BoundaryTests.swift",
    ]

    @Test func onlyTheBluetoothModuleImportsCoreBluetooth() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var modules: Set<String> = []
        for folder in ["Sources", "Tests", "Apps"] {
            for file in swiftFiles(in: root.appending(path: folder)) {
                let path = file.path().replacing(root.path(), with: "")
                modules.insert(path.split(separator: "/").prefix(2).joined(separator: "/"))
                let isAllowed = Self.allowed.contains { path.hasPrefix($0) }
                #expect(try isAllowed || !importsCoreBluetooth(String(contentsOf: file, encoding: .utf8)), "\(path)")
            }
        }
        #expect(modules.isSuperset(of: ["Sources/SpeakerProtocol", "Sources/SpeakerBluetooth", "Sources/RemoteFeature"]))
        #expect(modules.isSuperset(of: ["Tests/SpeakerProtocolTests", "Tests/SpeakerFeatureTests"]))
    }

    @Test(arguments: [
        ("import CoreBluetooth", true),
        ("import Foundation\n@preconcurrency import CoreBluetooth\n", true),
        ("import class CoreBluetooth.CBUUID", true),
        ("    public  import CoreBluetooth", true),
        ("import Foundation; import CoreBluetooth", true),
        ("@_spi(Private) import CoreBluetooth", true),
        ("import CoreBluetooth // for the ids", true),
        ("// We never import it: CoreBluetooth stays in its module.", false),
        ("import CoreBluetoothMock", false),
    ])
    func findsEveryKindOfImport(source: String, isImport: Bool) {
        #expect(importsCoreBluetooth(source) == isImport)
    }

    private func importsCoreBluetooth(_ source: String) -> Bool {
        source.replacing(#///.*/#, with: "").contains(#/(?:^|\W)import\s+(?:\w+\s+)?CoreBluetooth(?!\w)/#)
    }

    private func swiftFiles(in folder: URL) -> [URL] {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        return (files?.allObjects ?? []).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }
}
