import Foundation

/// The object a function's loader holds as owner, which prototype cells built later connect to as well.
struct OwnerContext {
    /// Lines that bind the owner from `loader.owner` at the start of a function.
    var prologue: [String]
    /// References the owner (and its placeholders) are known by in those functions.
    var refs: [String: ObjectRef]
    /// The owner in the function that registers the prototypes.
    var callerExpr = "nil"
}

extension DocumentGenerator {
    // MARK: Functions

    /// Writes a static function: its objects, then constraints, connections, the late statements, the
    /// `awakeFromNib` calls and the epilogue.
    func function(_ signature: String, prologue: [String], _ b: FunctionBody, sources: [IBNode] = [], beforeConstraints: [String] = [],
                  epilogue: [String] = [], awake: Bool = true) -> [String] {
        for (c, v) in b.pendingConstraints { constraint(c, in: v, b) }
        b.pendingConstraints = []
        for node in b.built + sources { connections(of: node, b) }
        var lines = [signature]
        var body = prologue + b.objects + beforeConstraints + b.constraints + b.connections + b.late
        if awake && !b.made.isEmpty {
            body.append("loader.awakeFromNib([\(b.made.joined(separator: ", "))])")
        }
        body += epilogue
        // Bindings nothing uses are left out, so the generated code compiles without warnings.
        for name in ["loader", "vc", "owner"] {
            guard let i = body.firstIndex(where: { $0.hasPrefix("let \(name) = ") }) else { continue }
            let used = body.enumerated().contains { $0.offset != i && $0.element.range(of: "\\b\(name)\\b", options: .regularExpression) != nil }
            if !used { body.remove(at: i) }
        }
        lines += body.map { "    " + $0 }
        lines.append("}")
        return lines
    }

    // MARK: Outlets typed as a subclass

    /// Finds the views that an outlet declares as a subclass of the view's class in the document (a `FancyLabel?`
    /// outlet connected to a plain label): iOS's key-value coding puts the document's object in the outlet
    /// unchecked, and the app goes on using it; Swift can't hold it, so the view is made of the outlet's class
    /// instead, and the generator says so.
    func collectPromotions() {
        guard !options.uikitOnly, !options.index.isEmpty else { return }
        var byID: [String: IBNode] = [:]
        for n in doc.allNodes { if let id = n.attributes["id"] { byID[id] = n } }
        var found: [String: (type: SwiftIndex.TypeInfo, source: String, property: String, base: String)] = [:]
        for list in doc.allNodes where list.name == "connections" {
            guard let source = list.parent, let sourceClass = source.attributes["customClass"] else { continue }
            for c in list.children where c.name == "outlet" {
                guard let property = c.attributes["property"], let dest = c.attributes["destination"], let target = byID[dest],
                      let element = Self.viewClasses[target.name], !Self.ownViewKeys.contains(target.key ?? "") else { continue }
                guard case .found(let m, _) = options.index.member(property, ofClass: sourceClass, in: options.moduleName), !m.isFunction,
                      let declared = m.type else { continue }
                let base = target.attributes["customClass"] ?? element
                guard declared != base, let t = options.index.classType(named: declared, in: options.moduleName), !t.isGeneric,
                      isNameable(t), isSubclass(t, of: base) else { continue }
                if let other = found[dest] {
                    // Two outlets with different subclasses: the more derived one, when one derives from the other.
                    if isSubclass(t, of: other.type.name) { found[dest] = (t, sourceClass, property, base) }
                    else if !isSubclass(other.type, of: t.name) {
                        warn("outlets \(other.property) of \(other.source) and \(property) of \(sourceClass) need unrelated subclasses "
                             + "\(other.type.name) and \(t.name) of the same \(base); it's made as \(other.type.name)")
                    }
                    continue
                }
                found[dest] = (t, sourceClass, property, base)
            }
        }
        for (id, p) in found.sorted(by: { $0.key < $1.key }) {
            promotions[id] = p.type
            warn("outlet \(p.property) of \(p.source): \(p.base) promoted to \(p.type.name)")
        }
    }

    /// Keys of views a cell already has and that the document only describes (its style's labels and image view).
    static let ownViewKeys: Set<String> = ["textLabel", "detailTextLabel", "imageView"]

    /// Whether the generated code can name the class.
    func isNameable(_ t: SwiftIndex.TypeInfo) -> Bool {
        t.module == (options.moduleName ?? "") || t.isFramework || (options.visibleModules.contains(t.module) && t.access >= .public)
    }

