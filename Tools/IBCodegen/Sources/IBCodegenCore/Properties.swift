import Foundation

extension DocumentGenerator {
    // MARK: Values

    func rect(_ n: IBNode) -> String {
        n.handled = true
        return "CGRect(x: \(SwiftValue.number(n.attr("x"))), y: \(SwiftValue.number(n.attr("y"))), width: \(SwiftValue.number(n.attr("width"))), height: \(SwiftValue.number(n.attr("height"))))"
    }

    func size(_ n: IBNode) -> String {
        n.handled = true
        return "CGSize(width: \(SwiftValue.number(n.attr("width"))), height: \(SwiftValue.number(n.attr("height"))))"
    }

    func point(_ n: IBNode) -> String {
        n.handled = true
        return "CGPoint(x: \(SwiftValue.number(n.attr("x"))), y: \(SwiftValue.number(n.attr("y"))))"
    }

    /// `<inset minX minY maxX maxY>` as `UIEdgeInsets`.
    func insets(_ n: IBNode) -> String {
        n.handled = true
        return "UIEdgeInsets(top: \(SwiftValue.number(n.attr("minY"))), left: \(SwiftValue.number(n.attr("minX"))), bottom: \(SwiftValue.number(n.attr("maxY"))), right: \(SwiftValue.number(n.attr("maxX"))))"
    }

    func edgeInsets(_ n: IBNode) -> String {
        n.handled = true
        return "UIEdgeInsets(top: \(SwiftValue.number(n.attr("top"))), left: \(SwiftValue.number(n.attr("left"))), bottom: \(SwiftValue.number(n.attr("bottom"))), right: \(SwiftValue.number(n.attr("right"))))"
    }

    func directionalInsets(_ n: IBNode) -> String {
        n.handled = true
        return "NSDirectionalEdgeInsets(top: \(SwiftValue.number(n.attr("top"))), leading: \(SwiftValue.number(n.attr("leading"))), bottom: \(SwiftValue.number(n.attr("bottom"))), trailing: \(SwiftValue.number(n.attr("trailing"))))"
    }

    /// A `<color>` as a `UIColor` expression.
    func color(_ n: IBNode) -> String {
        n.handled = true
        n.ignore("colorSpace", "customColorSpace", "cocoaTouchSystemColor")
        if let name = n.attr("name") {
            let fallback = doc.namedColors[name].map { rawColor($0) } ?? "nil"
            return "loader.color(named: \(SwiftValue.string(name)), fallback: \(fallback))"
        }
        if let system = n.attr("systemColor") ?? n.attributes["cocoaTouchSystemColor"] {
            return systemColor(system)
        }
        return rawColor(n)
    }

    private func rawColor(_ n: IBNode) -> String {
        n.handled = true
        n.ignore("colorSpace", "customColorSpace")
        if let system = n.attributes["systemColor"] ?? n.attributes["cocoaTouchSystemColor"] {
            n.ignore("systemColor", "cocoaTouchSystemColor")
            return systemColor(system)
        }
        let alpha = SwiftValue.number(n.attr("alpha") ?? "1")
        if let white = n.attr("white") {
            return "UIColor(white: \(SwiftValue.number(white)), alpha: \(alpha))"
        }
        let r = SwiftValue.number(n.attr("red")), g = SwiftValue.number(n.attr("green")), bl = SwiftValue.number(n.attr("blue"))
        if n.attributes["customColorSpace"] == "displayP3" {
            return "UIColor(displayP3Red: \(r), green: \(g), blue: \(bl), alpha: \(alpha))"
        }
        return "UIColor(red: \(r), green: \(g), blue: \(bl), alpha: \(alpha))"
    }

    /// "systemBackgroundColor" -> `UIColor.systemBackground`.
    func systemColor(_ name: String) -> String {
        var n = name
        if n.hasSuffix("Color") { n.removeLast(5) }
        if n == "tint" { return "UIColor.tintColor" }
        if n == "clear" || n == "black" || n == "white" || n == "gray" || n == "red" || n == "green" || n == "blue" ||
            n == "cyan" || n == "yellow" || n == "magenta" || n == "orange" || n == "purple" || n == "brown" ||
            n == "darkGray" || n == "lightGray" {
            return "UIColor.\(n)"
        }
        return "UIColor.\(n)"
    }

