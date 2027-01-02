import Foundation

// UIKitStubGen: writes UIKit's whole public API for Android, and that of every other framework module, as stubs
// that trap until implemented.
//
//   swift run --package-path Tools/UIKitStubGen UIKitStubGen [--root <package root>] [--dump-values]
//       [--allow-partial-symbols] [--frameworks <Module,Module,...>] [--no-frameworks]
//
// Reads build/symbols/ios (iOS SDK symbol graphs), build/symbols/android (the Android SDK's Foundation and
// stdlib, to know what exists there) and build/symbols/values.json (real constant values). Without the last two,
// hundreds of generated files would change (constants turn into stubs, Foundation types into placeholders), so
// it stops unless --allow-partial-symbols is given;
// writes Sources/UIKit/Generated, the stub regions of Sources/UIKit/Implemented, the placeholder modules,
// Sources/<Module>/Generated for each framework module in Config.frameworkModules (from its iOS graphs, minus what
// AndroidKit declares by hand), and build/stubgen-report.txt. `make symbols stubs` runs the whole pipeline.
// Tools/UIKitStubGen/Unavailable/<Module>.tsv lists API that can't work on Android: it's generated
// `@available(Android, unavailable)`.

var root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
var dumpValues = false
var allowPartialSymbols = false
var onlyFrameworks: Set<String>?
var frameworks = true
var args = CommandLine.arguments.dropFirst()
while let arg = args.popFirst() {
    switch arg {
    case "--root": root = URL(fileURLWithPath: args.popFirst() ?? ".")
    case "--dump-values": dumpValues = true
    case "--allow-partial-symbols": allowPartialSymbols = true
    case "--frameworks": onlyFrameworks = Set((args.popFirst() ?? "").split(separator: ",").map(String.init))
    case "--no-frameworks": frameworks = false
    default: FileHandle.standardError.write(Data("unknown argument \(arg)\n".utf8)); exit(2)
    }
}

let symbols = root.appendingPathComponent("build/symbols")
let config = Config()

func loadGraphs() throws -> (ios: [SymbolGraph], android: [SymbolGraph]) {
    let iosDir = symbols.appendingPathComponent("ios")
    let ios = try SymbolGraphLoader.loadModule("UIKit", in: iosDir) + SymbolGraphLoader.loadModule("UIUtilities", in: iosDir)
    let androidDir = symbols.appendingPathComponent("android")
    let android = try FileManager.default.contentsOfDirectory(atPath: androidDir.path)
        .filter { $0.hasSuffix(".symbols.json") && !Config.frameworkOnlyAndroidModules.contains(SymbolGraphLoader.moduleName(of: $0)) }
        .sorted()
        .map { try SymbolGraphLoader.load(androidDir.appendingPathComponent($0)) }
    return (ios, android)
}

