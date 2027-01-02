// Decisions that need the whole app: which classes become selector targets, which methods declared in extensions
// need a forwarder in a class body, and how each optional requirement is called.
import SwiftSyntax

final class Plan {
    /// Classes to mark `@SelectorTarget`, by qualified name.
    var targets: Set<String> = []
    /// Of those, the main-actor ones, which get `preconcurrency: true`.
    var preconcurrency: Set<String> = []
    /// Methods declared in extensions that a class's `@SelectorTarget` needs a forwarder for.
    var forwarders: [String: [MethodInfo]] = [:]
    /// The optional requirements of `@objc` protocols, by full Swift name (`base(labels:)`) or property name.
    var optionalRequirements: [String: Requirement.Kind] = [:]
    /// Base names of optional method requirements, to find references that aren't calls.
    var optionalMethodBases: Set<String> = []
    /// Names of the app's closure properties that are also optional method requirements: `x?.name?(a)` may
    /// call the property rather than the requirement.
    var collidingProperties: Set<String> = []
    /// Findings that come from comparing files, by file.
    var findings: [String: [Finding]] = [:]

    let index: Index

    init(index: Index, options: MigrationOptions) {
        self.index = index
        findings = index.findings
        planTargets()
        planOptionalRequirements()
        findShadowedDefaults()
        findOverridesOfExtensionMethods()
        if options.preconcurrencyTargets {
            for name in targets {
                if let type = index.types[name], index.isMainActor(type) { preconcurrency.insert(name) }
            }
        }
    }

    func report(_ kind: Finding.Kind, _ file: String, _ line: Int, _ message: String) {
        let finding = Finding(kind: kind, path: file, line: line, message: message)
        if findings[file]?.contains(finding) != true { findings[file, default: []].append(finding) }
    }

    // MARK: Selector targets

    /// Selectors whose method has a name of its own (`@objc(name:)`), which the Android form names as a string:
    /// `#Selector` would derive one from the Swift name. By `SelectorUse.key`.
    var customSelectors: [String: String] = [:]

    /// Whether `method`, declared in `owner` (a class or an extension of one), is one a selector names: an
    /// instance method marked for ObjC (`@objc`, `@IBAction`, `dynamic`, `@objcMembers`), or one iOS makes `@objc`
    /// without saying so because it satisfies a requirement of an `@objc` protocol the class adopts. (One that
    /// overrides an `@objc` method is found where that method is declared.)
    func matches(_ method: MethodInfo, _ use: SelectorUse, in owner: TypeInfo? = nil) -> Bool {
        guard method.base == use.base, !method.isStatic else { return false }
        if let labels = use.labels, method.labels != labels { return false }
        return method.isObjCVisible || owner.map { satisfiesObjCRequirement(method, of: $0) } ?? false
    }

    /// Whether the method has the full name of a requirement of an `@objc` protocol that the class or one of its
    /// extensions adopts.
    func satisfiesObjCRequirement(_ method: MethodInfo, of type: TypeInfo) -> Bool {
        let adopted = type.adopted + index.extensions(of: type).flatMap(\.adopted)
        return adopted.contains { name in
            let simple = name.split(separator: ".").last.map(String.init) ?? name
            let info = index.protocols[name] ?? index.protocols.values.first { $0.name.split(separator: ".").last.map(String.init) == simple }
            return info?.requirements.contains { $0.labels == method.labels && $0.base == method.base } ?? false
        }
    }

    /// Notes the method's own selector name, if it has one, for the use's Android form.
    func noteName(of methods: [MethodInfo], for use: SelectorUse) {
        let names = Set(methods.map { $0.selectorName ?? Syntaxes.selectorName(base: $0.base, labels: $0.labels) })
        guard names.count == 1, let name = names.first, methods.contains(where: { $0.selectorName != nil }) else { return }
        customSelectors[use.key] = name
    }

    func planTargets() {
        // Methods of extensions of types that aren't the app's (`extension UIViewController`).
        let externalExtensions = index.extensions.filter { index.type(named: $0.extendedType) == nil }
        for use in index.selectorUses {
            if use.isAccessor {
                // `#selector(getter: name)`: the class declaring the property answers to it.
                if let start = startType(for: use),
                   let owner = index.lineage(of: start).first(where: { $0.properties.contains(use.base) }) {
                    targets.insert(owner.qualifiedName)
                }
                continue
            }
            if let start = startType(for: use) {
                resolve(use, from: start, externalExtensions: externalExtensions)
            } else if use.qualifier == nil || index.type(named: use.qualifier!) == nil {
                resolveAnywhere(use, externalExtensions: externalExtensions)
            }
        }
    }

    /// The class a selector's method is looked up in: the type it's named through, or the class it's written in.
    func startType(for use: SelectorUse) -> TypeInfo? {
        if let qualifier = use.qualifier, !["self", "Self", "super"].contains(qualifier) {
            guard let type = index.type(named: qualifier), type.isClass else { return nil }
            return type
        }
        guard let enclosing = use.enclosingType, let type = index.type(named: enclosing), type.isClass else { return nil }
        return type
    }