    /// A `<fontDescription>` as a `UIFont` expression.
    func font(_ n: IBNode) -> String {
        n.handled = true
        let size = SwiftValue.number(n.attr("pointSize") ?? "17")
        n.ignore("family")
        if let style = n.attr("style"), let textStyle = SwiftValue.textStyles[style] {
            n.ignore("type")
            return "UIFont.preferredFont(forTextStyle: .\(textStyle))"
        }
        if let name = n.attr("name") {
            n.ignore("type")
            return "(UIFont(name: \(SwiftValue.string(name)), size: \(size)) ?? UIFont.systemFont(ofSize: \(size)))"
        }
        switch n.attributes["type"] {
        case "boldSystem": return "UIFont.boldSystemFont(ofSize: \(size))"
        case "italicSystem": return "UIFont.italicSystemFont(ofSize: \(size))"
        default:
            if let weight = n.attr("weight") { return "UIFont.systemFont(ofSize: \(size), weight: .\(weight))" }
            return "UIFont.systemFont(ofSize: \(size))"
        }
    }

    /// An image by name: an SF Symbol when the document says so, else from the app's assets.
    func image(_ name: String, system: Bool = false) -> String {
        if system || doc.systemImages.contains(name) {
            return "UIImage(systemName: \(SwiftValue.string(name)))"
        }
        return "loader.image(named: \(SwiftValue.string(name)))"
    }

    /// `<imageReference key="image" image="star" catalog="system" .../>`.
    func imageReference(_ n: IBNode) -> String {
        n.handled = true
        n.ignore("symbolScale", "renderingMode", "variableValue")
        let name = n.attr("image") ?? ""
        var expr = image(name, system: n.attr("catalog") == "system")
        if let mode = n.attributes["renderingMode"], ["template", "original"].contains(mode) {
            expr = "\(expr)?.withRenderingMode(.always\(mode == "template" ? "Template" : "Original"))"
        }
        return expr
    }

    // MARK: Properties every view has

    func viewProperties(_ n: IBNode, _ v: String, _ b: FunctionBody) {
        let start = b.objects.count
        defer { leaveOutUnavailable(since: start, on: v, type: n.attributes["id"].flatMap { b.refs[$0]?.type }, b) }
        if let s = n.attr("contentMode") { b.emit("\(v).contentMode = .\(s.prefix(1).lowercased() + s.dropFirst())") }
        if let s = n.attr("semanticContentAttribute") { b.emit("\(v).semanticContentAttribute = .\(s)") }
        let bools: [(String, String)] = [
            ("clipsSubviews", "clipsToBounds"), ("userInteractionEnabled", "isUserInteractionEnabled"),
            ("multipleTouchEnabled", "isMultipleTouchEnabled"), ("opaque", "isOpaque"), ("hidden", "isHidden"),
            ("exclusiveTouch", "isExclusiveTouch"), ("insetsLayoutMarginsFromSafeArea", "insetsLayoutMarginsFromSafeArea"),
            ("preservesSuperviewLayoutMargins", "preservesSuperviewLayoutMargins"), ("clearsContextBeforeDrawing", "clearsContextBeforeDrawing"),
            ("autoresizesSubviews", "autoresizesSubviews"),
        ]
        for (attr, prop) in bools { if let s = n.bool(attr) { b.emit("\(v).\(prop) = \(s)") } }
        if let s = n.bool("translatesAutoresizingMaskIntoConstraints") { b.emit("\(v).translatesAutoresizingMaskIntoConstraints = \(s)") }
        if let s = n.attr("alpha") { b.emit("\(v).alpha = \(SwiftValue.number(s))") }
        if let s = n.attr("tag") { b.emit("\(v).tag = \(SwiftValue.number(s))") }
        if let s = n.attr("restorationIdentifier") { b.emit("\(v).restorationIdentifier = \(SwiftValue.string(s))") }
        for (attr, axis, kind) in [("horizontalHuggingPriority", "horizontal", "Hugging"), ("verticalHuggingPriority", "vertical", "Hugging"),
                                   ("horizontalCompressionResistancePriority", "horizontal", "CompressionResistance"),
                                   ("verticalCompressionResistancePriority", "vertical", "CompressionResistance")] {
            if let s = n.attr(attr) {
                b.emit("\(v).setContent\(kind)Priority(UILayoutPriority(rawValue: \(SwiftValue.number(s))), for: .\(axis))")
            }
        }

        // Elements every view can hold.
        for c in n.children {
            switch (c.name, c.key) {
            case ("rect", "frame"?):
                b.emit("\(v).frame = \(rect(c))")
            case ("autoresizingMask", _):
                c.handled = true
                let flags = [("flexibleMinX", "flexibleLeftMargin"), ("widthSizable", "flexibleWidth"), ("flexibleMaxX", "flexibleRightMargin"),
                             ("flexibleMinY", "flexibleTopMargin"), ("heightSizable", "flexibleHeight"), ("flexibleMaxY", "flexibleBottomMargin")]
                    .filter { c.bool($0.0) == true }.map { "." + $0.1 }
                b.emit("\(v).autoresizingMask = [\(flags.joined(separator: ", "))]")
            case ("color", "backgroundColor"?), ("color", "tintColor"?):
                b.emit("\(v).\(c.key!) = \(color(c))")
            case ("nil", "backgroundColor"?):
                c.handled = true
                b.emit("\(v).backgroundColor = nil")
            case ("edgeInsets", "layoutMargins"?):
                b.emit("\(v).layoutMargins = \(edgeInsets(c))")
            case ("directionalEdgeInsets", "directionalLayoutMargins"?):
                b.emit("\(v).directionalLayoutMargins = \(directionalInsets(c))")
            case ("accessibility", _):
                accessibility(c, v, b)
            case ("userDefinedRuntimeAttributes", _):
                break  // after the element's own properties, as iOS sets them last
            default: break
            }
        }
        typeProperties(n, v, b)
        runtimeAttributes(n, v, b)
    }

