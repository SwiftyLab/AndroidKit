import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// iOS 26's shapes and corner configurations: `UIShape` (rects, capsules, circles, paths, insets, resolved
// against a content rect), `UICornerRadius` (fixed or concentric with the container) and
// `UICornerConfiguration`, which `UIView.cornerConfiguration` applies to the view's layer, with a separate
// radius per corner when they differ.

// MARK: Corner radius

public struct UICornerRadius: Equatable, Hashable, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    enum _Value: Hashable {
        case fixed(Double)
        /// The container's radius less the distance to its corner, at least `minimum`.
        case concentric(minimum: CGFloat?)
    }
    let _value: _Value

    init(_value: _Value) { self._value = _value }

    public static func fixed(_ radius: Double) -> UICornerRadius { UICornerRadius(_value: .fixed(max(0, radius))) }
    public static func containerConcentric(minimum: CGFloat? = nil) -> UICornerRadius { UICornerRadius(_value: .concentric(minimum: minimum)) }
    public init(floatLiteral value: Swift.FloatLiteralType) { _value = .fixed(max(0, value)) }
    public init(integerLiteral value: Swift.IntegerLiteralType) { _value = .fixed(Double(max(0, value))) }

    public var description: String {
        switch _value {
        case .fixed(let r): "fixed(\(r))"
        case .concentric(let minimum): minimum.map { "containerConcentric(minimum: \($0))" } ?? "containerConcentric"
        }
    }
}

extension UICornerRadius {
    public typealias FloatLiteralType = Swift.FloatLiteralType
    public typealias IntegerLiteralType = Swift.IntegerLiteralType
}

// MARK: Corner configuration

public struct UICornerConfiguration: Equatable, Hashable {
    /// Which corners must share one radius (the smallest of theirs), after each resolves.
    enum _Uniform: Hashable { case none, all, top, bottom, left, right, topAndBottom, leftAndRight }
    enum _Kind: Hashable {
        /// Top-left, top-right, bottom-left, bottom-right; nil is a square corner.
        case corners([UICornerRadius?])
        case capsule(maximumRadius: Double?)
    }
    let _kind: _Kind
    let _uniform: _Uniform

    init(_kind: _Kind, uniform: _Uniform = .none) {
        self._kind = _kind
        _uniform = uniform
    }

    public static func capsule(maximumRadius: Double? = nil) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .capsule(maximumRadius: maximumRadius))
    }
    public static func corners(radius: UICornerRadius) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .corners([radius, radius, radius, radius]))
    }
    public static func corners(topLeftRadius: UICornerRadius?, topRightRadius: UICornerRadius?, bottomLeftRadius: UICornerRadius?,
                               bottomRightRadius: UICornerRadius?) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .corners([topLeftRadius, topRightRadius, bottomLeftRadius, bottomRightRadius]))
    }
    public static func uniformCorners(radius: UICornerRadius) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .corners([radius, radius, radius, radius]), uniform: .all)
    }
    public static func uniformTopRadius(_ topRadius: UICornerRadius, bottomLeftRadius: UICornerRadius? = nil,
                                        bottomRightRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .corners([topRadius, topRadius, bottomLeftRadius, bottomRightRadius]), uniform: .top)
    }
    public static func uniformBottomRadius(_ bottomRadius: UICornerRadius, topLeftRadius: UICornerRadius? = nil,
                                           topRightRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .corners([topLeftRadius, topRightRadius, bottomRadius, bottomRadius]), uniform: .bottom)
    }
    public static func uniformLeftRadius(_ leftRadius: UICornerRadius, topRightRadius: UICornerRadius? = nil,
                                         bottomRightRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .corners([leftRadius, topRightRadius, leftRadius, bottomRightRadius]), uniform: .left)
    }
    public static func uniformRightRadius(_ rightRadius: UICornerRadius, topLeftRadius: UICornerRadius? = nil,
                                          bottomLeftRadius: UICornerRadius? = nil) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .corners([topLeftRadius, rightRadius, bottomLeftRadius, rightRadius]), uniform: .right)
    }
    public static func uniformEdges(topRadius: UICornerRadius, bottomRadius: UICornerRadius) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .corners([topRadius, topRadius, bottomRadius, bottomRadius]), uniform: .topAndBottom)
    }
    public static func uniformEdges(leftRadius: UICornerRadius, rightRadius: UICornerRadius) -> UICornerConfiguration {
        UICornerConfiguration(_kind: .corners([leftRadius, rightRadius, leftRadius, rightRadius]), uniform: .leftAndRight)
    }

    public var description: String {
        switch _kind {
        case .capsule(let max): return max.map { "<UICornerConfiguration: capsule(maximumRadius: \($0))>" } ?? "<UICornerConfiguration: capsule>"
        case .corners(let r):
            let names = ["topLeft", "topRight", "bottomLeft", "bottomRight"]
            let parts = zip(names, r).map { "\($0.0): \($0.1?.description ?? "none")" }
            return "<UICornerConfiguration: " + parts.joined(separator: ", ") + ">"
        }
    }
}