    /// Whether `t` is `name` or inherits from it (as far as the index knows the chain).
    func isSubclass(_ t: SwiftIndex.TypeInfo, of name: String) -> Bool {
        var current = t
        var seen = Set<String>()
        while seen.insert(current.module + "." + current.name).inserted {
            if current.name == name || current.objcName == name { return true }
            if current.inherited == name { return true }
            guard let next = options.index.superclass(of: current), next.isClass else { return false }
            current = next
        }
        return false
    }

    // MARK: Connections

    /// Writes the outlets, actions and segues an object's `<connections>` hold, once every object they
    /// name is in this function.
    func connections(of node: IBNode, _ b: FunctionBody) {
        guard let list = node.child(named: "connections") else { return }
        if options.uikitOnly {
            // Only what UIKit itself provides: segues and gesture recognizers.
            for c in list.children where c.name == "segue" { _ = segueHandler?(c, node, b.refs[node.attributes["id"] ?? ""] ?? ObjectRef(expr: "nil"), b) }
            return
        }
        list.handled = true
        guard let sourceID = node.attributes["id"], let source = b.refs[sourceID] else { return }
        var collections: [String: [IBNode]] = [:]
        var collectionOrder: [String] = []
        for c in list.children where !emittedConnections.contains(ObjectIdentifier(c)) {
            switch c.name {
            case "outlet":
                guard let dest = c.attributes["destination"], let target = b.refs[dest] else { continue }
                c.handled = true
                c.ignore("property", "destination", "appends")
                emittedConnections.insert(ObjectIdentifier(c))
                guard let property = c.attributes["property"] else { continue }
                outlet(source, property, [target], b, sourceID: sourceID)
            case "outletCollection":
                guard let dest = c.attributes["destination"], b.refs[dest] != nil else { continue }
                let property = c.attributes["property"] ?? ""
                if collections[property] == nil { collectionOrder.append(property) }
                collections[property, default: []].append(c)
            case "action":
                guard let dest = c.attributes["destination"], let target = b.refs[dest] else { continue }
                c.handled = true
                emittedConnections.insert(ObjectIdentifier(c))
                action(c, from: node, source, to: target, b, targetID: dest)
            case "segue":
                if let handler = segueHandler, handler(c, node, source, b) {
                    c.handled = true
                    emittedConnections.insert(ObjectIdentifier(c))
                }
            default:
                break
            }
        }
        for property in collectionOrder {
            let items = collections[property]!
            for c in items {
                c.handled = true
                c.ignore("property", "destination", "collectionClass", "appends")
                emittedConnections.insert(ObjectIdentifier(c))
            }
            let targets = items.compactMap { b.refs[$0.attributes["destination"]!] }
            if property == "gestureRecognizers" {
                for t in targets { b.connections.append("\(source.expr)\(source.optional ? "?" : "").addGestureRecognizer(\(t.expr))") }
            } else {
                outlet(source, property, targets, b, collection: true, sourceID: sourceID)
            }
        }
    }

    func outlet(_ source: ObjectRef, _ property: String, _ targets: [ObjectRef], _ b: FunctionBody, collection: Bool = false,
                sourceID: String? = nil) {
        guard source.type != nil else {
            warn("an outlet '\(property)' of an object without a class can't be set; give File's Owner its class")
            return
        }
        let value = collection ? "[\(targets.map(\.expr).joined(separator: ", "))] as [Any]" : targets[0].expr
        switch reach(property, objectID: sourceID, type: source.type, setting: true) {
        case .direct:
            // Named in the warning a connection of the wrong class logs at run time.
            let where_ = "\((doc.path as NSString).lastPathComponent): outlet \(property) of \(source.type ?? "File's Owner")"
            b.connections.append("\(source.expr)\(source.optional ? "?" : "").\(property) = IBRuntime.cast(\(value), connection: \(SwiftValue.string(where_)))")
        case .keyValueCoding:
            b.connections.append("IBRuntime.setValue(\(value), forKey: \(SwiftValue.string(property)), of: \(source.expr))")
        case .leftOut(let reason):
            warn("the outlet '\(property)' is left out: \(reason)")
        }
    }

