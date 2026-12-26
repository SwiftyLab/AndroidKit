import Foundation
import Testing
@testable import UIKitStubGen

/// Stubs for framework modules other than UIKit: what's generated, what's skipped, and the unavailable list.
struct FrameworkStubTests {
    // MARK: - Helpers

    /// A symbol whose declaration is split into words; capitalized words are type references.
    private func symbol(_ kind: String, _ path: [String], _ declaration: String, extra: String = "") -> String {
        var fragments: [String] = []
        var word = ""
        func flush() {
            guard !word.isEmpty else { return }
            let kind = word.first!.isUppercase ? "typeIdentifier" : "text"
            fragments.append("{\"kind\": \"\(kind)\", \"spelling\": \(jsonString(word))}")
            word = ""
        }
        for c in declaration {
            if c.isLetter || c.isNumber || c == "_" { word.append(c); continue }
            flush()
            fragments.append("{\"kind\": \"text\", \"spelling\": \(jsonString(String(c)))}")
        }
        flush()
        return """
        {"kind": {"identifier": "\(kind)"}, "identifier": {"precise": "s:\(path.joined(separator: "."))"},
         "pathComponents": [\(path.map { "\"\($0)\"" }.joined(separator: ", "))], "declarationFragments": [\(fragments.joined(separator: ", "))],
         "accessLevel": "public"\(extra)}
        """
    }

    private func jsonString(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private func memberOf(_ member: [String], _ type: [String]) -> String {
        "{\"kind\": \"memberOf\", \"source\": \"s:\(member.joined(separator: "."))\", \"target\": \"s:\(type.joined(separator: "."))\"}"
    }

    /// Generates module `Kit` from `symbols` against hand-written `source`, returning all files joined.
    private func generate(symbols: [String], relationships: [String], source: String,
                          unavailable: String = "") throws -> (text: String, report: FrameworkReport) {
        let json = "{\"metadata\": {}, \"module\": {\"name\": \"Kit\"}, \"symbols\": [\(symbols.joined(separator: ", "))], \"relationships\": [\(relationships.joined(separator: ", "))]}"
        let graph = try JSONDecoder().decode(SymbolGraph.self, from: Data(json.utf8))
        let config = Config()
        let model = ModelBuilder.build(graphs: [graph], config: config, owns: { _ in true }, uikit: false)
        var index = SourceIndex()
        try index.scan(module: "Kit", source: source)
        let package = PackageGraph(targets: [.init(name: "Kit", path: "Sources/Kit", dependencies: [], productDependencies: [],
                                                   isSwift6: false, type: "regular")], productTargets: ["Kit"])
        // The standard library types the declarations name, as the Android graphs would list them.
        let android: Set<String> = ["Int", "Double", "String", "Bool", "Hashable", "Equatable"]
        let world = FrameworkWorld(config: config, package: package, index: index, androidPaths: android, androidTypeNames: android,
                                   androidClasses: [], androidNSObjectMembers: [], apiModules: ["Kit"])
        var emitter = FrameworkEmitter(module: "Kit", iosModules: ["Kit"], model: model, world: world, values: ConstantValues(),
                                       unavailable: UnavailableList(text: unavailable), trapName: "_unimplemented")
        emitter.classify()
        let files = emitter.files()
        return (files.keys.sorted().map { files[$0]! }.joined(separator: "\n"), emitter.report)
    }

    // MARK: - Unavailable lists

    @Test func unavailableListMatchesTypesAndTheirMembers() {
        let list = UnavailableList(text: """
        # comment
        Widget\tneeds a desktop window server
        Gadget/blink()\tno blinking hardware

        """)
        #expect(list.reason(for: ["Widget"]) == "needs a desktop window server")
        #expect(list.reason(for: ["Widget", "spin()"]) == "needs a desktop window server")
        #expect(list.ownReason(for: ["Widget", "spin()"]) == nil)
        #expect(list.reason(for: ["Gadget", "blink()"]) == "no blinking hardware")
        #expect(list.reason(for: ["Gadget"]) == nil)
        #expect(UnavailableList.attribute("no blinking hardware")
            == "@available(Android, unavailable, message: \"Not available on Android: no blinking hardware\")")
    }