/// Resolves corner configurations to radii, which depend on the view's size and its place in its container.
@MainActor enum _CornerResolver {
    /// Radii for `size`: top-left, top-right, bottom-left, bottom-right. `concentric` answers a concentric
    /// radius for a corner index.
    static func radii(_ configuration: UICornerConfiguration, size: CGSize,
                      concentric: (Int, CGFloat?) -> CGFloat) -> [CGFloat] {
        let limit = max(0, min(size.width, size.height) / 2)
        switch configuration._kind {
        case .capsule(let maximum):
            let r = min(limit, maximum.map { CGFloat($0) } ?? .infinity)
            return [r, r, r, r]
        case .corners(let corners):
            var r = corners.enumerated().map { i, radius -> CGFloat in
                guard let radius else { return 0 }
                switch radius._value {
                case .fixed(let value): return min(CGFloat(value), limit)
                case .concentric(let minimum): return min(max(concentric(i, minimum), minimum ?? 0), limit)
                }
            }
            func share(_ indices: [Int]) {
                let m = indices.map { r[$0] }.min() ?? 0
                for i in indices { r[i] = m }
            }
            switch configuration._uniform {
            case .none: break
            case .all: share([0, 1, 2, 3])
            case .top: share([0, 1])
            case .bottom: share([2, 3])
            case .left: share([0, 2])
            case .right: share([1, 3])
            case .topAndBottom: share([0, 1]); share([2, 3])
            case .leftAndRight: share([0, 2]); share([1, 3])
            }
            return r
        }
    }

    /// The radii of `view`'s corners as configured (top-left, top-right, bottom-left, bottom-right).
    static func radii(of view: UIView, _ configuration: UICornerConfiguration) -> [CGFloat] {
        radii(configuration, size: view.bounds.size) { index, _ in concentricRadius(for: view, corner: index) }
    }

    /// The container's radius at the same corner less how far the view's corner sits from it. The container
    /// is the nearest ancestor with a corner configuration, or a rounded ancestor layer; at the window
    /// without either, the screen's corners count as square, as Android doesn't report their radius to
    /// native code.
    static func concentricRadius(for view: UIView, corner: Int) -> CGFloat {
        var ancestor = view.superview
        while let a = ancestor {
            let containerRadius: CGFloat?
            if let configuration = a._viewExtras?.cornerConfiguration {
                containerRadius = radii(of: a, configuration)[corner]
            } else if a.layer.cornerRadius > 0 {
                containerRadius = a.layer.cornerRadius
            } else {
                containerRadius = nil
            }
            if let containerRadius {
                let frame = view.convert(view.bounds, to: a), outer = a.bounds
                let dx = corner % 2 == 0 ? frame.minX - outer.minX : outer.maxX - frame.maxX
                let dy = corner < 2 ? frame.minY - outer.minY : outer.maxY - frame.maxY
                return max(0, containerRadius - max(dx, dy, 0))
            }
            ancestor = a.superview
        }
        return 0
    }

