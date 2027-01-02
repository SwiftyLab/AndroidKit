import Foundation

/// How to call the Swift method behind an ObjC selector that a document names (an action, or a segue's
/// `destinationCreationSelector`). Interface Builder saves only the selector ("didTapWithSender:"); the
/// Swift call needs the method's base name and argument labels, which `scan(_:)` reads from the app's
/// `@IBAction` and `@IBSegueAction` methods. Selectors it hasn't seen are guessed from their spelling.
public struct ActionSignatures {
    public struct Method: Equatable {
        public var baseName: String
        /// External labels, nil for `_`.
        public var labels: [String?]
    }

    public private(set) var methods: [String: Method] = [:]

    public init() {}

    public mutating func add(selector: String, _ method: Method) { methods[selector] = method }

    /// Reads the `@IBAction` and `@IBSegueAction` methods in Swift source text.
    public mutating func scan(_ source: String) {
        let pattern = #"@IB(?:Action|SegueAction)\b((?:\s*@objc\(\s*([A-Za-z0-9_:]+)\s*\))?[^{;]*?)\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(([^)]*)\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
        let ns = source as NSString
        for match in regex.matches(in: source, range: NSRange(location: 0, length: ns.length)) {
            func group(_ i: Int) -> String? {
                let r = match.range(at: i)
                return r.location == NSNotFound ? nil : ns.substring(with: r)
            }
            guard let base = group(3), let params = group(4) else { continue }
            let labels = Self.labels(params)
            let method = Method(baseName: base, labels: labels)
            let explicit = group(1).flatMap { modifiers -> String? in
                guard let r = modifiers.range(of: #"@objc\(\s*([A-Za-z0-9_:]+)\s*\)"#, options: .regularExpression) else { return nil }
                return String(modifiers[r]).replacingOccurrences(of: "@objc(", with: "").replacingOccurrences(of: ")", with: "")
                    .trimmingCharacters(in: .whitespaces)
            }
            methods[explicit ?? Self.selector(base: base, labels: labels)] = method
        }
    }

    /// Scans every .swift file under the paths.
    public mutating func scan(paths: [String]) {
        for file in SourceFiles.find(paths, extensions: ["swift"]) {
            if let text = try? String(contentsOfFile: file, encoding: .utf8) { scan(text) }
        }
    }

    /// The external labels of a parameter list ("_ sender: Any, forEvent event: UIEvent" -> [nil, "forEvent"]).
    static func labels(_ params: String) -> [String?] {
        let trimmed = params.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return splitTopLevel(trimmed).map { param in
            let head = param.split(separator: ":", maxSplits: 1).first.map(String.init) ?? param
            let words: [String] = head.split(whereSeparator: { (c: Character) -> Bool in c.isWhitespace }).map(String.init)
            let names: [String] = words.filter { (word: String) -> Bool in
                !word.hasPrefix("@") && !Self.ownershipModifiers.contains(word)
            }
            guard let first = names.first else { return nil }
            return first == "_" ? nil : first
        }
    }

    private static let ownershipModifiers: Set<String> = ["inout", "borrowing", "consuming"]

    private static func splitTopLevel(_ s: String) -> [String] {
        var parts: [String] = []
        var depth = 0
        var current = ""
        for ch in s {
            switch ch {
            case "(", "[", "<": depth += 1; current.append(ch)
            case ")", "]", ">": depth -= 1; current.append(ch)
            case "," where depth == 0: parts.append(current); current = ""
            default: current.append(ch)
            }
        }
        if !current.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(current) }
        return parts
    }

    /// The ObjC selector Swift gives a method: "name", "name:", "nameWithLabel:", "name:second:".
    static func selector(base: String, labels: [String?]) -> String {
        guard let first = labels.first else { return base }
        var sel = base
        if let first {
            sel += first.hasPrefix("with") || first.hasPrefix("With") ? SwiftValue.upperFirst(first) : "With" + SwiftValue.upperFirst(first)
        }
        sel += ":"
        for label in labels.dropFirst() { sel += (label ?? "") + ":" }
        return sel
    }

    /// The method for a selector: scanned, or guessed ("tap:" -> tap(_:), "tapWithSender:" -> tap(sender:)).
    public func method(for selector: String) -> Method {
        if let known = methods[selector] { return known }
        let pieces = selector.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard pieces.count > 1 else { return Method(baseName: selector, labels: []) }
        var base = pieces[0]
        var first: String?
        if let r = base.range(of: "With", options: .backwards), r.lowerBound != base.startIndex, r.upperBound != base.endIndex,
           base[r.upperBound].isUppercase {
            first = SwiftValue.lowerFirst(String(base[r.upperBound...]))
            base = String(base[..<r.lowerBound])
        }
        let rest = pieces.dropFirst().dropLast().map { $0.isEmpty ? nil : $0 }
        return Method(baseName: base, labels: [first] + rest)
    }
}

/// Files under the given paths (files or folders) with one of the extensions, sorted.
enum SourceFiles {
    static func find(_ paths: [String], extensions: Set<String>) -> [String] {
        var out: [String] = []
        let fm = FileManager.default
        for path in paths {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: path, isDirectory: &isDir) else { continue }
            if !isDir.boolValue {
                if extensions.contains((path as NSString).pathExtension) { out.append(path) }
                continue
            }
            guard let walker = fm.enumerator(atPath: path) else { continue }
            while let rel = walker.nextObject() as? String {
                if rel.split(separator: "/").contains(where: { $0.hasPrefix(".") || $0 == "Carthage" || $0 == "Pods" }) { continue }
                if extensions.contains((rel as NSString).pathExtension) { out.append((path as NSString).appendingPathComponent(rel)) }
            }
        }
        return out.sorted()
    }
}

/// Finding the files the tool works on.
public enum Workspace {
    /// The .xib and .storyboard files under the paths.
    public static func documentFiles(_ paths: [String]) -> [String] { SourceFiles.find(paths, extensions: ["xib", "storyboard"]) }
    /// The .swift files under the paths.
    public static func swiftFiles(_ paths: [String]) -> [String] { SourceFiles.find(paths, extensions: ["swift"]) }
}
