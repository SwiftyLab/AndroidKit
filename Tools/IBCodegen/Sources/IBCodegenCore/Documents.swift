import Foundation

extension DocumentGenerator {
    // MARK: Nibs

    /// A xib becomes `instantiate(_:)`, which builds its top-level objects for `UINib.instantiate(withOwner:)`.
    func generateXib() {
        guard let objects = doc.objects else {
            warn("the document has no objects")
            return
        }
        objects.handled = true
        let b = FunctionBody()
        var prologue: [String] = []
        var placeholders: [IBNode] = []
        for p in objects.children(named: "placeholder") {
            p.handled = true
            placeholders.append(p)
            let id = p.attr("id") ?? nextAnonymous()
            switch p.attr("placeholderIdentifier") {
            case "IBFilesOwner":
                if p.attributes["customClass"] != nil {
                    let cls = className(p, default: "NSObject")
                    prologue.append("let owner = loader.owner as? \(cls)")
                    b.refs[id] = ObjectRef(expr: "owner", type: cls, optional: true)
                } else {
                    b.refs[id] = ObjectRef(expr: "loader.owner", type: nil, optional: true)
                }
            case "IBFirstResponder":
                p.ignore("customClass")
                b.refs[id] = ObjectRef(expr: "nil", type: nil)
            case let identifier?:
                let v = SwiftValue.identifier(id, prefix: "external_")
                let cls = p.attributes["customClass"].map { _ in className(p, default: "NSObject") }
                prologue.append("let \(v) = loader.externalObject(\(SwiftValue.string(identifier)))\(cls.map { " as? \($0)" } ?? "")")
                b.refs[id] = ObjectRef(expr: v, type: cls, optional: true)
            case nil:
                break
            }
        }
        owner = OwnerContext(prologue: prologue, refs: b.refs, callerExpr: b.refs["-1"]?.expr == "owner" ? "owner" : "loader.owner as AnyObject?")
        var top: [String] = []
        for o in objects.children where o.name != "placeholder" {
            if let v = buildObject(o, b) { top.append(v) }
        }
        functions.append(function("static func instantiate(_ loader: IBDocumentLoader) -> [Any] {", prologue: prologue, b, sources: placeholders,
                                  epilogue: ["return [\(top.joined(separator: ", "))]"]))
        registration.append("UINib.register(name: \(SwiftValue.string(doc.name)), bundle: \(bundleArgument)) { instantiate($0) }")
    }

    // MARK: Storyboards

    static let controllerClasses: [String: String] = [
        "viewController": "UIViewController", "tableViewController": "UITableViewController",
        "collectionViewController": "UICollectionViewController", "navigationController": "UINavigationController",
        "tabBarController": "UITabBarController", "pageViewController": "UIPageViewController",
        "splitViewController": "UISplitViewController", "avPlayerViewController": "AVPlayerViewController",
        "glkViewController": "GLKViewController", "hostingController": "UIHostingController",
    ]

    struct Reference {
        var storyboard: String?
        var identifier: String?
    }