    /// Puts the radii on the layer: one radius with masked corners when the rounded corners agree, else a
    /// radius for each corner.
    static func apply(_ radii: [CGFloat], to layer: CALayer) {
        let masks: [CACornerMask] = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        let rounded = radii.filter { $0 > 0 }
        if Set(rounded).count <= 1 {
            var mask: CACornerMask = []
            for (r, m) in zip(radii, masks) where r > 0 { mask.insert(m) }
            layer._cornerRadii = nil
            layer.cornerRadius = rounded.first ?? 0
            layer.maskedCorners = rounded.isEmpty ? CACornerMask(masks) : mask
        } else {
            // The compositor's order: top-left, top-right, bottom-right, bottom-left.
            layer._cornerRadii = SIMD4(Float(radii[0]), Float(radii[1]), Float(radii[3]), Float(radii[2]))
            layer.cornerRadius = radii.max() ?? 0
            layer.maskedCorners = CACornerMask(masks)
        }
    }
}

// MARK: Shapes

public struct UIShape: Equatable, UIShapeProvider {
    enum _Kind {
        case rect(radius: CGFloat, curve: UICornerCurve, corners: UIRectCorner)
        case capsule
        case circle
        case fixedRect(CGRect, radius: CGFloat, curve: UICornerCurve, corners: UIRectCorner)
        case path(UIBezierPath)
        case provider(_ProviderBox)
    }

    final class _ProviderBox {
        let resolve: (UIShape.ResolutionContext) -> UIShape.Resolved
        let equals: (_ProviderBox) -> Bool
        let value: Any
        init<P: UIShapeProvider>(_ provider: P) {
            value = provider
            resolve = { provider.resolve(in: $0) }
            equals = { ($0.value as? P) == provider }
        }
    }

    let _kind: _Kind
    var _insets = UIEdgeInsets.zero

    init(_kind: _Kind) { self._kind = _kind }

    public static var rect: UIShape { UIShape(_kind: .rect(radius: 0, curve: .automatic, corners: .allCorners)) }
    public static var capsule: UIShape { UIShape(_kind: .capsule) }
    public static var circle: UIShape { UIShape(_kind: .circle) }
    public static func rect(cornerRadius: CGFloat, cornerCurve: UICornerCurve = .automatic, maskedCorners: UIRectCorner = .allCorners) -> UIShape {
        UIShape(_kind: .rect(radius: max(0, cornerRadius), curve: cornerCurve, corners: maskedCorners))
    }
    public static func fixedRect(_ rect: CGRect, cornerRadius: CGFloat = 0, cornerCurve: UICornerCurve = .automatic,
                                 maskedCorners: UIRectCorner = .allCorners) -> UIShape {
        UIShape(_kind: .fixedRect(rect, radius: max(0, cornerRadius), curve: cornerCurve, corners: maskedCorners))
    }
    public static func path(_ path: UIBezierPath) -> UIShape { UIShape(_kind: .path(path)) }
    public init(_ provider: some UIShapeProvider) {
        if let shape = provider as? UIShape { self = shape; return }
        _kind = .provider(_ProviderBox(provider))
    }

    public func inset(by amount: CGFloat) -> UIShape { inset(by: UIEdgeInsets(top: amount, left: amount, bottom: amount, right: amount)) }
    public func inset(by insets: UIEdgeInsets) -> UIShape {
        var copy = self
        copy._insets = UIEdgeInsets(top: _insets.top + insets.top, left: _insets.left + insets.left,
                                    bottom: _insets.bottom + insets.bottom, right: _insets.right + insets.right)
        return copy
    }

    public func resolve(in context: UIShape.ResolutionContext) -> UIShape.Resolved {
        let content = context.contentShape.boundingRect
        let resolved: UIShape.Resolved
        switch _kind {
        case .rect(let radius, _, let corners):
            resolved = .init(rect: content, radii: Resolved.radii(radius, corners: corners, in: content), shape: self)
        case .capsule:
            let r = min(content.width, content.height) / 2
            resolved = .init(rect: content, radii: [r, r, r, r], shape: self)
        case .circle:
            let d = min(content.width, content.height)
            let square = CGRect(x: content.midX - d / 2, y: content.midY - d / 2, width: d, height: d)
            resolved = .init(rect: square, radii: [d / 2, d / 2, d / 2, d / 2], shape: self)
        case .fixedRect(let rect, let radius, _, let corners):
            resolved = .init(rect: rect, radii: Resolved.radii(radius, corners: corners, in: rect), shape: self)
        case .path(let path):
            resolved = .init(path: path, shape: self)
        case .provider(let box):
            resolved = box.resolve(context)
        }
        return _insets == .zero ? resolved : resolved.inset(by: _insets)
    }