    func resolve(_ use: SelectorUse, from start: TypeInfo, externalExtensions: [ExtensionInfo]) {
        guard !resolveFound(use, from: start, externalExtensions: externalExtensions) else { return }
        // A method of the app's with the name that isn't `@objc` (an override of a framework method, which the
        // framework's class answers to) needs nothing; one with no such method at all may be the framework's too,
        // but is worth a look.
        let all = index.lineage(of: start).flatMap { [$0.methods] + index.extensions(of: $0).map(\.methods) }.joined()
        guard !all.contains(where: { $0.base == use.base }) else { return }
        report(.selector, use.file, use.line, "`#selector(\(use.display))` names no method of `\(start.qualifiedName)`, its superclasses or their extensions in these sources: if a framework class declares it, check that AndroidKit's answers to it")
    }

    /// Whether a method for the selector was found.
    func resolveFound(_ use: SelectorUse, from start: TypeInfo, externalExtensions: [ExtensionInfo]) -> Bool {
        for type in index.lineage(of: start) {
            let declared = type.methods.filter { matches($0, use, in: type) }
            if !declared.isEmpty {
                targets.insert(type.qualifiedName)
                noteName(of: declared, for: use)
                return true
            }
            for ext in index.extensions(of: type) {
                let found = ext.methods.filter { matches($0, use, in: type) }
                guard !found.isEmpty else { continue }
                if ext.isConditional {
                    report(.extensionTarget, ext.file, found[0].line, "`\(found[0].swiftName)` is a selector target in a conditional extension of `\(type.qualifiedName)`; move it into the class body")
                    return true
                }
                found.forEach { addForwarder($0, in: type, use: use) }
                noteName(of: found, for: use)
                return true
            }
        }
        let found = externalExtensions.flatMap { $0.methods.filter { matches($0, use) } }
        guard !found.isEmpty else { return false }
        noteName(of: found, for: use)
        if use.targetIsSelf == false {
            report(.extensionTarget, use.file, use.line, "`#selector(\(use.base))` names `\(found[0].swiftName)` of an extension of a framework type, and its target isn't `self`: give the target's class a `@SelectorName(sameAs: \"\(found[0].swiftName)\")` forwarder")
            return true
        }
        // The class using it as `self`'s selector gets the forwarder.
        var seen: Set<String> = []
        for method in found where seen.insert(method.swiftName).inserted {
            addForwarder(method, in: start, use: use)
        }
        return true
    }

    /// A selector written outside a class (in a struct, a protocol extension or at file scope): every class that
    /// declares the method answers to it.
    func resolveAnywhere(_ use: SelectorUse, externalExtensions: [ExtensionInfo]) {
        var found: [MethodInfo] = []
        for type in index.types.values where type.isClass {
            let declared = type.methods.filter { matches($0, use, in: type) }
            if !declared.isEmpty { targets.insert(type.qualifiedName) }
            found += declared
        }
        for ext in index.extensions {
            guard let type = index.type(named: ext.extendedType), type.isClass, !ext.isConditional else { continue }
            for method in ext.methods where matches(method, use, in: type) {
                addForwarder(method, in: type, use: use)
                found.append(method)
            }
        }
        if let method = externalExtensions.lazy.flatMap({ $0.methods }).first(where: { matches($0, use) }) {
            report(.extensionTarget, use.file, use.line, "`#selector(\(use.base))` names `\(method.swiftName)` of an extension of a framework type, outside a class: add a `@SelectorName(sameAs: \"\(method.swiftName)\")` forwarder to the target's class")
            return
        }
        guard found.isEmpty else {
            noteName(of: found, for: use)
            return
        }
        // Named through a type that isn't the app's, or a method some class of the app's has without `@objc` (an
        // override of a framework method): the framework's.
        let named = index.types.values.contains { $0.methods.contains { $0.base == use.base } }
            || index.extensions.contains { $0.methods.contains { $0.base == use.base } }
        guard use.qualifier == nil, !named else { return }
        report(.selector, use.file, use.line, "`#selector(\(use.display))` names no method of a class in these sources: if a framework class declares it, check that AndroidKit's answers to it")
    }

    func addForwarder(_ method: MethodInfo, in type: TypeInfo, use: SelectorUse) {
        let reason: String?
        if method.isAsync || method.isThrows || method.isGeneric {
            reason = "it's async, throwing or generic, which @SelectorTarget can't call"
        } else if method.parameters.contains(where: \.isVariadic) {
            reason = "it has a variadic parameter"
        } else if method.isFilePrivate && method.file != type.file {
            reason = "it's private to \(method.file), and `\(type.qualifiedName)` is declared in another file; make it internal"
        } else {
            reason = nil
        }
        if let reason {
            report(.extensionTarget, method.file, method.line, "selector target `\(method.swiftName)` is declared in an extension and can't be forwarded from `\(type.qualifiedName)`: \(reason)")
            return
        }
        targets.insert(type.qualifiedName)
        guard !type.forwarded.contains(method.forwarderName) else { return }
        // A superclass's forwarder already answers.
        for ancestor in index.lineage(of: type).dropFirst()
            where forwarders[ancestor.qualifiedName]?.contains(where: { $0.swiftName == method.swiftName }) == true
            || ancestor.forwarded.contains(method.forwarderName) {
            return
        }
        if forwarders[type.qualifiedName]?.contains(where: { $0.swiftName == method.swiftName }) != true {
            forwarders[type.qualifiedName, default: []].append(method)
        }
    }