    /// A storyboard becomes a registration of its scenes and segues, and for each scene a function that sets
    /// up the controller and one that builds its view when it loads.
    func generateStoryboard() {
        var keys: [String: String] = [:]
        var references: [String: Reference] = [:]
        var controllers: [(scene: IBNode, controller: IBNode)] = []
        doc.root.child(named: "scenes")?.handled = true
        for scene in doc.scenes {
            scene.handled = true
            guard let objects = scene.child(named: "objects") else { continue }
            objects.handled = true
            for o in objects.children {
                if o.name == "placeholder" {
                    o.handled = true
                    o.ignore("placeholderIdentifier", "customClass")
                } else if o.name == "viewControllerPlaceholder" {
                    o.handled = true
                    references[o.attr("id") ?? ""] = Reference(storyboard: o.attr("storyboardName"), identifier: o.attr("referencedIdentifier"))
                    o.ignore("bundleIdentifier")
                    if o.attributes["bundleIdentifier"] != nil { warn("storyboard references to other bundles look in the referencing storyboard's bundle") }
                } else if Self.controllerClasses[o.name] != nil {
                    let id = o.attributes["id"] ?? nextAnonymous()
                    keys[id] = o.attributes["storyboardIdentifier"] ?? "IB-\(id)"
                    controllers.append((scene, o))
                }
            }
        }

        var lines: [String] = []
        // Segues register on their source scene.
        var segueLines: [String] = []
        func destination(_ segue: IBNode, from sourceClass: String) -> String? {
            guard let dest = segue.attr("destination") else { return nil }
            if let key = keys[dest] {
                if let selector = segue.attr("destinationCreationSelector"), !self.options.uikitOnly {
                    let method = options.actions.method(for: selector)
                    let label = method.labels.first.flatMap { $0 }.map { "\($0): " } ?? ""
                    return ".scene(\(SwiftValue.string(key)), creator: { source, coder in (source as? \(sourceClass))?.\(method.baseName)(\(label)coder) })"
                }
                return ".scene(\(SwiftValue.string(key)))"
            }
            if let r = references[dest] {
                return ".reference(storyboard: \(r.storyboard.map(SwiftValue.string) ?? "nil"), identifier: \(r.identifier.map(SwiftValue.string) ?? "nil"))"
            }
            warn("a segue's destination \(dest) isn't a scene of the storyboard; it's left out")
            return nil
        }

        for (scene, vcNode) in controllers {
            let id = vcNode.attributes["id"]!
            let key = keys[id]!
            vcNode.handled = true
            let cls = className(vcNode, default: Self.controllerClasses[vcNode.name]!)
            if vcNode.name == "hostingController" && (vcNode.attributes["customClass"] == nil || options.uikitOnly) {
                warn("SwiftUI hosting controllers aren't supported; the scene is left out")
                continue
            }
            if let framework = ["AVPlayerViewController": "AVKit", "GLKViewController": "GLKit", "UIHostingController": "SwiftUI"][Self.controllerClasses[vcNode.name]!],
               vcNode.attributes["customClass"] == nil {
                imports.insert(framework)
            }
            let isPublic = vcNode.attr("storyboardIdentifier") != nil
            let fn = SwiftValue.identifier(id, prefix: "")
            let coder = sceneCoderValues(vcNode).map { "coderValues: \($0), " } ?? ""
            lines.append("board.scene(\(SwiftValue.string(key)), isStoryboardIdentifier: \(isPublic), \(coder)make: { \(makeCall(vcNode, cls, "$0")) }, configure: { configure_\(fn)($0) })")

            // Segues from the controller and anything in its scene.
            let sceneSegues = scene.descendants.filter { $0.name == "segue" && $0.parent?.name == "connections" }
            for s in sceneSegues {
                let kind = s.attributes["kind"]
                if kind == "embed" || kind == "relationship" { continue }
                s.handled = true
                let segueID = s.attr("id") ?? nextAnonymous()
                let identifier = s.attr("identifier")
                let segueKey = identifier ?? "IB-\(segueID)"
                // A segue from a control or bar item starts when it's tapped (see segueHandler); one from the
                // controller only when performSegue names it.
                if kind == "unwind" {
                    let action = s.attr("unwindAction") ?? ""
                    segueLines.append("board.segue(\(identifier.map(SwiftValue.string) ?? "nil"), key: \(SwiftValue.string(segueKey)), from: \(SwiftValue.string(key)), kind: .show, destination: .unwind(\(SwiftValue.string(action))))")
                    s.ignore("kind", "destination")
                    continue
                }
                guard let dest = destination(s, from: cls) else { s.handled = false; continue }
                segueLines.append("board.segue(\(identifier.map(SwiftValue.string) ?? "nil"), key: \(SwiftValue.string(segueKey)), from: \(SwiftValue.string(key)), kind: \(segueKind(s)), destination: \(dest))")
            }

            generateScene(scene, vcNode, cls: cls, fn: fn, keys: keys, references: references, destination: destination)
        }

        let initial = doc.root.attr("initialViewController").flatMap { keys[$0] }
        registration.append("UIStoryboard.register(name: \(SwiftValue.string(doc.name)), bundle: \(bundleArgument), initialViewControllerIdentifier: \(initial.map(SwiftValue.string) ?? "nil")) { board in")
        registration += (lines + segueLines).map { "    " + $0 }
        registration.append("}")
    }