    // MARK: Accessibility

    func accessibility(_ c: IBNode, _ v: String, _ b: FunctionBody) {
        c.handled = true
        let id = c.parent?.attributes["id"]
        if let s = c.attr("label") { b.emit("\(v).accessibilityLabel = \(text(s, id: id, property: "accessibilityLabel"))") }
        if let s = c.attr("hint") { b.emit("\(v).accessibilityHint = \(text(s, id: id, property: "accessibilityHint"))") }
        if let s = c.attr("value") { b.emit("\(v).accessibilityValue = \(SwiftValue.string(s))") }
        if let s = c.attr("identifier") { b.emit("\(v).accessibilityIdentifier = \(SwiftValue.string(s))") }
        if let s = c.bool("isElement") { b.emit("\(v).isAccessibilityElement = \(s)") }
        for d in c.children {
            switch (d.name, d.key) {
            case ("bool", "isElement"?):
                d.handled = true
                b.emit("\(v).isAccessibilityElement = \(d.attr("value") == "YES")")
            case ("accessibilityTraits", _):
                d.handled = true
                let traits = d.attributes.keys.sorted().compactMap { k -> String? in
                    guard k != "key", d.bool(k) == true, let t = SwiftValue.accessibilityTraits[k] else { return nil }
                    return "." + t
                }
                d.consumed.insert("key")
                b.emit("\(v).accessibilityTraits = [\(traits.joined(separator: ", "))]")
            default: break
            }
        }
    }

    // MARK: User-defined runtime attributes

