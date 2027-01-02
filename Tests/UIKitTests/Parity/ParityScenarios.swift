import UIKit

// Scenarios that compile both for iOS and for AndroidKit, with plain UIKit only. Each sets something up in a window
// and records what UIKit gives back as "key value" lines. `Scripts/record-ios-parity.sh` runs them on the iOS
// simulator and writes the lines to IOSParityValues.swift; IOSParityTests runs them here and compares.
//
// Keep their results in whole points, so no screen scale rounds them differently, and keep text and fonts out.

@MainActor struct ParityScenario {
    let name: String
    let run: (UIWindow) -> [String]
}

@MainActor final class ParityLog {
    private(set) var lines: [String] = []
    func callAsFunction(_ key: String, _ value: Any?) {
        lines.append("\(key) \(ParityLog.format(value))")
    }
    static func format(_ value: Any?) -> String {
        switch value {
        case nil: return "nil"
        case let v as CGFloat: return number(Double(v))
        case let v as Double: return number(v)
        case let v as Float: return number(Double(v))
        case let v as Int: return String(v)
        case let v as Bool: return v ? "true" : "false"
        case let v as CGPoint: return "(\(number(v.x)), \(number(v.y)))"
        case let v as CGSize: return "(\(number(v.width)), \(number(v.height)))"
        case let v as CGRect: return "(\(number(v.minX)), \(number(v.minY)), \(number(v.width)), \(number(v.height)))"
        case let v as UIEdgeInsets: return "(\(number(v.top)), \(number(v.left)), \(number(v.bottom)), \(number(v.right)))"
        case let v as IndexPath: return "[\(v.map(String.init).joined(separator: ", "))]"
        case let v as [String]: return "[\(v.joined(separator: ", "))]"
        case let v as String: return v
        case let v as CGAffineTransform:
            return "[\([v.a, v.b, v.c, v.d, v.tx, v.ty].map { number($0) }.joined(separator: ", "))]"
        case let some?: return "\(some)"
        }
    }
    /// Two decimals, with no negative zero.
    static func number(_ value: CGFloat) -> String { number(Double(value)) }
    static func number(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == 0 { return "0" }
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(format: "%.2f", rounded)
    }
}

/// A view of a fixed natural size, standing in for a label without involving fonts.
final class ParityBox: UIView {
    var natural: CGSize
    init(_ width: CGFloat, _ height: CGFloat) {
        natural = CGSize(width: width, height: height)
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    override var intrinsicContentSize: CGSize { natural }
}

/// A controller whose view sits in the middle of the window, clear of the device's own safe areas.
@MainActor func parityStage(in window: UIWindow, height: CGFloat = 300) -> UIViewController {
    let stage = UIViewController()
    window.rootViewController?.addChild(stage)
    stage.view.frame = CGRect(x: 0, y: 200, width: 320, height: height)
    window.rootViewController?.view.addSubview(stage.view)
    stage.didMove(toParent: window.rootViewController)
    return stage
}

/// Runs `body` in an autorelease pool where there is one, so what iOS autoreleases is gone when it returns.
@MainActor func parityPool(_ body: () -> Void) {
    #if _runtime(_ObjC)
    autoreleasepool(invoking: body)
    #else
    body()
    #endif
}

@MainActor func parityRemove(_ stage: UIViewController) {
    stage.willMove(toParent: nil)
    stage.view.removeFromSuperview()
    stage.removeFromParent()
}

@MainActor final class ParityCells: NSObject, UICollectionViewDataSource, UITableViewDataSource {
    let counts: [Int]
    init(_ counts: [Int]) { self.counts = counts }
    func numberOfSections(in collectionView: UICollectionView) -> Int { counts.count }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { counts[section] }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
    }
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "supplementary", for: indexPath)
    }
    func numberOfSections(in tableView: UITableView) -> Int { counts.count }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { counts[section] }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
    }
}

