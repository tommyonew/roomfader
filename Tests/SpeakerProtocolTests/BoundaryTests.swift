import Foundation
import Testing

@Suite struct BoundaryTests {
    @Test func onlyTheBluetoothModuleImportsCoreBluetooth() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var modules: Set<String> = []
        for folder in ["Sources", "Apps"] {
            for file in swiftFiles(in: root.appending(path: folder)) {
                let path = file.path().replacing(root.path(), with: "")
                modules.insert(path.split(separator: "/").prefix(2).joined(separator: "/"))
                let isAllowed = path.hasPrefix("Sources/SpeakerBluetooth/")
                #expect(try isAllowed || !importsCoreBluetooth(String(contentsOf: file, encoding: .utf8)), "\(path)")
            }
        }
        #expect(modules.isSuperset(of: ["Sources/SpeakerProtocol", "Sources/SpeakerBluetooth", "Sources/RemoteFeature"]))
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
        source.contains(#/^\s*(?:@?\w+\s+)*import\s+(?:\w+\s+)?CoreBluetooth(?!\w)/#.anchorsMatchLineEndings())
    }

    private func swiftFiles(in folder: URL) -> [URL] {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        return (files?.allObjects ?? []).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }
}