    // MARK: - Package graph

    @Test func dependenciesComeFirst() {
        let package = PackageGraph(targets: [
            .init(name: "Top", path: "Sources/Top", dependencies: ["Middle"], productDependencies: [], isSwift6: false, type: "regular"),
            .init(name: "Middle", path: "Sources/Middle", dependencies: ["Base"], productDependencies: [], isSwift6: false, type: "regular"),
            .init(name: "Base", path: "Sources/Base", dependencies: [], productDependencies: [], isSwift6: false, type: "regular"),
        ])
        #expect(package.closure(of: "Top") == ["Top", "Middle", "Base"])
        #expect(package.topologicalOrder(["Top", "Base", "Middle"]) == ["Base", "Middle", "Top"])
        #expect(package.wouldCycle("Base", dependingOn: "Top"))
    }

    // MARK: - Source index

    @Test func indexRecordsGenericsStorageAndWrappers() throws {
        var index = SourceIndex()
        try index.scan(module: "Kit", source: """
        public protocol Shape { associatedtype Path: Equatable = Int }
        public struct Box<Content: Shape, Label> where Label: Hashable {
            public var width: Double
            public var area: Double { width * width }
            public static var zero = 0
        }
        @propertyWrapper public struct Remembered<Value> { public var wrappedValue: Value }
        """)
        let box = try #require(index.types["Box"]?.first)
        #expect(box.genericParameters == ["Content", "Label"])
        #expect(box.genericConstraints["Content"] == ["Shape"])
        #expect(box.genericConstraints["Label"] == ["Hashable"])
        #expect(box.storedProperties == ["width"])
        #expect(index.propertyWrappers == ["Remembered"])
        #expect(index.protocols["Shape"]?.associatedTypes["Path"] == true)
        #expect(index.protocols["Shape"]?.associatedTypeConstraints["Path"] == ["Equatable"])
    }

    // MARK: - Declaration parsing

    @Test func genericUsesAndResultTypes() {
        let uses = FrameworkEmitter.genericUses("func make() -> Pair<Int, Box<String>>")
        #expect(uses.map(\.name) == ["Pair", "Box"])
        #expect(uses.first?.args == ["Int", "Box<String>"])
        let text = "func load(_ handler: (Int) -> Void) async throws -> some View"
        #expect(FrameworkEmitter.resultArrow(text).map { String(text[$0...]) } == "some View")
        #expect(FrameworkEmitter.resultArrow("var count: Int") == nil)
    }

    // MARK: - Generation

    @Test func generatesMissingTypesAndExtendsHandWrittenOnes() throws {
        let (text, report) = try generate(symbols: [
            symbol("swift.struct", ["Widget"], "struct Widget"),
            symbol("swift.method", ["Widget", "spin()"], "func spin()"),
            symbol("swift.property", ["Widget", "speed"], "var speed: Double { get set }"),
            symbol("swift.struct", ["Gadget"], "struct Gadget"),
            symbol("swift.property", ["Gadget", "size"], "var size: Int { get }"),
            symbol("swift.method", ["Gadget", "shake()"], "func shake()"),
            symbol("swift.enum", ["Mode"], "enum Mode"),
            symbol("swift.enum.case", ["Mode", "fast"], "case fast"),
            symbol("swift.enum.case", ["Mode", "slow"], "case slow"),
        ], relationships: [
            memberOf(["Widget", "spin()"], ["Widget"]), memberOf(["Widget", "speed"], ["Widget"]),
            memberOf(["Gadget", "size"], ["Gadget"]), memberOf(["Gadget", "shake()"], ["Gadget"]),
            memberOf(["Mode", "fast"], ["Mode"]), memberOf(["Mode", "slow"], ["Mode"]),
        ], source: """
        public struct Gadget { public var size: Int { 1 } }
        public enum Mode { case fast }
        """)
        #expect(text.contains("public struct Widget"))
        #expect(text.contains("public func spin() { _unimplemented(\"Widget.spin()\") }"))
        #expect(text.contains("public var speed: Double { get { _unimplemented(\"Widget.speed\") } set { _unimplemented(\"Widget.speed\") } }"))
        // Hand-written members aren't redeclared; missing ones go in an extension.
        #expect(text.contains("extension Gadget {"))
        #expect(text.contains("public func shake() { _unimplemented(\"Gadget.shake()\") }"))
        #expect(!text.contains("var size"))
        // A case can't be added to an existing enum: it becomes a static member of the same spelling.
        #expect(text.contains("public static var slow: Self { _unimplemented(\"Mode.slow\") }"))
        #expect(report.handWritten >= 2)
    }