    func action(_ c: IBNode, from node: IBNode, _ source: ObjectRef, to target: ObjectRef, _ b: FunctionBody, targetID: String? = nil) {
        let selector = c.attr("selector") ?? ""
        c.ignore("destination")
        var events = ""
        if node.name != "barButtonItem" && Self.gestureClasses[node.name] == nil {
            let event = c.attr("eventType") ?? "primaryActionTriggered"
            events = ", for: .\(event)"
        }
        let targetExpr: String
        var call = "nil"
        if target.expr == "nil" {
            targetExpr = "nil"
        } else if target.type == nil {
            targetExpr = "\(target.expr) as AnyObject?"
        } else {
            targetExpr = target.expr
            let method = options.actions.method(for: selector)
            switch reach(method.baseName, objectID: targetID, type: target.type, setting: false) {
            case .direct:
                call = "{ [weak target = \(target.expr)] sender, event in target?.\(method.baseName)(\(Self.arguments(method))) }"
            case .keyValueCoding:
                call = "{ [weak target = \(target.expr)] sender, event in IBRuntime.perform(\(SwiftValue.string(selector)), on: target, sender: sender, event: event) }"
            case .leftOut(let reason):
                warn("the action '\(selector)' is left out: \(reason)")
                return
            }
        }
        b.connections.append("IBRuntime.connect(\(source.expr), action: \(SwiftValue.string(selector))\(events), to: \(targetExpr), call: \(call))")
    }

    /// The arguments an action method is called with in a connection's `call`.
    static func arguments(_ method: ActionSignatures.Method) -> String {
        method.labels.enumerated().map { i, label in
            (label.map { "\($0): " } ?? "") + (i == 0 ? "IBRuntime.cast(sender)" : "IBRuntime.event(event)")
        }.joined(separator: ", ")
    }

    // MARK: Bar items

    @discardableResult
    func buildBarButtonItem(_ n: IBNode, _ b: FunctionBody) -> String {
        n.handled = true
        let id = n.attr("id") ?? nextAnonymous()
        let v = SwiftValue.identifier(id)
        let cls = className(n, default: "UIBarButtonItem")
        if let sys = n.attr("systemItem"), let item = SwiftValue.systemItems[sys] {
            b.emit("let \(v) = \(cls)(barButtonSystemItem: .\(item), target: nil, action: nil)")
        } else {
            b.emit("let \(v) = \(cls)()")
        }
        register(n, id: id, v, cls, b)
        if let t = n.attr("title") { b.emit("\(v).title = \(text(t, id: id, property: "title"))") }
        let system = n.attr("catalog") == "system"
        if let i = n.attr("image") { b.emit("\(v).image = \(image(i, system: system))") }
        if let s = n.attr("style") { b.emit("\(v).style = .\(s == "bordered" ? "plain" : s)") }
        if let s = n.bool("enabled") { b.emit("\(v).isEnabled = \(s)") }
        if let s = n.attr("tag") { b.emit("\(v).tag = \(SwiftValue.number(s))") }
        if let s = n.attr("width") { b.emit("\(v).width = \(SwiftValue.number(s))") }
        for c in n.children {
            switch (c.name, c.key) {
            case ("color", "tintColor"?): b.emit("\(v).tintColor = \(color(c))")
            case ("imageReference", "image"?): b.emit("\(v).image = \(imageReference(c))")
            case ("accessibility", _): accessibility(c, v, b)
            default:
                if c.key == "customView", Self.viewClasses[c.name] != nil {
                    let cv = buildView(c, b)
                    b.emit("\(v).customView = \(cv)")
                }
            }
        }
        runtimeAttributes(n, v, b)
        return v
    }

