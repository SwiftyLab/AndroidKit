import Foundation

/// What the generated code looks like.
public struct GeneratorOptions {
    /// The module the generated files are compiled into: classes whose `customModule` is another module get
    /// an `import` of it.
    public var moduleName: String?
    /// The enum the generated code is namespaced in; `<namespace>.registerAll()` registers every document.
    public var namespace = "InterfaceBuilderFiles"
    /// The bundle documents are registered for (e.g. `Bundle.module`). nil, the default, registers them for
    /// every bundle, so any `bundle:` (nil included) finds them.
    public var bundleExpression: String?
    /// Extra modules every generated file imports.
    public var imports: [String] = []
    /// Swift methods behind the documents' action selectors (see `ActionSignatures.scan`).
    public var actions = ActionSignatures()
    /// The Swift declarations behind the documents' classes (see `SwiftIndex`). While it's empty, every class,
    /// outlet and runtime attribute is generated as the document names it.
    public var index = SwiftIndex()
    /// Documents of other modules, whose connections to this module's classes the generated code registers for
    /// key-value coding (see `Generator.keyValueCoding`).
    public var keyValueDocuments: [IBDocument] = []
    /// Leaves out everything that names the app's code (custom classes, outlets, actions, runtime attributes),
    /// so the output compiles against UIKit alone: a check of the UIKit API the generator uses.
    public var uikitOnly = false

    public init() {}

    /// Reads Swift source: the actions it declares, and its declarations as `module`'s (the generated module's
    /// when nil). Source of a module the documents' module depends on lets the generator check what they use of it.
    public mutating func scan(swiftSources paths: [String], module: String? = nil) {
        actions.scan(paths: paths)
        index.scan(paths: paths, module: module ?? moduleName ?? "")
    }

    /// Reads a framework's Swift source (AndroidKit's UIKit, say), so runtime attributes can be checked against
    /// what its classes declare: a key path none of them has is left out, as iOS can't set it either.
    public mutating func scan(frameworkSources paths: [String], module: String) {
        index.scan(paths: paths, module: module, framework: true)
    }

    /// The modules the generated code can name types of: its own, its imports and the frameworks read.
    var visibleModules: Set<String> {
        Set([moduleName ?? ""] + imports).union(index.frameworkModules)
    }
}

/// A generated Swift file.
public struct GeneratedFile {
    public var fileName: String
    public var contents: String
    /// What couldn't be translated, one line each.
    public var warnings: [String]
}

/// Generates Swift for Interface Builder documents.
public enum Generator {
    /// One file per document, and the registry file that registers them all.
    public static func generate(_ documents: [IBDocument], options: GeneratorOptions) -> [GeneratedFile] {
        var files: [GeneratedFile] = []
        var registrations: [String] = []
        var used = Set<String>()
        // Documents register by name (and bundle), so two of a kind with the same name replace each other.
        var firstOfName: [String: String] = [:]
        for doc in documents {
            let gen = DocumentGenerator(doc, options: options)
            // Documents with the same name in different folders get types and files of their own.
            var suffix = 1
            while used.contains(gen.typeName) {
                suffix += 1
                gen.typeName = SwiftValue.typeName(doc.name + (doc.kind == .xib ? "_xib" : "_storyboard")) + "_\(suffix)"
            }
            used.insert(gen.typeName)
            var file = gen.generate()
            if suffix > 1 { file.fileName = (file.fileName as NSString).deletingPathExtension + "_\(suffix).swift" }
            let registryName = "\(doc.kind == .xib ? "nib" : "storyboard") \(doc.name)"
            if let first = firstOfName[registryName] {
                file.warnings.append("\(doc.path): \(first) has the same name, and both register as the \(registryName) for "
                                     + "\(options.bundleExpression.map { "bundle \($0)" } ?? "any bundle"): at run time the one registered "
                                     + "last replaces the other. Rename one, or generate them separately with --bundle expressions "
                                     + "that name different bundles at run time.")
            } else {
                firstOfName[registryName] = doc.path
            }
            files.append(file)
            registrations.append(gen.typeName)
        }
        let keyValues = keyValueCoding(options: options)
        if let keyValues { files.append(keyValues) }
        files.append(registry(registrations, options: options, keyValueCoding: keyValues != nil))
        return files
    }

    static func registry(_ types: [String], options: GeneratorOptions, keyValueCoding: Bool = false) -> GeneratedFile {
        let w = SwiftWriter()
        w.line("// Generated by Tools/IBCodegen. Do not edit: change the .xib and .storyboard files and generate again.")
        w.line("")
        w.line("#if !_runtime(_ObjC)")
        w.line("import UIKit")
        w.line("")
        w.line("/// The Interface Builder documents compiled to Swift for Android.")
        w.line("@MainActor enum \(options.namespace) {")
        w.indent {
            w.line("/// Registers every document, so `UINib(nibName:bundle:)` and `UIStoryboard(name:bundle:)` find them.")
            w.line("static func registerAll() {")
            w.indent {
                for t in types { w.line("\(t).register()") }
                if keyValueCoding {
                    let kv = keyValueTypeName(options)
                    w.line("IBRuntime.registerKeyValueCoding(module: \(SwiftValue.string(options.moduleName ?? options.namespace)), "
                           + "setValue: \(kv).setValue, perform: \(kv).perform)")
                }
            }
            w.line("}")
        }
        w.line("}")
        w.line("#endif")
        return GeneratedFile(fileName: "\(options.namespace).swift", contents: w.text, warnings: [])
    }
}

/// Lines of Swift with indentation.
final class SwiftWriter {
    private(set) var text = ""
    private var depth = 0

    func line(_ s: String) {
        text += s.isEmpty ? "\n" : String(repeating: "    ", count: depth) + s + "\n"
    }

    func lines(_ ls: [String]) { for l in ls { line(l) } }

    func indent(_ body: () -> Void) {
        depth += 1
        body()
        depth -= 1
    }
}

/// A name the generated code refers to an object by.
struct ObjectRef {
    /// A Swift expression for the object.
    var expr: String
    /// Its static type, when known.
    var type: String?
    /// Whether the expression is optional (File's Owner).
    var optional = false
    /// A legacy top or bottom layout guide of a controller, whose edges map onto its safe area.
    var legacyGuide: (view: String, top: Bool)?
}

/// The statements of one generated function, in the order they run: objects, constraints, connections, then
/// what must follow them.
final class FunctionBody {
    var objects: [String] = []
    var constraints: [String] = []
    var connections: [String] = []
    var late: [String] = []
    /// Objects to send `awakeFromNib`, in the order they were made.
    var made: [String] = []
    var refs: [String: ObjectRef] = [:]
    /// Constraints to write once every object they can name exists, with the view that holds each.
    var pendingConstraints: [(IBNode, String)] = []
    /// Object ids this function builds (whose connections it emits).
    var built: [IBNode] = []

    func emit(_ s: String) { objects.append(s) }
}