    @Test func listedSymbolsAreMarkedUnavailable() throws {
        let (text, report) = try generate(symbols: [
            symbol("swift.struct", ["Widget"], "struct Widget"),
            symbol("swift.method", ["Widget", "blink()"], "func blink()"),
            symbol("swift.method", ["Widget", "spin()"], "func spin()"),
        ], relationships: [
            memberOf(["Widget", "blink()"], ["Widget"]), memberOf(["Widget", "spin()"], ["Widget"]),
        ], source: "", unavailable: "Widget/blink()\tno blinking hardware\n")
        #expect(text.contains("@available(Android, unavailable, message: \"Not available on Android: no blinking hardware\")\n    public func blink()"))
        #expect(!text.contains("unavailable, message: \"Not available on Android: no blinking hardware\")\n    public func spin()"))
        #expect(report.unavailable == 1)
    }

    @Test func skipsOpaqueResultsNeverCantProvide() throws {
        let (text, report) = try generate(symbols: [
            symbol("swift.protocol", ["Shape"], "protocol Shape"),
            symbol("swift.struct", ["Canvas"], "struct Canvas"),
            symbol("swift.method", ["Canvas", "outline()"], "func outline() -> some Shape"),
            symbol("swift.method", ["Canvas", "tag()"], "func tag() -> some Hashable"),
        ], relationships: [
            memberOf(["Canvas", "outline()"], ["Canvas"]), memberOf(["Canvas", "tag()"], ["Canvas"]),
        ], source: "")
        #expect(!text.contains("func outline()"))
        #expect(text.contains("func tag() -> some Hashable"))
        #expect(report.skipped.contains { $0.path == "Canvas.outline()" })
    }

    @Test func skipsProjectedValuesAndStripsWrappers() throws {
        let (text, _) = try generate(symbols: [
            symbol("swift.struct", ["Settings"], "struct Settings"),
            symbol("swift.property", ["Settings", "volume"], "@Remembered var volume: Int { get }"),
            symbol("swift.property", ["Settings", "$volume"], "var $volume: Int { get }"),
        ], relationships: [
            memberOf(["Settings", "volume"], ["Settings"]), memberOf(["Settings", "$volume"], ["Settings"]),
        ], source: "@propertyWrapper public struct Remembered<Value> { public var wrappedValue: Value }")
        #expect(text.contains("public var volume: Int { _unimplemented(\"Settings.volume\") }"))
        #expect(!text.contains("@Remembered"))
        #expect(!text.contains("$volume"))
    }

    @Test func leavesOutOverloadsAHandWrittenInitializerCovers() throws {
        let (text, report) = try generate(symbols: [
            symbol("swift.struct", ["Gadget"], "struct Gadget"),
            symbol("swift.init", ["Gadget", "init(title:)"], "init(title: String)"),
            symbol("swift.init", ["Gadget", "init(count:)"], "init(count: Int)"),
        ], relationships: [
            memberOf(["Gadget", "init(title:)"], ["Gadget"]), memberOf(["Gadget", "init(count:)"], ["Gadget"]),
        ], source: "public struct Gadget { public init(title: String, subtitle: String? = nil) {} }")
        #expect(!text.contains("init(title: String)"))
        #expect(text.contains("public init(count: Int) { _unimplemented(\"Gadget.init(count:)\") }"))
        #expect(report.skipped.contains { $0.path == "Gadget.init(title:)" })
    }

