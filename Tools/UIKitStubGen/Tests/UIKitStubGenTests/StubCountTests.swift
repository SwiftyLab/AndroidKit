import Foundation
import Testing
@testable import UIKitStubGen

/// The report's count of trapping members, which `make coverage` prints.
struct StubCountTests {
    private func symbol(_ kind: String, _ path: [String], _ declaration: String) -> String {
        let fragments = declaration.split(separator: " ", omittingEmptySubsequences: false)
            .map { "{\"kind\": \"text\", \"spelling\": \"\($0)\"}" }.joined(separator: ", {\"kind\": \"text\", \"spelling\": \" \"}, ")
        return """
        {"kind": {"identifier": "\(kind)"}, "identifier": {"precise": "c:objc(cs)\(path.joined(separator: "."))"},
         "pathComponents": [\(path.map { "\"\($0)\"" }.joined(separator: ", "))], "declarationFragments": [\(fragments)], "accessLevel": "open"}
        """
    }

    /// A bar redeclares the `tintColor` its superclass implements by hand: the generator leaves the override
    /// out, so it doesn't trap and mustn't be counted as if it did.
    @Test func inheritedImplementationsArentCountedAsStubs() throws {
        let json = """
        {"symbols": [
         \(symbol("swift.class", ["UIBase"], "class UIBase")), \(symbol("swift.property", ["UIBase", "tint"], "var tint: Int { get set }")),
         \(symbol("swift.class", ["UIBar"], "class UIBar")), \(symbol("swift.property", ["UIBar", "tint"], "var tint: Int { get set }")),
         \(symbol("swift.method", ["UIBar", "shine()"], "func shine()"))],
         "relationships": [
          {"kind": "inheritsFrom", "source": "c:objc(cs)UIBar", "target": "c:objc(cs)UIBase"},
          {"kind": "memberOf", "source": "c:objc(cs)UIBase.tint", "target": "c:objc(cs)UIBase"},
          {"kind": "memberOf", "source": "c:objc(cs)UIBar.tint", "target": "c:objc(cs)UIBar"},
          {"kind": "memberOf", "source": "c:objc(cs)UIBar.shine()", "target": "c:objc(cs)UIBar"}]}
        """
        let graph = try JSONDecoder().decode(SymbolGraph.self, from: Data(json.utf8))
        let config = Config()
        let model = ModelBuilder.build(graphs: [graph], config: config)
        var implemented = Implemented()
        let file = URL(fileURLWithPath: "/dev/null")
        implemented.types["UIBase"] = .init(file: file, isClass: true, memberTitles: ["tint"])
        implemented.types["UIBar"] = .init(file: file, isClass: true)
        var emitter = Emitter(model: model, resolver: Resolver(model: model, androidGraphs: [], config: config), config: config,
                              implemented: implemented, values: ConstantValues(), androidNSObjectMembers: [])
        _ = emitter.uikitFiles()
        let stubs = try #require(emitter.stubRegions["UIBar"])
        #expect(stubs.contains("UIBar.shine()"))
        #expect(!stubs.contains("tint"))
        #expect(emitter.stats.stubs == 1)
    }
}