    /// A navigation item: a controller's own (`existing`), or a new one for a navigation bar.
    @discardableResult
    func buildNavigationItem(_ n: IBNode, _ b: FunctionBody, existing: String?) -> String {
        n.handled = true
        let id = n.attr("id") ?? nextAnonymous()
        let v = SwiftValue.identifier(id)
        b.emit("let \(v) = \(existing ?? "UINavigationItem(title: \"\")")")
        b.refs[id] = ObjectRef(expr: v, type: "UINavigationItem")
        b.built.append(n)
        if let t = n.attr("title") { b.emit("\(v).title = \(text(t, id: id, property: "title"))") }
        if let t = n.attr("prompt") { b.emit("\(v).prompt = \(text(t, id: id, property: "prompt"))") }
        if let t = n.attr("backButtonTitle") { b.emit("\(v).backButtonTitle = \(text(t, id: id, property: "backButtonTitle"))") }
        if let s = n.attr("largeTitleDisplayMode") { b.emit("\(v).largeTitleDisplayMode = .\(s)") }
        if let s = n.attr("style") { b.emit("\(v).style = .\(s)") }
        if let s = n.bool("hidesBackButton") { b.emit("\(v).hidesBackButton = \(s)") }
        if let s = n.bool("leftItemsSupplementBackButton") { b.emit("\(v).leftItemsSupplementBackButton = \(s)") }
        for c in n.children {
            switch (c.name, c.key) {
            case ("barButtonItem", let key?) where ["leftBarButtonItem", "rightBarButtonItem", "backBarButtonItem"].contains(key):
                let item = buildBarButtonItem(c, b)
                b.emit("\(v).\(key) = \(item)")
            case ("leftBarButtonItems", _), ("rightBarButtonItems", _):
                c.handled = true
                let items = c.children.compactMap { buildObject($0, b) }
                b.emit("\(v).\(c.name) = [\(items.joined(separator: ", "))]")
            default:
                if c.key == "titleView", Self.viewClasses[c.name] != nil {
                    let tv = buildView(c, b)
                    b.emit("\(v).titleView = \(tv)")
                }
            }
        }
        return v
    }

    func buildTabBarItem(_ n: IBNode, _ b: FunctionBody) -> String {
        n.handled = true
        let id = n.attr("id") ?? nextAnonymous()
        let v = SwiftValue.identifier(id)
        let cls = className(n, default: "UITabBarItem")
        let tag = SwiftValue.number(n.attr("tag") ?? "0")
        if let sys = n.attr("systemItem") {
            b.emit("let \(v) = \(cls)(tabBarSystemItem: .\(sys), tag: \(tag))")
        } else {
            let title = n.attr("title").map { text($0, id: id, property: "title") } ?? "nil"
            let system = n.attr("catalog") == "system"
            let img = n.attr("image").map { image($0, system: system) } ?? "nil"
            let selected = n.attr("selectedImage").map { image($0, system: system) } ?? "nil"
            b.emit("let \(v) = \(cls)(title: \(title), image: \(img), selectedImage: \(selected))")
            if tag != "0" { b.emit("\(v).tag = \(tag)") }
        }
        if let s = n.attr("badgeValue") { b.emit("\(v).badgeValue = \(SwiftValue.string(s))") }
        b.refs[id] = ObjectRef(expr: v, type: cls)
        b.built.append(n)
        return v
    }

    // MARK: Prototype cells

    /// A table or collection view's prototype cell (or a flow layout's header or footer): its own function,
    /// which the view calls each time it makes one.
    func prototype(_ cell: IBNode, table: String, _ b: FunctionBody) {
        cell.handled = true
        guard let reuse = cell.attributes["reuseIdentifier"] else {
            warn("a prototype cell has no reuse identifier; it's left out")
            buildDiscarded(cell)
            return
        }
        let pb = FunctionBody()
        for (k, r) in owner.refs { pb.refs[k] = r }
        let v = buildView(cell, pb)
        let name = SwiftValue.identifier(cell.attributes["id"] ?? nextAnonymous(), prefix: "prototype_")
        let cls = Self.viewClasses[cell.name] ?? "UIView"
        let returnType = cell.name == "tableViewCell" ? "UITableViewCell" : cell.name == "collectionViewCell" ? "UICollectionViewCell" : "UICollectionReusableView"
        _ = cls
        functions.append(function("static func \(name)(_ loader: IBDocumentLoader) -> \(returnType) {", prologue: owner.prologue, pb,
                                  epilogue: ["return \(v)"]))
        let ownerArg = owner.callerExpr
        let kindArg: String
        switch cell.key {
        case "sectionHeaderView": kindArg = "kind: UICollectionView.elementKindSectionHeader, "
        case "sectionFooterView": kindArg = "kind: UICollectionView.elementKindSectionFooter, "
        default: kindArg = ""
        }
        b.late.append("IBRuntime.registerPrototype(\(table), \(kindArg)reuseIdentifier: \(SwiftValue.string(reuse)), loader: loader, owner: \(ownerArg)) { \(name)($0) }")
    }

    /// Builds an element into a throwaway function, only so the coverage report sees what it holds.
    func buildDiscarded(_ n: IBNode) {
        let tb = FunctionBody()
        _ = buildObject(n, tb)
    }
}