    /// Interface Builder sets these with key-value coding; here they're plain assignments, so each key path
    /// must name a settable Swift property (an `@IBInspectable` one usually is). Where the index shows that
    /// key-value coding can't set it on iOS, which logs that and goes on, it's left out.
    func runtimeAttributes(_ n: IBNode, _ v: String, _ b: FunctionBody) {
        guard let list = n.child(named: "userDefinedRuntimeAttributes"), !options.uikitOnly else { return }
        list.handled = true
        let objectType = n.attributes["id"].flatMap { b.refs[$0]?.type }
        for a in list.children(named: "userDefinedRuntimeAttribute") {
            guard var keyPath = a.attr("keyPath") else { continue }
            a.handled = true
            var way = reach(keyPath: keyPath, objectID: n.attributes["id"], type: objectType)
            // On iOS a view answers key-value coding for "cornerRadius" (which no UIView property declares) with
            // its layer's corner radius; a class of the app's own with a property of that name keeps it.
            if keyPath == "cornerRadius", Self.viewClasses[n.name] != nil {
                let leftOut: Bool
                if case .leftOut = way { leftOut = true } else { leftOut = false }
                if leftOut || n.attributes["customClass"] == nil {
                    keyPath = "layer.cornerRadius"
                    way = .direct
                }
            }
            if case .leftOut(let reason) = way {
                a.consumed.formUnion(a.attributes.keys)
                for d in a.subtree { d.handled = true; d.consumed.formUnion(d.attributes.keys) }
                warn("the runtime attribute '\(keyPath)' is left out: \(reason)")
                continue
            }
            let type = a.attr("type") ?? "string"
            let target = "\(v).\(keyPath)"
            let valueChild = a.children.first { $0.key == "value" }
            var value: String?
            switch type {
            case "string", "localizedString":
                if let s = a.attr("value") ?? valueChild?.attr("value") {
                    valueChild?.handled = true
                    value = SwiftValue.string(s)
                }
            case "number":
                if let s = a.attr("value") ?? valueChild?.attr("value") {
                    valueChild?.handled = true
                    value = SwiftValue.number(s)
                }
            case "boolean":
                value = (a.attr("value") ?? "NO") == "YES" ? "true" : "false"
            case "color":
                if let c = valueChild, c.name == "color" {
                    value = color(c)
                    // CALayer's colors are CGColors; key-value coding converted a UIColor on iOS.
                    if keyPath.hasPrefix("layer.") { value! += ".cgColor" }
                }
            case "image":
                if let s = a.attr("value") { value = image(s) }
            case "point": if let c = valueChild { value = point(c) }
            case "size": if let c = valueChild { value = size(c) }
            case "rect": if let c = valueChild { value = rect(c) }
            case "range":
                if let c = valueChild {
                    c.handled = true
                    value = "NSRange(location: \(SwiftValue.number(c.attr("location"))), length: \(SwiftValue.number(c.attr("length"))))"
                }
            case "nil":
                value = "nil"
            default: break
            }
            guard let value else {
                a.handled = false
                warn("the runtime attribute '\(keyPath)' of type \(type) isn't supported")
                continue
            }
            if way == .keyValueCoding {
                b.emit("IBRuntime.setValue(\(value), forKey: \(SwiftValue.string(keyPath)), of: \(v))")
            } else {
                b.emit("\(target) = \(value)")
            }
        }
    }

    /// How the generated code sets a runtime attribute's key path. Where the index shows that key-value coding
    /// can't set it on iOS, which logs that and goes on, it's left out.
    func reach(keyPath: String, objectID: String?, type: String?) -> Reach {
        let parts = keyPath.split(separator: ".").map(String.init)
        guard let first = parts.first else { return .direct }
        let way = reach(first, objectID: objectID, type: type, setting: parts.count == 1, keyValueCoded: true)
        guard parts.count > 1, way == .direct, let type else {
            return way == .keyValueCoding && parts.count > 1
                ? .leftOut("'\(first)' is another module's, and only a single key can be set by name") : way
        }
        // Down the key path, through the declared types of the properties it names.
        guard case .found(let m, _) = options.index.member(first, ofClass: type, in: options.moduleName) else { return .direct }
        var current = m.type
        for (i, part) in parts.enumerated().dropFirst() {
            guard let cls = current else { return .direct }
            let next = reach(part, objectID: nil, type: cls, setting: i == parts.count - 1, keyValueCoded: true)
            if next != .direct { return next == .keyValueCoding ? .leftOut("'\(part)' of \(cls) isn't public") : next }
            guard case .found(let m, _) = options.index.member(part, ofClass: cls, in: options.moduleName) else { return .direct }
            current = m.type
        }
        return .direct
    }

    // MARK: Constraints