    /// `UIStoryboardSegue.Kind` for a segue.
    func segueKind(_ s: IBNode) -> String {
        let kind = s.attr("kind") ?? "show"
        s.ignore("destination", "id")
        switch kind {
        case "show", "push": return ".show"
        case "showDetail", "replace": return ".showDetail"
        case "presentation", "modal":
            let style = s.attr("modalPresentationStyle").flatMap { SwiftValue.presentationStyles.contains($0) ? $0 : nil }
            let transition = s.attr("modalTransitionStyle").flatMap { SwiftValue.transitionStyles.contains($0) ? $0 : nil }
            let animated = s.attr("animates") != "NO"
            return "IBRuntime.presentation(style: \(style.map { "." + $0 } ?? "nil"), transition: \(transition.map { "." + $0 } ?? "nil"), animated: \(animated))"
        case "popoverPresentation":
            s.ignore("popoverAnchorView", "popoverAnchorBarButtonItem")
            if let arrows = s.child(named: "popoverArrowDirection") { arrows.handled = true; arrows.consumed.formUnion(arrows.attributes.keys) }
            return ".popover"
        case "custom":
            if s.attributes["customClass"] != nil {
                let cls = className(s, default: "UIStoryboardSegue")
                return ".custom { \(cls)(identifier: $0.identifier, source: $0.source, destination: $0.destination).perform() }"
            }
            return ".show"
        default:
            warn("segues of kind '\(kind)' aren't supported; it shows its destination instead")
            return ".show"
        }
    }