do {
    let (ios, android) = try loadGraphs()
    let model = ModelBuilder.build(graphs: ios, config: config)
    if dumpValues {
        try ValueDumper.run(model: model, output: symbols.appendingPathComponent("values.json"),
                            workDir: root.appendingPathComponent("build/values"))
        exit(0)
    }
    let resolver = Resolver(model: model, androidGraphs: android, config: config)
    var topLevelAndroid = Set<String>()
    for g in android { for s in g.symbols where s.isType && s.pathComponents.count == 1 { topLevelAndroid.insert(s.name) } }
    Declaration.shadowedNames = Set(model.types.values.filter { $0.path.count > 1 && $0.symbol != nil }.map(\.name))
        .intersection(topLevelAndroid)
    let uikitDir = root.appendingPathComponent("Sources/UIKit")
    let implementedDir = uikitDir.appendingPathComponent("Implemented")
    let implemented = try Implemented.scan([implementedDir])
    let valuesURL = symbols.appendingPathComponent("values.json")
    let hasValues = FileManager.default.fileExists(atPath: valuesURL.path)
    if !allowPartialSymbols && (!hasValues || android.isEmpty) {
        let missing = !hasValues ? "build/symbols/values.json (run make stub-values)" : "build/symbols/android (run make symbols)"
        FileHandle.standardError.write(Data("""
            UIKitStubGen: \(missing) is missing, so the output would differ from the committed files in hundreds
            of places. Make it first, or pass --allow-partial-symbols to generate anyway.

            """.utf8))
        exit(1)
    }
    let values = hasValues ? try ConstantValues(contentsOf: valuesURL) : ConstantValues()
    try Placeholders.checkForClashes(config: config, root: root)

    var androidPaths = Set<String>()
    var nsObjectMembers: [Symbol] = []
    var externalClasses = Set(config.placeholders.filter { if case .class = $0.kind { return true }; return false }.map(\.name))
    for g in android {
        for s in g.symbols {
            androidPaths.insert(s.path)
            if s.pathComponents.count == 2 && s.pathComponents[0] == "NSObject" { nsObjectMembers.append(s) }
            if s.kindID == "swift.class" { externalClasses.insert(s.path) }
        }
    }

    var emitter = Emitter(model: model, resolver: resolver, config: config, implemented: implemented,
                          values: values, androidNSObjectMembers: nsObjectMembers)
    emitter.unavailable = try UnavailableList.load(module: "UIKit", directory: root.appendingPathComponent("Tools/UIKitStubGen/Unavailable"))
    emitter.androidPaths = androidPaths
    emitter.externalClasses = externalClasses
    var files = emitter.uikitFiles()

    // Hand-written types: splice their missing members into their stub regions; types without one
    // (structs, enums) get them in an extension.
    let leftovers = try Implemented.splice(regions: emitter.stubRegions, into: implemented, imports: config.imports)
    var extra = ""
    for (path, body) in leftovers.sorted(by: { $0.key < $1.key }) where !body.isEmpty {
        if implemented.types[path]?.isClass == true {
            FileHandle.standardError.write(Data("warning: \(path) is hand-written but has no stub region; its stubs go in an extension and can't be overridden\n".utf8))
        }
        extra += "extension \(path) {\n" + body + "}\n\n"
    }
    if !extra.isEmpty { files["_ImplementedStubs.swift"] = emitter.header + extra }

    let generatedDir = uikitDir.appendingPathComponent("Generated")
    try? FileManager.default.removeItem(at: generatedDir)
    try FileManager.default.createDirectory(at: generatedDir, withIntermediateDirectories: true)
    // SwiftPM names object files after source files, so a generated file can't share a hand-written
    // one's name (UIColor.swift holding UIColor's nested types, say): those get a `+Generated` suffix.
    var handWritten = Set<String>()
    if let walker = FileManager.default.enumerator(at: implementedDir, includingPropertiesForKeys: nil) {
        for case let url as URL in walker where url.pathExtension == "swift" { handWritten.insert(url.lastPathComponent.lowercased()) }
    }
    for (name, contents) in files {
        let fileName = handWritten.contains(name.lowercased()) ? String(name.dropLast(6)) + "+Generated.swift" : name
        try contents.write(to: generatedDir.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }

    try Placeholders.write(config: config, root: root, skipping: frameworks ? Set(Config.frameworkModules.map(\.name)) : [])
    if !emitter.unavailable.isEmpty {
        print("Unavailable/UIKit.tsv: \(emitter.unavailableCount) UIKit declarations marked unavailable on Android")
    }

    var report = "UIKitStubGen report\n\n"
    report += "types \(emitter.stats.types), stub members \(emitter.stats.stubs), real generated members \(emitter.stats.real), hand-written members \(emitter.stats.implemented)\n\n"
    report += "Skipped (type missing on Android): \(emitter.unresolved.count)\n"
    for u in emitter.unresolved.sorted(by: { $0.path < $1.path }) { report += "  \(u.path)  [\(u.type)]\n" }
    report += "\nDropped: \(emitter.model.dropped.count)\n"
    for d in emitter.model.dropped.sorted(by: { $0.path < $1.path }) { report += "  \(d.path)  [\(d.reason)]\n" }
    if frameworks {
        let result = try FrameworkGenerator.run(root: root, config: config, values: values, uikitModel: model,
                                                only: onlyFrameworks)
        report += "\n" + result
    }
    try report.write(to: root.appendingPathComponent("build/stubgen-report.txt"), atomically: true, encoding: .utf8)

    let missing = Dictionary(grouping: emitter.unresolved, by: \.type).mapValues(\.count).sorted { $0.value > $1.value }
    print("Wrote \(files.count) files to Sources/UIKit/Generated: \(emitter.stats.types) types, \(emitter.stats.stubs) stubs, "
        + "\(emitter.stats.real) generated for real, \(emitter.stats.implemented) hand-written.")
    print("Skipped \(emitter.unresolved.count) declarations whose types don't exist on Android; most common: "
        + missing.prefix(8).map { "\($0.key) (\($0.value))" }.joined(separator: ", "))
    print("Details: build/stubgen-report.txt")
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