    func constraint(_ c: IBNode, in v: String, _ b: FunctionBody) {
        c.handled = true
        let id = c.attr("id") ?? nextAnonymous()
        if c.bool("placeholder") == true || excludedConstraints.contains(id) {
            // Interface Builder removes placeholder constraints at build time; excluded ones belong to other size classes.
            c.consumed.formUnion(c.attributes.keys)
            return
        }
        let cv = SwiftValue.identifier(id, prefix: "c_")
        let firstID = c.attr("firstItem")
        let secondID = c.attr("secondItem")
        var firstAttr = SwiftValue.layoutAttribute(c.attr("firstAttribute") ?? "")
        var secondAttr = SwiftValue.layoutAttribute(c.attr("secondAttribute") ?? "")
        func item(_ id: String?, _ attr: inout String) -> String? {
            guard let id else { return nil }
            guard let ref = b.refs[id] else { return "<missing \(id)>" }
            if let legacy = ref.legacyGuide {
                // A controller's top layout guide runs from its view's top to the safe area's top; the
                // bottom one from the safe area's bottom to the view's.
                if legacy.top {
                    if attr == "top" { return legacy.view }
                    if attr == "bottom" { attr = "top" }
                } else {
                    if attr == "bottom" { return legacy.view }
                    if attr == "top" { attr = "bottom" }
                }
                return "\(legacy.view).safeAreaLayoutGuide"
            }
            return ref.expr
        }
        var holder = v
        var first = item(firstID, &firstAttr) ?? v
        var second = item(secondID, &secondAttr)
        if let content = cellContentView(holding: c, firstID: firstID, secondID: secondID, cell: v, b) {
            // A cell's constraint between the cell and a view in its content view (a legacy document's): the
            // content view always has the cell's bounds, so it's written between the content view and the view,
            // and held by the content view, where sizing the content view (`systemLayoutSizeFitting`) finds it.
            if firstID == nil || firstID == c.parent?.parent?.attributes["id"] { first = content } else { second = content }
            holder = content
        }
        if first.hasPrefix("<missing") || second?.hasPrefix("<missing") == true {
            warn("constraint \(id) refers to an object that isn't built; it's left out")
            return
        }
        let relation = c.attr("relation") ?? "equal"
        var expr = "NSLayoutConstraint(item: \(first), attribute: .\(firstAttr), relatedBy: .\(relation), "
        if let second {
            expr += "toItem: \(second), attribute: .\(secondAttr), "
        } else {
            expr += "toItem: nil, attribute: .notAnAttribute, "
        }
        expr += "multiplier: \(SwiftValue.multiplier(c.attr("multiplier"))), constant: \(SwiftValue.number(c.attr("constant") ?? "0")))"
        b.constraints.append("let \(cv) = \(expr)")
        if let p = c.attr("priority"), p != "1000" { b.constraints.append("\(cv).priority = UILayoutPriority(rawValue: \(SwiftValue.number(p)))") }
        if let ident = c.attr("identifier") { b.constraints.append("\(cv).identifier = \(SwiftValue.string(ident))") }
        if c.bool("active") == false {
            b.constraints.append("_ = \(cv)")
        } else {
            b.constraints.append("\(holder).addConstraint(\(cv))")
        }
        b.refs[id] = ObjectRef(expr: cv, type: "NSLayoutConstraint")
        b.built.append(c)
    }

    /// The content view a cell's constraint is moved to: for a constraint a table or collection view cell holds
    /// between itself and a view inside its content view.
    func cellContentView(holding c: IBNode, firstID: String?, secondID: String?, cell v: String, _ b: FunctionBody) -> String? {
        guard let cell = c.parent?.parent, ["collectionViewCell", "tableViewCell"].contains(cell.name),
              let content = cell.child(key: "contentView"), let cellID = cell.attributes["id"], let secondID else { return nil }
        let inside = Set(content.descendants.compactMap { $0.attributes["id"] })
        let firstIsCell = firstID == nil || firstID == cellID
        guard (firstIsCell && inside.contains(secondID)) || (secondID == cellID && firstID.map(inside.contains) == true) else { return nil }
        if let contentID = content.attributes["id"], let ref = b.refs[contentID] { return ref.expr }
        return "\(v).contentView"
    }
}
