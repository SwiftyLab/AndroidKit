import Foundation
import Testing
@testable import UIKitStubGen

/// A placeholder for a type its module declares by hand would be a second declaration of it.
struct PlaceholderTests {
    private func module(_ files: [String: String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PlaceholderTests-\(UUID().uuidString)")
        for (path, text) in files {
            let url = root.appendingPathComponent("Sources/Shims/\(path)")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        return root
    }

    @Test func findsTopLevelHandWrittenTypes() throws {
        let root = try module([
            "Gauge.swift": "/// A gauge.\npublic struct Gauge: Hashable, Sendable {\n    struct Nested {}\n}\n",
            "Dial.swift": "@preconcurrency @MainActor open class Dial: NSObject {}\npublic typealias Knob = Int\n",
            "Generated/Placeholders.swift": "public struct Meter: Hashable, Sendable {}\n",
        ])
        defer { try? FileManager.default.removeItem(at: root) }
        let names = try Placeholders.handWrittenTypeNames(in: root.appendingPathComponent("Sources/Shims"))
        #expect(names == ["Gauge", "Dial", "Knob"])
    }

    @Test func refusesAPlaceholderForAHandWrittenType() throws {
        let root = try module(["Gauge.swift": "public struct Gauge: Hashable, Sendable {}\n"])
        defer { try? FileManager.default.removeItem(at: root) }
        var config = Config()
        config.placeholders = [.init(name: "Gauge", kind: .struct, module: "Shims")]
        #expect(throws: Placeholders.Clash.self) { try Placeholders.checkForClashes(config: config, root: root) }
        config.placeholders[0].handWritten = true
        try Placeholders.checkForClashes(config: config, root: root)
    }

    @Test func theCommittedConfigHasNoClashes() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../..").standardized
        let shims = try Placeholders.handWrittenTypeNames(in: root.appendingPathComponent("Sources/UIKitFoundationShims"))
        #expect(shims.contains("LocalizedStringResource"))
        try Placeholders.checkForClashes(config: Config(), root: root)
    }
}