    /// The shape resolved against a rect (a view's bounds).
    func _resolved(in rect: CGRect) -> UIShape.Resolved { resolve(in: ResolutionContext(_contentRect: rect)) }

    public static func == (lhs: UIShape, rhs: UIShape) -> Bool {
        guard lhs._insets == rhs._insets else { return false }
        switch (lhs._kind, rhs._kind) {
        case let (.rect(r1, c1, m1), .rect(r2, c2, m2)): return r1 == r2 && c1 == c2 && m1 == m2
        case (.capsule, .capsule), (.circle, .circle): return true
        case let (.fixedRect(f1, r1, c1, m1), .fixedRect(f2, r2, c2, m2)): return f1 == f2 && r1 == r2 && c1 == c2 && m1 == m2
        case let (.path(p1), .path(p2)): return p1 === p2 || p1.cgPath == p2.cgPath
        case let (.provider(b1), .provider(b2)): return b1 === b2 || b1.equals(b2)
        default: return false
        }
    }

    public var description: String {
        let base: String
        switch _kind {
        case .rect(let r, _, _): base = r == 0 ? "rect" : "rect(cornerRadius: \(r))"
        case .capsule: base = "capsule"
        case .circle: base = "circle"
        case .fixedRect(let rect, let r, _, _): base = "fixedRect(\(rect), cornerRadius: \(r))"
        case .path: base = "path"
        case .provider(let box): base = "\(type(of: box.value))"
        }
        return _insets == .zero ? "UIShape.\(base)" : "UIShape.\(base).inset(by: \(_insets))"
    }
    public var debugDescription: String { description }
}

extension UIShape {
    public struct ResolutionContext {
        let _contentRect: CGRect
        init(_contentRect: CGRect) { self._contentRect = _contentRect }
        /// The shape being filled: the content's bounds, as a rectangle.
        public var contentShape: UIShape.Resolved { Resolved(rect: _contentRect, radii: [0, 0, 0, 0], shape: .rect) }
    }

    public struct Resolved: Equatable {
        enum _Geometry: Equatable {
            /// Radii top-left, top-right, bottom-left, bottom-right.
            case roundedRect(CGRect, radii: [CGFloat])
            case path(UIBezierPath)
            static func == (a: _Geometry, b: _Geometry) -> Bool {
                switch (a, b) {
                case let (.roundedRect(r1, x1), .roundedRect(r2, x2)): return r1 == r2 && x1 == x2
                case let (.path(p1), .path(p2)): return p1 === p2 || p1.cgPath == p2.cgPath
                default: return false
                }
            }
        }
        let _geometry: _Geometry
        let _shape: UIShape

        init(rect: CGRect, radii: [CGFloat], shape: UIShape) {
            let limit = max(0, min(rect.width, rect.height) / 2)
            _geometry = .roundedRect(rect, radii: radii.map { min(max(0, $0), limit) })
            _shape = shape
        }
        init(path: UIBezierPath, shape: UIShape) {
            _geometry = .path(path)
            _shape = shape
        }

        static func radii(_ radius: CGFloat, corners: UIRectCorner, in rect: CGRect) -> [CGFloat] {
            [UIRectCorner.topLeft, .topRight, .bottomLeft, .bottomRight].map { corners.contains($0) ? radius : 0 }
        }

        public var boundingRect: CGRect {
            switch _geometry {
            case .roundedRect(let rect, _): rect
            case .path(let path): path.bounds
            }
        }