    @Test func protocolRequirementsGetTrappingDefaults() throws {
        let (text, _) = try generate(symbols: [
            symbol("swift.protocol", ["Effect"], "protocol Effect"),
            symbol("swift.property", ["Effect", "strength"], "var strength: Double { get }"),
            symbol("swift.associatedtype", ["Effect", "Body"], "associatedtype Body"),
            symbol("swift.property", ["Effect", "body"], "var body: Self.Body { get }"),
        ], relationships: [
            memberOf(["Effect", "strength"], ["Effect"]), memberOf(["Effect", "Body"], ["Effect"]), memberOf(["Effect", "body"], ["Effect"]),
            "{\"kind\": \"requirementOf\", \"source\": \"s:Effect.strength\", \"target\": \"s:Effect\"}",
            "{\"kind\": \"requirementOf\", \"source\": \"s:Effect.Body\", \"target\": \"s:Effect\"}",
            "{\"kind\": \"requirementOf\", \"source\": \"s:Effect.body\", \"target\": \"s:Effect\"}",
        ], source: "")
        #expect(text.contains("    var strength: Double { get }"))
        #expect(text.contains("extension Effect {\n    public var strength: Double { _unimplemented(\"Effect.strength\") }"))
        // A default for a requirement naming an associated type would compete in its inference.
        #expect(!text.contains("public var body"))
    }

    @Test func anUnavailableNestedTypeDoesntTaintItsNamesakes() throws {
        let generics = ", \"swiftGenerics\": {\"parameters\": [{\"name\": \"ResultType\"}]}"
        let (text, _) = try generate(symbols: [
            symbol("swift.struct", ["Sync"], "struct Sync"),
            symbol("swift.enum", ["Sync", "ResultType"], "enum ResultType"),
            symbol("swift.struct", ["Box"], "struct Box<ResultType>", extra: generics),
            symbol("swift.method", ["Box", "first()"], "func first() -> ResultType", extra: generics),
            symbol("swift.method", ["Box", "sync()"], "func sync() -> Sync.ResultType"),
        ], relationships: [
            memberOf(["Sync", "ResultType"], ["Sync"]), memberOf(["Box", "first()"], ["Box"]), memberOf(["Box", "sync()"], ["Box"]),
        ], source: "", unavailable: "Sync/ResultType\tneeds a cloud service\n")
        #expect(text.contains("    public func first() -> ResultType { _unimplemented(\"Box.first()\") }"))
        #expect(text.contains("needs a cloud service\")\n    public func sync() -> Sync.ResultType"))
    }

    @Test func aConstrainedExtensionNamingAnUnavailableTypeIsUnavailable() throws {
        let generics = ", \"swiftGenerics\": {\"parameters\": [{\"name\": \"Wire\"}]}"
        let constrained = ", \"swiftExtension\": {\"extendedModule\": \"Kit\", \"constraints\": [{\"kind\": \"sameType\", \"lhs\": \"Wire\", \"rhs\": \"Laser\"}]}"
        let (text, _) = try generate(symbols: [
            symbol("swift.struct", ["Laser"], "struct Laser"),
            symbol("swift.struct", ["Link"], "struct Link<Wire>", extra: generics),
            symbol("swift.method", ["Link", "focus()"], "func focus()", extra: constrained),
        ], relationships: [memberOf(["Link", "focus()"], ["Link"])], source: "", unavailable: "Laser\tno laser hardware\n")
        #expect(text.contains("no laser hardware\")\nextension Link where Wire == Laser {"))
    }

    @Test func unmatchedUnavailableEntriesAreListed() throws {
        UnavailableList.matched = []
        let list = UnavailableList(text: "Widget/blink()\tno blinking hardware\nWidget/glow()\tno light\n")
        _ = list.reason(for: ["Widget", "blink()"])
        #expect(list.unmatched == ["Widget/glow()"])
    }

    @Test func indexReadsBacktickedNamesAndModuleQualifiedExtensions() throws {
        var index = SourceIndex()
        try index.scan(module: "Kit", source: """
        public struct Offer { public enum `Type`: Int { case intro } }
        extension Swift.Duration { public typealias ValueType = Int }
        """)
        #expect(index.types["Offer.Type"] != nil)
        #expect(index.hasMember("Duration", "ValueType"))
    }