    /// The scene's `configure_` and `view_` functions.
    func generateScene(_ scene: IBNode, _ vcNode: IBNode, cls: String, fn: String, keys: [String: String], references: [String: Reference],
                       destination: @escaping (IBNode, String) -> String?) {
        let vcID = vcNode.attributes["id"]!
        let vcRef = ObjectRef(expr: "vc", type: cls)

        // Segues from controls and bar items start when they're tapped; embed segues run as the view loads.
        var embeds: [String] = []
        segueHandler = { [unowned self] segue, from, source, b in
            let kind = segue.attributes["kind"]
            if kind == "relationship" { return false }
            if kind == "embed" {
                segue.handled = true
                segue.ignore("kind", "destination", "id")
                let identifier = segue.attr("identifier")
                guard let dest = destination(segue, cls) else { return true }
                embeds.append("IBRuntime.embed(\(dest), identifier: \(identifier.map(SwiftValue.string) ?? "nil"), in: \(source.expr), from: vc)")
                return true
            }
            guard from !== vcNode else { return true }  // registered; performSegue starts it
            let key = segue.attributes["identifier"] ?? "IB-\(segue.attributes["id"] ?? "")"
            b.connections.append("IBRuntime.connectSegue(\(source.expr), key: \(SwiftValue.string(key)), from: vc)")
            return true
        }
        defer { segueHandler = nil }

        // configure_: the controller's own properties, items and relationships.
        var base: [String: ObjectRef] = [vcID: vcRef]
        for p in scene.descendants where p.name == "placeholder" && p.attributes["placeholderIdentifier"] == "IBFirstResponder" {
            p.handled = true
            p.ignore("placeholderIdentifier", "customClass")
            base[p.attributes["id"] ?? ""] = ObjectRef(expr: "nil", type: nil)
        }
        let cb = FunctionBody()
        cb.refs = base
        for e in scene.descendants where e.name == "exit" { e.handled = true }
        let controllerStart = cb.objects.count
        controllerProperties(vcNode, cb)
        leaveOutUnavailable(since: controllerStart, on: "vc", type: vcRef.type, cb)
        var relationships: [String: [String]] = [:]
        for s in vcNode.child(named: "connections")?.children(named: "segue") ?? [] where s.attributes["kind"] == "relationship" {
            s.handled = true
            s.ignore("kind", "destination", "id")
            guard let rel = s.attr("relationship"), let d = destination(s, cls) else { continue }
            relationships[rel, default: []].append(d)
        }
        for rel in relationships.keys.sorted() {
            cb.late.append("IBRuntime.setRelationship(\(SwiftValue.string(rel)), of: vc, to: [\(relationships[rel]!.joined(separator: ", "))])")
        }

        // view_: the root view and the scene's other objects.
        let rootNode = vcNode.children.first { $0.key == "view" && Self.viewClasses[$0.name] != nil }
        let vb = FunctionBody()
        vb.refs = base
        if let rootNode {
            if let guides = vcNode.child(named: "layoutGuides") {
                guides.handled = true
                let rootVar = SwiftValue.identifier(rootNode.attributes["id"] ?? "")
                for g in guides.children(named: "viewControllerLayoutGuide") {
                    g.handled = true
                    let gid = g.attr("id") ?? nextAnonymous()
                    vb.refs[gid] = ObjectRef(expr: rootVar, type: "UILayoutGuide", legacyGuide: (rootVar, ["top", "topLayoutGuide"].contains(g.attr("type") ?? "")))
                }
            }
            owner = OwnerContext(prologue: ["let owner = loader.owner as? \(cls)"], refs: [vcID: ObjectRef(expr: "owner", type: cls, optional: true)],
                                 callerExpr: "vc")
            let root = buildView(rootNode, vb)
            var setView = ["vc.view = \(root)"]
            if vcNode.name == "tableViewController", rootNode.name == "tableView" { setView.append("vc.tableView = \(root)") }
            if vcNode.name == "collectionViewController", rootNode.name == "collectionView" { setView.append("vc.collectionView = \(root)") }
            let others = scene.child(named: "objects")?.children.filter {
                $0 !== vcNode && $0.name != "placeholder" && $0.name != "exit" && $0.name != "viewControllerPlaceholder"
            } ?? []
            // The controller keeps the scene's other top-level objects alive, as iOS does, so a weak outlet to one
            // (an object the document makes to be a data source or delegate) still has it once the view loads.
            let kept = others.compactMap { buildObject($0, vb) }
            if !kept.isEmpty { setView.append("IBRuntime.keepTopLevelObjects([\(kept.joined(separator: ", "))], of: vc)") }
            let viewFunction = function("static func view_\(fn)(_ vc: \(cls)) {", prologue: ["let loader = IBRuntime.loader(for: vc)"], vb,
                                        sources: [vcNode], beforeConstraints: setView)
            cb.late.append("IBRuntime.setViewLoader(vc) { view_\(fn)($0 as! \(cls)) }")
            // configure_ is written after view_ has claimed the outlets it can reach; the rest are configure_'s.
            let configure = function("static func configure_\(fn)(_ viewController: UIViewController) {",
                                     prologue: ["let vc = viewController as! \(cls)", "let loader = IBRuntime.loader(for: vc)"], cb, sources: [vcNode])
            functions.append(configure)
            var vf = viewFunction
            if !embeds.isEmpty {
                vf.removeLast()
                vf += embeds.map { "    " + $0 }
                vf.append("}")
            }
            functions.append(vf)
        } else {
            let configure = function("static func configure_\(fn)(_ viewController: UIViewController) {",
                                     prologue: ["let vc = viewController as! \(cls)", "let loader = IBRuntime.loader(for: vc)"], cb, sources: [vcNode])
            functions.append(configure)
        }
    }

