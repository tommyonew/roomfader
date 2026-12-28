import Foundation
import Testing

@Suite struct BoundaryTests {
    @Test func onlyTheBluetoothModuleImportsCoreBluetooth() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var modules: Set<String> = []
        var importers: Set<String> = []
        for module in try FileManager.default.contentsOfDirectory(at: root.appending(path: "Sources"), includingPropertiesForKeys: nil) {
            for file in try swiftFiles(in: module) {
                modules.insert(module.lastPathComponent)
                if try String(contentsOf: file, encoding: .utf8).contains("import CoreBluetooth") {
                    importers.insert(module.lastPathComponent)
                }
            }
        }
        #expect(modules.count == 7)
        #expect(importers.subtracting(["SpeakerBluetooth"]).isEmpty)
    }

    private func swiftFiles(in folder: URL) throws -> [URL] {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        return (files?.allObjects ?? []).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }
}