@MainActor enum ParityScenarios {
    static let all: [ParityScenario] = [
        ParityScenario(name: "orthogonalSections", run: orthogonalSections),
        ParityScenario(name: "flowLayout", run: flowLayout),
        ParityScenario(name: "stackDistributions", run: stackDistributions),
        ParityScenario(name: "autoLayout", run: autoLayout),
        ParityScenario(name: "scrollInsets", run: scrollInsets),
        ParityScenario(name: "viewGeometry", run: viewGeometry),
        ParityScenario(name: "timing", run: timing),
        ParityScenario(name: "snapshots", run: snapshots),
        ParityScenario(name: "tableGeometry", run: tableGeometry),
        ParityScenario(name: "rightToLeft", run: rightToLeft),
        ParityScenario(name: "appearanceOrder", run: appearanceOrder),
        ParityScenario(name: "retention", run: retention),
    ]

    // MARK: Compositional layout

    static func orthogonalSections(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        for mode in ["paging", "centered", "continuous"] {
            let stage = parityStage(in: window)
            var reports: [String] = []
            let layout = UICollectionViewCompositionalLayout { _, _ in
                let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1)))
                let width: CGFloat = mode == "centered" ? 120 : 300
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .absolute(width), heightDimension: .absolute(100)), subitems: [item])
                let section = NSCollectionLayoutSection(group: group)
                switch mode {
                case "paging":
                    section.orthogonalScrollingBehavior = .groupPaging
                    section.interGroupSpacing = 12
                    section.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 20, bottom: 14, trailing: 20)
                case "centered": section.orthogonalScrollingBehavior = .groupPagingCentered
                default: section.orthogonalScrollingBehavior = .continuous
                }
                section.visibleItemsInvalidationHandler = { items, offset, environment in
                    let frames = items.filter { $0.representedElementCategory == .cell }
                        .map { "\($0.indexPath.item):\(ParityLog.number($0.frame.minX))" }.sorted()
                    reports.append("offset \(ParityLog.number(offset.x)) frames \(frames.joined(separator: ",")) width \(ParityLog.number(environment.container.contentSize.width))")
                }
                return section
            }
            let cells = ParityCells([3])
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 200), collectionViewLayout: layout)
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = cells
            stage.view.addSubview(grid)
            grid.layoutIfNeeded()
            log("\(mode).rest", reports.last)
            let inner = grid.subviews.compactMap { $0 as? UIScrollView }.first
            log("\(mode).cells", grid.visibleCells.compactMap { cell in grid.indexPath(for: cell).map { "\($0.item)@\(ParityLog.number(cell.convert(cell.bounds, to: grid).minX))" } }.sorted())
            if let inner {
                inner.contentOffset.x += 140
                grid.layoutIfNeeded()
                log("\(mode).moved", reports.last)
                log("\(mode).movedCells", grid.visibleCells.compactMap { cell in grid.indexPath(for: cell).map { "\($0.item)@\(ParityLog.number(cell.convert(cell.bounds, to: grid).minX))" } }.sorted())
            }
            parityRemove(stage)
        }
        return log.lines
    }

    // MARK: Flow layout

    static func flowLayout(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        for direction in [UICollectionView.ScrollDirection.vertical, .horizontal] {
            let name = direction == .vertical ? "vertical" : "horizontal"
            let stage = parityStage(in: window)
            let layout = UICollectionViewFlowLayout()
            layout.scrollDirection = direction
            layout.itemSize = CGSize(width: 90, height: 50)
            layout.sectionInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
            layout.minimumInteritemSpacing = 10
            layout.minimumLineSpacing = 8
            layout.headerReferenceSize = CGSize(width: 30, height: 30)
            layout.footerReferenceSize = CGSize(width: 20, height: 20)
            let cells = ParityCells([7, 2, 1])
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 240), collectionViewLayout: layout)
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            for kind in [UICollectionView.elementKindSectionHeader, UICollectionView.elementKindSectionFooter] {
                grid.register(UICollectionReusableView.self, forSupplementaryViewOfKind: kind, withReuseIdentifier: "supplementary")
            }
            grid.dataSource = cells
            stage.view.addSubview(grid)
            grid.layoutIfNeeded()
            log("\(name).contentSize", grid.contentSize)
            for section in 0..<3 {
                for item in 0..<cells.counts[section] {
                    let path = IndexPath(item: item, section: section)
                    log("\(name).item\(section).\(item)", layout.layoutAttributesForItem(at: path)?.frame)
                }
                let path = IndexPath(item: 0, section: section)
                log("\(name).header\(section)", layout.layoutAttributesForSupplementaryView(ofKind: UICollectionView.elementKindSectionHeader, at: path)?.frame)
                log("\(name).footer\(section)", layout.layoutAttributesForSupplementaryView(ofKind: UICollectionView.elementKindSectionFooter, at: path)?.frame)
            }
            let inRect = layout.layoutAttributesForElements(in: CGRect(x: 0, y: 0, width: 320, height: 100)) ?? []
            log("\(name).inTopRect", inRect.count)
            parityRemove(stage)
        }
        return log.lines
    }

    // MARK: Stack views

    static func stackDistributions(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        let distributions: [(String, UIStackView.Distribution)] = [
            ("fill", .fill), ("fillEqually", .fillEqually), ("fillProportionally", .fillProportionally),
            ("equalSpacing", .equalSpacing), ("equalCentering", .equalCentering),
        ]
        let alignments: [(String, UIStackView.Alignment)] = [
            ("fill", .fill), ("top", .top), ("center", .center), ("bottom", .bottom),
        ]
        func stack(width: CGFloat, height: CGFloat, configure: (UIStackView, [ParityBox]) -> Void) -> [CGRect] {
            let stage = parityStage(in: window)
            let boxes = [ParityBox(50, 20), ParityBox(100, 30), ParityBox(150, 40)]
            boxes[0].setContentHuggingPriority(UILayoutPriority(251), for: .horizontal)
            boxes[1].setContentHuggingPriority(UILayoutPriority(250), for: .horizontal)
            boxes[2].setContentHuggingPriority(UILayoutPriority(252), for: .horizontal)
            let view = UIStackView(arrangedSubviews: boxes)
            view.axis = .horizontal
            view.spacing = 10
            configure(view, boxes)
            view.frame = CGRect(x: 0, y: 0, width: width, height: height)
            stage.view.addSubview(view)
            view.layoutIfNeeded()
            let frames = boxes.map(\.frame)
            parityRemove(stage)
            return frames
        }
        for (name, distribution) in distributions {
            for width: CGFloat in [380, 320] {
                let frames = stack(width: width, height: 60) { view, _ in view.distribution = distribution }
                log("\(name).\(Int(width))", frames.map { ParityLog.format($0) })
            }
        }
        for (name, alignment) in alignments {
            let frames = stack(width: 380, height: 60) { view, _ in view.alignment = alignment }
            log("alignment.\(name)", frames.map { ParityLog.format($0) })
        }
        let hidden = stack(width: 380, height: 60) { _, boxes in boxes[1].isHidden = true }
        log("hiddenMiddle", [hidden[0], hidden[2]].map { ParityLog.format($0) })
        let margins = stack(width: 380, height: 60) { view, _ in
            view.isLayoutMarginsRelativeArrangement = true
            view.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 16)
        }
        log("margins", margins.map { ParityLog.format($0) })
        let custom = stack(width: 380, height: 60) { view, boxes in
            view.distribution = .equalSpacing
            view.setCustomSpacing(30, after: boxes[0])
        }
        log("customSpacing", custom.map { ParityLog.format($0) })
        return log.lines
    }

    // MARK: Auto Layout

    static func autoLayout(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        let stage = parityStage(in: window)
        let root = stage.view!
        let centered = UIView(), half = UIView(), square = UIView(), squeezed = ParityBox(200, 20), kept = ParityBox(200, 20)
        for view in [centered, half, square, squeezed, kept] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        kept.setContentCompressionResistancePriority(.required, for: .horizontal)
        squeezed.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let optional = centered.widthAnchor.constraint(equalToConstant: 300)
        optional.priority = .defaultLow
        NSLayoutConstraint.activate([
            centered.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            centered.centerYAnchor.constraint(equalTo: root.centerYAnchor, constant: -20),
            centered.widthAnchor.constraint(lessThanOrEqualToConstant: 100), optional,
            centered.heightAnchor.constraint(equalToConstant: 40),
            half.widthAnchor.constraint(equalTo: root.widthAnchor, multiplier: 0.5),
            half.heightAnchor.constraint(equalToConstant: 10),
            half.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),
            half.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            square.widthAnchor.constraint(equalToConstant: 60),
            square.heightAnchor.constraint(equalTo: square.widthAnchor, multiplier: 0.5),
            square.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            square.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -10),
            squeezed.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            squeezed.topAnchor.constraint(equalTo: root.topAnchor, constant: 100),
            kept.leadingAnchor.constraint(equalTo: squeezed.trailingAnchor, constant: 20),
            kept.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            kept.topAnchor.constraint(equalTo: squeezed.topAnchor),
        ])
        root.layoutIfNeeded()
        log("centered", centered.frame)
        log("half", half.frame)
        log("square", square.frame)
        log("squeezed", squeezed.frame)
        log("kept", kept.frame)
        log("fitting", ParityBox(70, 30).systemLayoutSizeFitting(UIView.layoutFittingCompressedSize))
        let framed = ParityBox(70, 30)
        framed.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
        log("fitting.framed", framed.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize))
        let constraintBased = ParityBox(70, 30)
        constraintBased.translatesAutoresizingMaskIntoConstraints = false
        log("fitting.constraintBased", constraintBased.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize))
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10)), content = ParityBox(70, 30)
        content.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 5),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -5),
            content.topAnchor.constraint(equalTo: container.topAnchor, constant: 2),
            content.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -2),
        ])
        log("fitting.container", container.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize))
        let label = UILabel()
        label.text = "Fit"
        let labelFit = label.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        log("fitting.labelIsIntrinsic", labelFit == label.intrinsicContentSize)
        log("fitting.labelIsBounds", labelFit == label.bounds.size)
        let toggle = UISwitch()
        let toggleFit = toggle.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        log("fitting.switchIsIntrinsic", toggleFit == toggle.intrinsicContentSize)
        log("fitting.switchIsBounds", toggleFit == toggle.bounds.size)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 8)).image { _ in }
        let kinds: [(String, UIView)] = [
            ("imageView", UIImageView(image: image)), ("button", UIButton(type: .system)), ("textField", UITextField()),
            ("slider", UISlider()), ("activity", UIActivityIndicatorView()), ("stack", UIStackView(arrangedSubviews: [ParityBox(20, 10)])),
        ]
        for (kind, view) in kinds {
            let fit = view.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
            log("fitting.\(kind)", "intrinsic \(fit == view.intrinsicContentSize) bounds \(fit == view.bounds.size)")
        }
        log("fitting.labelRequiresConstraints", UILabel.requiresConstraintBasedLayout)
        parityRemove(stage)
        return log.lines
    }

    // MARK: Scroll views

    static func scrollInsets(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        let behaviors: [(String, UIScrollView.ContentInsetAdjustmentBehavior)] = [
            ("automatic", .automatic), ("scrollableAxes", .scrollableAxes), ("never", .never), ("always", .always),
        ]
        for (name, behavior) in behaviors {
            for tall in [true, false] {
                let stage = parityStage(in: window)
                stage.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 4, bottom: 30, right: 6)
                let scroll = UIScrollView(frame: stage.view.bounds)
                scroll.contentInsetAdjustmentBehavior = behavior
                scroll.contentInset = UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
                scroll.contentSize = CGSize(width: 320, height: tall ? 900 : 100)
                stage.view.addSubview(scroll)
                stage.view.layoutIfNeeded()
                log("\(name).\(tall ? "tall" : "short").adjusted", scroll.adjustedContentInset)
                parityRemove(stage)
            }
        }
        let stage = parityStage(in: window)
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.contentSize = CGSize(width: 640, height: 1200)
        stage.view.addSubview(scroll)
        scroll.scrollRectToVisible(CGRect(x: 400, y: 700, width: 100, height: 100), animated: false)
        log("visible.far", scroll.contentOffset)
        scroll.scrollRectToVisible(CGRect(x: 10, y: 650, width: 50, height: 50), animated: false)
        log("visible.near", scroll.contentOffset)
        scroll.scrollRectToVisible(CGRect(x: 0, y: 0, width: 900, height: 2000), animated: false)
        log("visible.larger", scroll.contentOffset)
        scroll.setContentOffset(CGPoint(x: 100, y: 200), animated: false)
        scroll.scrollRectToVisible(CGRect(x: 150, y: 0, width: 400, height: 50), animated: false)
        log("visible.wider", scroll.contentOffset)
        scroll.scrollRectToVisible(CGRect(x: 0, y: 250, width: 50, height: 400), animated: false)
        log("visible.taller", scroll.contentOffset)
        scroll.setContentOffset(CGPoint(x: -50, y: 5000), animated: false)
        log("offset.unclamped", scroll.contentOffset)
        scroll.contentInset = UIEdgeInsets(top: 40, left: 0, bottom: 0, right: 0)
        log("offset.afterInset", scroll.contentOffset)
        parityRemove(stage)
        return log.lines
    }

    // MARK: Geometry

    static func viewGeometry(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        let stage = parityStage(in: window)
        let outer = UIView(frame: CGRect(x: 20, y: 30, width: 200, height: 100))
        let inner = UIView(frame: CGRect(x: 10, y: 10, width: 40, height: 20))
        outer.addSubview(inner)
        stage.view.addSubview(outer)
        outer.transform = CGAffineTransform(rotationAngle: .pi / 2)
        log("rotated.frame", outer.frame)
        log("rotated.bounds", outer.bounds)
        log("rotated.center", outer.center)
        log("rotated.convert", inner.convert(CGPoint(x: 5, y: 5), to: stage.view))
        outer.transform = CGAffineTransform(scaleX: 2, y: 0.5).translatedBy(x: 10, y: 0)
        log("scaled.frame", outer.frame)
        log("scaled.convertRect", inner.convert(inner.bounds, to: stage.view))
        outer.transform = .identity
        outer.layer.anchorPoint = CGPoint(x: 0, y: 0)
        log("anchor.frame", outer.frame)
        log("anchor.position", outer.layer.position)
        outer.frame = CGRect(x: 0, y: 0, width: 100, height: 50)
        log("anchor.reframed.center", outer.center)
        outer.bounds.origin = CGPoint(x: 15, y: 5)
        log("boundsOrigin.convert", inner.convert(CGPoint.zero, to: stage.view))
        log("boundsOrigin.hit", stage.view.hitTest(CGPoint(x: 0, y: 10), with: nil) === inner)
        let path = UIBezierPath(arcCenter: CGPoint(x: 50, y: 50), radius: 30, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        log("arc.bounds", path.bounds)
        log("arc.boundingBox", path.cgPath.boundingBox)
        log("arc.current", path.currentPoint)
        let rounded = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 40), cornerRadius: 30)
        log("rounded.bounds", rounded.bounds)
        log("inset", CGRect(x: 0, y: 0, width: 100, height: 40).inset(by: UIEdgeInsets(top: 5, left: 10, bottom: 15, right: 20)))
        parityRemove(stage)
        return log.lines
    }

    // MARK: Timing

    static func timing(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        for (mass, stiffness, damping) in [(1.0, 100.0, 10.0), (1.0, 300.0, 30.0), (2.0, 50.0, 5.0), (1.0, 170.0, 26.0)] {
            let spring = CASpringAnimation(keyPath: "position")
            spring.mass = CGFloat(mass)
            spring.stiffness = CGFloat(stiffness)
            spring.damping = CGFloat(damping)
            log("spring.\(Int(mass)).\(Int(stiffness)).\(Int(damping))", spring.settlingDuration)
        }
        let defaults = CASpringAnimation()
        log("spring.defaults", "\(ParityLog.number(defaults.mass)) \(ParityLog.number(defaults.stiffness)) \(ParityLog.number(defaults.damping))")
        for (name, function) in [("linear", CAMediaTimingFunctionName.linear), ("easeIn", .easeIn), ("easeOut", .easeOut),
                                 ("easeInEaseOut", .easeInEaseOut), ("default", .default)] {
            let curve = CAMediaTimingFunction(name: function)
            var first = [Float](repeating: 0, count: 2), second = [Float](repeating: 0, count: 2)
            curve.getControlPoint(at: 1, values: &first)
            curve.getControlPoint(at: 2, values: &second)
            log("curve.\(name)", (first + second).map { ParityLog.number(Double($0)) })
        }
        let parameters = UISpringTimingParameters(dampingRatio: 0.5)
        log("springParameters.velocity", parameters.initialVelocity.dx)
        log("duration.default", CATransaction.animationDuration())
        return log.lines
    }

    // MARK: Diffable snapshots

    static func snapshots(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        var snapshot = NSDiffableDataSourceSnapshot<String, String>()
        snapshot.appendSections(["A", "B", "C"])
        snapshot.appendItems(["a1", "a2", "a3"], toSection: "A")
        snapshot.appendItems(["b1"], toSection: "B")
        snapshot.insertItems(["a0"], beforeItem: "a1")
        snapshot.insertItems(["b2", "b3"], afterItem: "b1")
        snapshot.moveItem("a3", afterItem: "b3")
        snapshot.moveItem("b1", beforeItem: "a0")
        snapshot.insertSections(["Z"], beforeSection: "A")
        snapshot.appendItems(["z1"], toSection: "Z")
        snapshot.moveSection("C", beforeSection: "Z")
        snapshot.deleteSections(["B"])
        snapshot.reloadItems(["a1"])
        snapshot.reconfigureItems(["a2"])
        log("sections", snapshot.sectionIdentifiers)
        log("items", snapshot.itemIdentifiers)
        for section in snapshot.sectionIdentifiers {
            log("section.\(section)", snapshot.itemIdentifiers(inSection: section))
        }
        log("reloaded", snapshot.reloadedItemIdentifiers)
        log("reconfigured", snapshot.reconfiguredItemIdentifiers)
        log("index.a2", snapshot.indexOfItem("a2"))
        log("index.Z", snapshot.indexOfSection("Z"))
        snapshot.deleteItems(["a1"])
        log("reloadedAfterDelete", snapshot.reloadedItemIdentifiers)
        snapshot.deleteAllItems()
        log("empty", "\(snapshot.numberOfSections) \(snapshot.numberOfItems)")

        var sections = NSDiffableDataSourceSectionSnapshot<String>()
        sections.append(["root1", "root2"])
        sections.append(["child1", "child2"], to: "root1")
        sections.append(["grandchild"], to: "child2")
        sections.expand(["root1"])
        log("outline.visible", sections.visibleItems)
        log("outline.level", sections.level(of: "grandchild"))
        log("outline.parent", sections.parent(of: "child2"))
        sections.expand(["child2"])
        log("outline.expanded", sections.visibleItems)
        sections.collapse(["root1"])
        log("outline.collapsed", sections.visibleItems)
        log("outline.isVisible", sections.isVisible("grandchild"))
        log("outline.all", sections.items)
        return log.lines
    }

    // MARK: Tables

    static func tableGeometry(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        let stage = parityStage(in: window)
        let cells = ParityCells([3, 0, 5])
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 240), style: .plain)
        table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        table.rowHeight = 44
        table.sectionHeaderHeight = 28
        table.sectionFooterHeight = 12
        table.sectionHeaderTopPadding = 0
        table.estimatedSectionHeaderHeight = 0
        table.estimatedSectionFooterHeight = 0
        table.estimatedRowHeight = 0
        table.contentInsetAdjustmentBehavior = .never
        table.dataSource = cells
        stage.view.addSubview(table)
        table.layoutIfNeeded()
        log("contentSize", table.contentSize)
        for section in 0..<3 {
            log("section\(section)", table.rect(forSection: section))
            log("header\(section)", table.rectForHeader(inSection: section))
            log("footer\(section)", table.rectForFooter(inSection: section))
        }
        log("row2.1", table.rectForRow(at: IndexPath(row: 1, section: 2)))
        log("rowsInRect", (table.indexPathsForRows(in: CGRect(x: 0, y: 100, width: 320, height: 100)) ?? []).map { ParityLog.format($0) })
        log("rowAtPoint", table.indexPathForRow(at: CGPoint(x: 10, y: 200)))
        log("visible", table.indexPathsForVisibleRows?.map { ParityLog.format($0) })
        table.scrollToRow(at: IndexPath(row: 4, section: 2), at: .middle, animated: false)
        log("scroll.middle", table.contentOffset)
        table.scrollToRow(at: IndexPath(row: 0, section: 2), at: .top, animated: false)
        log("scroll.top", table.contentOffset)
        table.scrollToRow(at: IndexPath(row: 0, section: 0), at: .bottom, animated: false)
        log("scroll.bottom", table.contentOffset)
        parityRemove(stage)
        return log.lines
    }

    // MARK: Right to left

    static func rightToLeft(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        let stage = parityStage(in: window)
        let root = stage.view!
        root.semanticContentAttribute = .forceRightToLeft
        let stack = UIStackView(arrangedSubviews: [ParityBox(50, 20), ParityBox(100, 20)])
        stack.spacing = 10
        stack.semanticContentAttribute = .forceRightToLeft
        stack.frame = CGRect(x: 0, y: 0, width: 320, height: 20)
        root.addSubview(stack)
        let leading = UIView()
        leading.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(leading)
        NSLayoutConstraint.activate([
            leading.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            leading.widthAnchor.constraint(equalToConstant: 40),
            leading.topAnchor.constraint(equalTo: root.topAnchor, constant: 40),
            leading.heightAnchor.constraint(equalToConstant: 10),
        ])
        let margins = UIView(frame: CGRect(x: 0, y: 60, width: 320, height: 40))
        margins.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 1, leading: 12, bottom: 3, trailing: 4)
        root.addSubview(margins)
        let left = UIView(frame: CGRect(x: 0, y: 120, width: 320, height: 40))
        left.semanticContentAttribute = .forceLeftToRight
        root.addSubview(left)
        root.layoutIfNeeded()
        log("direction", root.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        log("childDirection", margins.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        log("forcedLeft", left.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        log("stack", stack.arrangedSubviews.map { ParityLog.format($0.frame) })
        log("leading", leading.frame)
        log("margins", margins.layoutMargins)
        log("forDirection", UIView.userInterfaceLayoutDirection(for: .forceRightToLeft) == .rightToLeft)
        parityRemove(stage)
        return log.lines
    }

    // MARK: Appearance

    static func appearanceOrder(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        var events: [String] = []
        final class Tracked: UIViewController {
            let name: String
            let note: (String) -> Void
            init(_ name: String, note: @escaping (String) -> Void) {
                self.name = name
                self.note = note
                super.init(nibName: nil, bundle: nil)
            }
            required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
            override func viewDidLoad() { super.viewDidLoad(); note("\(name).load") }
            override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); note("\(name).willAppear") }
            override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); note("\(name).didAppear") }
            override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); note("\(name).willDisappear") }
            override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); note("\(name).didDisappear") }
            override func willMove(toParent parent: UIViewController?) { super.willMove(toParent: parent); note("\(name).willMove(\(parent == nil ? "nil" : "parent"))") }
            override func didMove(toParent parent: UIViewController?) { super.didMove(toParent: parent); note("\(name).didMove(\(parent == nil ? "nil" : "parent"))") }
        }
        let note: (String) -> Void = { events.append($0) }
        let stage = parityStage(in: window)
        let child = Tracked("child", note: note)
        stage.addChild(child)
        stage.view.addSubview(child.view)
        child.didMove(toParent: stage)
        log("addChild", events)
        events.removeAll()
        child.willMove(toParent: nil)
        child.view.removeFromSuperview()
        child.removeFromParent()
        log("removeChild", events)
        events.removeAll()
        let first = Tracked("first", note: note), second = Tracked("second", note: note)
        let navigation = UINavigationController(rootViewController: first)
        stage.addChild(navigation)
        navigation.view.frame = stage.view.bounds
        stage.view.addSubview(navigation.view)
        navigation.didMove(toParent: stage)
        stage.view.layoutIfNeeded()
        log("navigationShown", events)
        events.removeAll()
        navigation.pushViewController(second, animated: false)
        stage.view.layoutIfNeeded()
        log("push", events)
        events.removeAll()
        navigation.popViewController(animated: false)
        stage.view.layoutIfNeeded()
        log("pop", events)
        events.removeAll()
        navigation.setViewControllers([second], animated: false)
        stage.view.layoutIfNeeded()
        log("replace", events)
        parityRemove(stage)
        return log.lines
    }

    // MARK: Retention

    /// Which objects UIKit keeps alive for an app: each is made in a scope of its own and only a weak reference
    /// stays, read once the scope is over.
    static func retention(_ window: UIWindow) -> [String] {
        let log = ParityLog()
        final class Receiver: NSObject {
            #if _runtime(_ObjC)
            @objc func fire() {}
            #endif
        }
        let fire = Selector(("fire")) // #selector needs the Objective-C runtime
        let stage = parityStage(in: window)
        let button = UIButton(type: .system)
        let tapped = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        stage.view.addSubview(button)
        stage.view.addSubview(tapped)
        weak var controlTarget: Receiver?
        weak var recognizerTarget: Receiver?
        weak var linkTarget: Receiver?
        var link: CADisplayLink?
        parityPool {
            let a = Receiver(), b = Receiver(), c = Receiver()
            controlTarget = a
            recognizerTarget = b
            linkTarget = c
            button.addTarget(a, action: fire, for: .touchUpInside)
            tapped.addGestureRecognizer(UITapGestureRecognizer(target: b, action: fire))
            link = CADisplayLink(target: c, selector: fire)
        }
        log("controlKeepsTarget", controlTarget != nil)
        log("recognizerKeepsTarget", recognizerTarget != nil)
        log("displayLinkKeepsTarget", linkTarget != nil)
        parityPool {
            link?.invalidate()
            link = nil
        }
        log("invalidatedLinkKeepsTarget", linkTarget != nil)
        weak var removedRecognizer: UIGestureRecognizer?
        weak var removedView: UIView?
        parityPool {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
            let recognizer = UIPanGestureRecognizer()
            view.addGestureRecognizer(recognizer)
            stage.view.addSubview(view)
            removedRecognizer = recognizer
            removedView = view
            view.removeFromSuperview()
        }
        log("removedViewKept", removedView != nil)
        log("removedViewsRecognizerKept", removedRecognizer != nil)
        parityRemove(stage)
        return log.lines
    }
}