    /// A controller's own attributes and the items it holds.
    func controllerProperties(_ n: IBNode, _ b: FunctionBody) {
        let v = "vc"
        let id = n.attributes["id"]
        n.ignore("storyboardIdentifier")
        if let t = n.attr("title") { b.emit("\(v).title = \(text(t, id: id, property: "title"))") }
        if let s = n.attr("modalPresentationStyle"), SwiftValue.presentationStyles.contains(s) { b.emit("\(v).modalPresentationStyle = .\(s)") }
        if let s = n.attr("modalTransitionStyle"), SwiftValue.transitionStyles.contains(s) { b.emit("\(v).modalTransitionStyle = .\(s)") }
        for (attr, prop) in [("hidesBottomBarWhenPushed", "hidesBottomBarWhenPushed"), ("definesPresentationContext", "definesPresentationContext"),
                             ("providesPresentationContextTransitionStyle", "providesPresentationContextTransitionStyle"),
                             ("extendedLayoutIncludesOpaqueBars", "extendedLayoutIncludesOpaqueBars"),
                             ("modalInPresentation", "isModalInPresentation"), ("toolbarHidden", "isToolbarHidden"),
                             ("navigationBarHidden", "isNavigationBarHidden"), ("clearsSelectionOnViewWillAppear", "clearsSelectionOnViewWillAppear")] {
            if let s = n.bool(attr) { b.emit("\(v).\(prop) = \(s)") }
        }
        if let s = n.bool("automaticallyAdjustsScrollViewInsets"), !s {
            // Deprecated on iOS; its replacement is the scroll view's own contentInsetAdjustmentBehavior.
            b.emit("IBRuntime.disableAutomaticScrollViewInsets(\(v))")
        }
        if let s = n.attr("restorationIdentifier") { b.emit("\(v).restorationIdentifier = \(SwiftValue.string(s))") }
        if n.bool("useStoryboardIdentifierAsRestorationIdentifier") == true, let sid = n.attributes["storyboardIdentifier"] {
            b.emit("\(v).restorationIdentifier = \(SwiftValue.string(sid))")
        }
        for c in n.children {
            switch (c.name, c.key) {
            case ("navigationItem", "navigationItem"?):
                buildNavigationItem(c, b, existing: "\(v).navigationItem")
            case ("tabBarItem", "tabBarItem"?):
                let item = buildTabBarItem(c, b)
                b.emit("\(v).tabBarItem = \(item)")
            case ("toolbarItems", _):
                c.handled = true
                let items = c.children.compactMap { buildObject($0, b) }
                b.emit("\(v).toolbarItems = [\(items.joined(separator: ", "))]")
            case ("extendedEdge", "edgesForExtendedLayout"?):
                c.handled = true
                let edges = ["top", "left", "bottom", "right"].filter { c.bool($0) == true }.map { "." + $0 }
                b.emit("\(v).edgesForExtendedLayout = [\(edges.joined(separator: ", "))]")
            case ("navigationBar", "navigationBar"?):
                buildView(c, b, existing: "\(v).navigationBar")
            case ("toolbar", "toolbar"?):
                buildView(c, b, existing: "\(v).toolbar")
            case ("tabBar", "tabBar"?):
                buildView(c, b, existing: "\(v).tabBar")
            case ("size", "preferredContentSize"?):
                b.emit("\(v).preferredContentSize = \(size(c))")
            case ("value", "contentSizeForViewInPopover"?):
                c.handled = true
                c.ignore("type")
                if let s = c.child(named: "size") { b.emit("\(v).preferredContentSize = \(size(s))") }
            case ("userDefinedRuntimeAttributes", _):
                runtimeAttributes(n, v, b)
            default: break
            }
        }
    }
}

extension DocumentGenerator {
    /// What a scene's controller decodes in `init(coder:)` and can't change later: a page view controller's
    /// transition style, navigation orientation and spine location. Nil when there's nothing.
    func sceneCoderValues(_ n: IBNode) -> String? {
        guard n.name == "pageViewController" else { return nil }
        var pairs: [String] = []
        if let s = n.attr("transitionStyle"), ["scroll", "pageCurl"].contains(s) {
            pairs.append("\"transitionStyle\": UIPageViewController.TransitionStyle.\(s)")
        }
        if let o = n.attr("navigationOrientation"), ["horizontal", "vertical"].contains(o) {
            pairs.append("\"navigationOrientation\": UIPageViewController.NavigationOrientation.\(o)")
        }
        if let l = n.attr("spineLocation"), ["none", "min", "mid", "max"].contains(l) {
            pairs.append("\"spineLocation\": UIPageViewController.SpineLocation.\(l)")
        }
        n.ignore("transitionStyle", "navigationOrientation", "spineLocation")
        return pairs.isEmpty ? nil : "[" + pairs.joined(separator: ", ") + "]"
    }
}