        /// Top-left, top-right, bottom-left, bottom-right; nil for a path.
        var _radii: [CGFloat]? {
            if case .roundedRect(_, let radii) = _geometry { return radii }
            return nil
        }

        public var path: UIBezierPath {
            switch _geometry {
            case .roundedRect(let rect, let r): return Self.roundedRectPath(rect, radii: r)
            case .path(let path): return UIBezierPath(cgPath: path.cgPath)
            }
        }

        /// A fixed shape that resolves to this one anywhere.
        public var shape: UIShape {
            switch _geometry {
            case .roundedRect(let rect, let r):
                if Set(r).count == 1 { return .fixedRect(rect, cornerRadius: r[0]) }
                return .path(Self.roundedRectPath(rect, radii: r))
            case .path(let path): return .path(path)
            }
        }

        public func inset(by amount: CGFloat) -> UIShape.Resolved {
            inset(by: UIEdgeInsets(top: amount, left: amount, bottom: amount, right: amount))
        }
        /// A smaller (or, with negative insets, larger) shape: the corners stay concentric with this one's.
        public func inset(by insets: UIEdgeInsets) -> UIShape.Resolved {
            switch _geometry {
            case .roundedRect(let rect, let r):
                let inner = rect.inset(by: insets)
                let shrink = [max(insets.top, insets.left), max(insets.top, insets.right),
                              max(insets.bottom, insets.left), max(insets.bottom, insets.right)]
                return Resolved(rect: inner, radii: zip(r, shrink).map { $0.0 > 0 ? max(0, $0.0 - $0.1) : 0 }, shape: _shape)
            case .path(let path):
                // A path scales about its centre to fit the inset bounding box.
                let box = path.bounds, inner = box.inset(by: insets)
                guard box.width > 0, box.height > 0, inner.width > 0, inner.height > 0 else { return Resolved(path: UIBezierPath(), shape: _shape) }
                let copy = UIBezierPath(cgPath: path.cgPath)
                copy.apply(CGAffineTransform(translationX: -box.minX, y: -box.minY))
                copy.apply(CGAffineTransform(scaleX: inner.width / box.width, y: inner.height / box.height))
                copy.apply(CGAffineTransform(translationX: inner.minX, y: inner.minY))
                return Resolved(path: copy, shape: _shape)
            }
        }

        public var description: String { "<UIShape.Resolved: \(boundingRect) \(_radii.map { "radii \($0)" } ?? "path")>" }
        public var debugDescription: String { description }

        public static func == (lhs: Resolved, rhs: Resolved) -> Bool { lhs._geometry == rhs._geometry }

        /// A rectangle with its own radius at each corner (top-left, top-right, bottom-left, bottom-right).
        static func roundedRectPath(_ rect: CGRect, radii r: [CGFloat]) -> UIBezierPath {
            let path = UIBezierPath()
            let tl = r[0], tr = r[1], bl = r[2], br = r[3]
            path.move(to: CGPoint(x: rect.minX + tl, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
            if tr > 0 { path.addArc(withCenter: CGPoint(x: rect.maxX - tr, y: rect.minY + tr), radius: tr, startAngle: -.pi / 2, endAngle: 0, clockwise: true) }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
            if br > 0 { path.addArc(withCenter: CGPoint(x: rect.maxX - br, y: rect.maxY - br), radius: br, startAngle: 0, endAngle: .pi / 2, clockwise: true) }
            path.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
            if bl > 0 { path.addArc(withCenter: CGPoint(x: rect.minX + bl, y: rect.maxY - bl), radius: bl, startAngle: .pi / 2, endAngle: .pi, clockwise: true) }
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + tl))
            if tl > 0 { path.addArc(withCenter: CGPoint(x: rect.minX + tl, y: rect.minY + tl), radius: tl, startAngle: .pi, endAngle: 3 * .pi / 2, clockwise: true) }
            path.close()
            return path
        }
    }
}

extension UICornerCurve {
    public var description: String {
        switch self {
        case .automatic: "automatic"
        case .circular: "circular"
        case .continuous: "continuous"
        }
    }
    public var debugDescription: String { "UICornerCurve.\(description)" }
}