    @Test func anActorKeepsItsOwnExecutor() throws {
        let (text, _) = try generate(symbols: [
            symbol("swift.class", ["Monitor"], "actor Monitor"),
            symbol("swift.property", ["Monitor", "unownedExecutor"], "nonisolated var unownedExecutor: UnownedSerialExecutor { get }"),
            symbol("swift.method", ["Monitor", "start()"], "func start()"),
        ], relationships: [
            memberOf(["Monitor", "unownedExecutor"], ["Monitor"]), memberOf(["Monitor", "start()"], ["Monitor"]),
        ], source: "public actor Monitor {}")
        #expect(text.contains("func start()"))
        #expect(!text.contains("unownedExecutor"))
    }
    @Test func keepsClosureDefaultsThatNameNothing() throws {
        let (text, _) = try generate(symbols: [
            symbol("swift.struct", ["Channel"], "struct Channel"),
            symbol("swift.method", ["Channel", "send(_:done:)"], "func send(_ value: Int, done: @escaping () -> Void = {})"),
            symbol("swift.method", ["Channel", "filter(_:keep:)"], "func filter(_ value: Int, keep: @escaping (Int) -> Int = { $0 })"),
            symbol("swift.method", ["Channel", "close(reason:)"], "func close(reason: () -> Int = { Channel.code() })"),
            symbol("swift.method", ["Channel", "drain(isolation:)"], "func drain(isolation: isolated (any Actor)? = #isolation) async"),
        ], relationships: [
            memberOf(["Channel", "send(_:done:)"], ["Channel"]), memberOf(["Channel", "filter(_:keep:)"], ["Channel"]),
            memberOf(["Channel", "close(reason:)"], ["Channel"]), memberOf(["Channel", "drain(isolation:)"], ["Channel"]),
        ], source: "")
        #expect(text.contains("done: @escaping () -> Void = {})"))
        #expect(text.contains("keep: @escaping (Int) -> Int = { $0 })"))
        #expect(text.contains("func close(reason: () -> Int)"))
        #expect(text.contains("= #isolation) async"))
    }

    @Test func keepsDefaultsWhoseNamesExistHere() throws {
        let (text, _) = try generate(symbols: [
            symbol("swift.struct", ["Session"], "struct Session"),
            symbol("swift.struct", ["Session", "Options"], "struct Options"),
            symbol("swift.init", ["Session", "Options", "init()"], "init()"),
            symbol("swift.method", ["Session", "open(options:)"], "func open(options: Session.Options = Options())"),
            symbol("swift.method", ["Session", "reopen(options:)"], "func reopen(options: Session.Options = .init())"),
            symbol("swift.method", ["Session", "wait(limit:)"], "func wait(limit: Int = Int.max)"),
            symbol("swift.method", ["Session", "load(config:)"], "func load(config: Config = Config())"),
            symbol("swift.method", ["Session", "make(config:)"], "func make(config: () -> Config = { Config() })"),
            symbol("swift.method", ["Session", "close(options:)"], "func close(options: Session.Options = .missing)"),
            symbol("swift.method", ["Session", "resume(count:)"], "func resume(count: Int = Session.Options())"),
        ], relationships: [
            memberOf(["Session", "Options"], ["Session"]), memberOf(["Session", "Options", "init()"], ["Session", "Options"]),
            memberOf(["Session", "open(options:)"], ["Session"]), memberOf(["Session", "reopen(options:)"], ["Session"]),
            memberOf(["Session", "wait(limit:)"], ["Session"]), memberOf(["Session", "load(config:)"], ["Session"]),
            memberOf(["Session", "make(config:)"], ["Session"]),
            memberOf(["Session", "close(options:)"], ["Session"]), memberOf(["Session", "resume(count:)"], ["Session"]),
        ], source: "public struct Config { public init() {} }")
        // Initializers and members of types that exist here keep their iOS spelling.
        #expect(text.contains("func open(options: Session.Options = Options())"))
        #expect(text.contains("func reopen(options: Session.Options = .init())"))
        #expect(text.contains("func wait(limit: Int = Int.max)"))
        #expect(text.contains("func load(config: Config = Config())"))
        #expect(text.contains("func make(config: () -> Config = { Config() })"))
        // A name that won't exist, or a value of another type, is left out.
        #expect(text.contains("func close(options: Session.Options)"))
        #expect(text.contains("func resume(count: Int)"))
    }