    /// An override of a method that an extension of a superclass declares: iOS dispatches `@objc` ones at run
    /// time; plain Swift can't override them.
    func findOverridesOfExtensionMethods() {
        for type in index.types.values where type.isClass {
            for method in type.methods where method.isOverride {
                for ancestor in index.lineage(of: type).dropFirst() {
                    if ancestor.methods.contains(where: { $0.swiftName == method.swiftName }) { break }
                    if let ext = index.extensions(of: ancestor).first(where: { $0.methods.contains { $0.swiftName == method.swiftName } }) {
                        report(.extensionTarget, method.file, method.line, "`\(method.swiftName)` overrides a method declared in an extension of `\(ancestor.qualifiedName)` (in \(ext.file)), which Swift without Objective-C can't override: move that method into the class body")
                        break
                    }
                }
            }
        }
    }

    // MARK: Optional requirements

    func planOptionalRequirements() {
        var kinds: [String: Set<String>] = [:]
        var byKey: [String: Requirement] = [:]
        for info in index.protocols.values {
            for requirement in info.requirements where requirement.isOptional {
                kinds[requirement.key, default: []].insert("\(requirement.kind)")
                byKey[requirement.key] = requirement
                if requirement.labels != nil { optionalMethodBases.insert(requirement.base) }
            }
        }
        for (key, kind) in kinds where kind.count == 1 {
            optionalRequirements[key] = byKey[key]!.kind
        }
        for type in index.types.values {
            collidingProperties.formUnion(type.callableProperties.intersection(optionalMethodBases))
        }
    }

    /// Whether `requirement` (a full Swift name) is an optional requirement of the protocol `type` names
    /// (`Delegate?`, `weak var` types, `Optional<Delegate>`): true or false, or nil when `type` isn't one
    /// of the app's protocols or types.
    func isOptionalRequirement(_ requirement: String, of type: TypeSyntax) -> Bool? {
        var type = type
        while true {
            if let optional = type.as(OptionalTypeSyntax.self) { type = optional.wrappedType; continue }
            if let iuo = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) { type = iuo.wrappedType; continue }
            if let attributed = type.as(AttributedTypeSyntax.self) { type = attributed.baseType; continue }
            if let identifier = type.as(IdentifierTypeSyntax.self), identifier.name.text == "Optional",
               let argument = identifier.genericArgumentClause?.arguments.first?.argument.as(TypeSyntax.self) {
                type = argument
                continue
            }
            break
        }
        let name = Syntaxes.qualifiedName(type)
        let simple = name.split(separator: ".").last.map(String.init) ?? name
        if let info = index.protocols[name] ?? index.protocols.values.first(where: { $0.name.split(separator: ".").last.map(String.init) == simple }) {
            return info.requirements.contains { $0.isOptional && $0.key == requirement }
        }
        return index.type(named: name) != nil ? false : nil
    }

    /// Whether `type` (its body or an extension) implements the requirement.
    func implements(_ type: TypeInfo, _ requirement: Requirement) -> Bool {
        let methods = type.methods + index.extensions(of: type).flatMap(\.methods)
        if let labels = requirement.labels {
            return methods.contains { $0.base == requirement.base && $0.labels == labels }
        }
        return type.properties.contains(requirement.base)
    }

    /// A class whose superclass adopts a protocol without one of its optional requirements, while the class
    /// implements it: Swift calls the protocol extension's default through the protocol, where iOS found the
    /// subclass's method at run time.
    func findShadowedDefaults() {
        for info in index.protocols.values {
            let optional = info.requirements.filter(\.isOptional)
            guard !optional.isEmpty else { continue }
            let simple = info.name.split(separator: ".").last.map(String.init) ?? info.name
            let adopters = index.types.values.filter { type in
                type.isClass && (type.adopted + index.extensions(of: type).flatMap(\.adopted)).contains {
                    $0 == info.name || $0 == simple
                }
            }
            for adopter in adopters {
                for requirement in optional where !implements(adopter, requirement) {
                    for type in index.types.values where type !== adopter && type.isClass {
                        let chain = index.lineage(of: type)
                        guard let position = chain.firstIndex(where: { $0 === adopter }),
                              implements(type, requirement),
                              !chain[1..<position].contains(where: { implements($0, requirement) })
                        else { continue }
                        report(.shadowedOptionalRequirement, type.file, 1, "`\(type.qualifiedName)` implements `\(requirement.key)` of `\(info.name)`, which its superclass `\(adopter.qualifiedName)` adopts without it: calls through the protocol now get the default. Implement it in `\(adopter.qualifiedName)` and override it here")
                    }
                }
            }
        }
    }
}