    @Test func listedTypesOfOtherFrameworksGetUnavailableShells() throws {
        let (text, report) = try generate(symbols: [
            symbol("swift.struct", ["Renderer"], "struct Renderer"),
            symbol("swift.method", ["Renderer", "draw(into:)"], "func draw(into texture: GPUTexture)"),
            symbol("swift.method", ["Renderer", "handle()"], "func handle() -> GPUTexture.Handle"),
            symbol("swift.method", ["Renderer", "flush()"], "func flush()"),
        ], relationships: [
            memberOf(["Renderer", "draw(into:)"], ["Renderer"]), memberOf(["Renderer", "handle()"], ["Renderer"]),
            memberOf(["Renderer", "flush()"], ["Renderer"]),
        ], source: "", unavailable: "GPUTexture\tthere is no GPU here\n")
        let attribute = "@available(Android, unavailable, message: \"Not available on Android: there is no GPU here\")"
        #expect(text.contains(attribute + "\npublic struct GPUTexture: Sendable {\n    public struct Handle: Sendable {}\n}"))
        #expect(text.contains(attribute + "\n    public func draw(into texture: GPUTexture)"))
        #expect(text.contains(attribute + "\n    public func handle() -> GPUTexture.Handle"))
        #expect(!text.contains(attribute + "\n    public func flush()"))
        #expect(!report.skipped.contains { $0.path.hasPrefix("Renderer.") })
        #expect(FrameworkEmitter.shellKind(usr: "c:objc(cs)Context") == .class)
        #expect(FrameworkEmitter.shellKind(usr: "c:objc(pl)Device") == .protocol(classBound: true))
        #expect(FrameworkEmitter.shellKind(usr: "s:9Extension0A0P") == .protocol(classBound: false))
        #expect(FrameworkEmitter.shellKind(usr: "c:@T@record_t") == .struct)
    }

    @Test func unavailableOpaqueResultsReturnAStandIn() throws {
        let (text, report) = try generate(symbols: [
            symbol("swift.protocol", ["Effect"], "protocol Effect"),
            symbol("swift.method", ["Effect", "tinted()"], "func tinted() -> some Effect"),
            symbol("swift.method", ["Effect", "blurred()"], "func blurred() -> some Effect"),
        ], relationships: [
            memberOf(["Effect", "tinted()"], ["Effect"]), memberOf(["Effect", "blurred()"], ["Effect"]),
        ], source: "", unavailable: "Effect/tinted()\tno tint here\n")
        // Never isn't an Effect, but `self` is, and API that's unavailable never runs anyway.
        #expect(text.contains("public func tinted() -> some Effect { self }"))
        #expect(!text.contains("func blurred()"))
        #expect(report.skipped.contains { $0.path == "Effect.blurred()" })
    }

    @Test func unavailableOverloadsBesideHandWrittenOnesAreKept() throws {
        let (text, _) = try generate(symbols: [
            symbol("swift.struct", ["Store"], "struct Store"),
            symbol("swift.struct", ["Note"], "struct Note"),
            symbol("swift.method", ["Store", "save(_:commit:)"], "func save(_ note: Note, commit: Bool)"),
        ], relationships: [
            memberOf(["Store", "save(_:commit:)"], ["Store"]),
        ], source: "public struct Store { public func save(_ value: Int, span: Int, commit: Bool) {} }",
           unavailable: "Store/save(_:commit:)\tno notes here\n")
        #expect(text.contains("@available(Android, unavailable, message: \"Not available on Android: no notes here\")\n    public func save(_ note: Note, commit: Bool)"))
    }

    @Test func entriesATypeEntryCoversAreRedundant() {
        let list = UnavailableList(text: "Widget\tno widgets\nWidget/blink()\tno widgets\nGadget/blink()\tno light\n")
        #expect(list.redundant == ["Widget/blink()"])
        #expect(list.lists(["Widget", "spin()"]))
        #expect(!list.lists(["Gadget", "spin()"]))
    }
}
