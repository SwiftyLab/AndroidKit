import Foundation
import CoreGraphics
import UIKitFoundationShims
import Rasterizer
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// The region text is laid out in: a size, the padding at each line fragment's ends, a line limit, and
/// exclusion paths the text flows around. A dimension of 0 means no limit, as for TextKit 2's containers.
open class NSTextContainer: NSObject, NSTextLayoutOrientationProvider {
    private var _size: CGSize
    private weak var _layoutManager: NSLayoutManager?
    /// The text view whose width or height the container tracks, and which shows its text.
    weak var _textView: UITextView?
    /// The exclusion paths flattened into polygons (container coordinates), made on first use.
    private var _exclusionPolygons: [[CGPoint]]?

    public init(size: CGSize) {
        _size = size
        super.init()
    }

    public override init() {
        _size = .zero
        super.init()
    }

    public required init(coder: NSCoder) {
        _size = .zero
        super.init()
    }

    open var size: CGSize {
        get { _size }
        set {
            guard newValue != _size else { return }
            let old = _size
            _size = newValue
            _geometryChanged(from: old)
        }
    }

    open var lineFragmentPadding: CGFloat = 5 { didSet { if lineFragmentPadding != oldValue { _geometryChanged(from: _size) } } }
    open var maximumNumberOfLines: Int = 0 { didSet { if maximumNumberOfLines != oldValue { _geometryChanged(from: _size) } } }
    open var lineBreakMode: NSLineBreakMode = .byWordWrapping { didSet { if lineBreakMode != oldValue { _geometryChanged(from: _size) } } }

    open var exclusionPaths: [UIBezierPath] = [] {
        didSet {
            _exclusionPolygons = nil
            _geometryChanged(from: _size)
        }
    }

    open var widthTracksTextView = false { didSet { _trackingChanged() } }
    open var heightTracksTextView = false { didSet { _trackingChanged() } }

    private func _trackingChanged() {
        guard let view = _textView else { return }
        MainActor.assumeIsolated { view._containerTrackingChanged() }
    }

    open var layoutManager: NSLayoutManager? {
        get { _layoutManager }
        set { _layoutManager = newValue }
    }

    /// The TextKit 2 layout manager laying text out in this container, which sets it (`textContainer`).
    open var textLayoutManager: NSTextLayoutManager? { _textLayoutManager }
    weak var _textLayoutManager: NSTextLayoutManager?

    open var layoutOrientation: NSLayoutManager.TextLayoutOrientation { .horizontal }

    /// A rectangle with no exclusion paths.
    open var isSimpleRectangularTextContainer: Bool { exclusionPaths.isEmpty }

    /// Puts the container (and the other containers of its layout manager, with its text storage) under
    /// `newLayoutManager`.
    open func replaceLayoutManager(_ newLayoutManager: NSLayoutManager) {
        guard let old = _layoutManager, old !== newLayoutManager else {
            if _layoutManager == nil { newLayoutManager.addTextContainer(self) }
            return
        }
        let containers = old.textContainers
        let storage = old.textStorage
        storage?.removeLayoutManager(old)
        while !old.textContainers.isEmpty { old.removeTextContainer(at: old.textContainers.count - 1) }
        for c in containers { newLayoutManager.addTextContainer(c) }
        storage?.addLayoutManager(newLayoutManager)
    }

    private func _geometryChanged(from oldSize: CGSize) {
        _textLayoutManager?._containerGeometryChanged()
        guard let lm = _layoutManager else { return }
        lm.textContainerChangedGeometry(self)
        if let delegate = lm.delegate { delegate.layoutManager(lm, textContainer: self, didChangeGeometryFrom: oldSize) }
    }

    /// The size used for layout: 0 (or less) means unlimited.
    var _layoutSize: CGSize {
        CGSize(width: _size.width > 0 ? _size.width : .greatestFiniteMagnitude,
               height: _size.height > 0 ? _size.height : .greatestFiniteMagnitude)
    }

    /// The widest part of `proposedRect` (clipped to the container) that no exclusion path covers, from the
    /// left. `remainingRect` gets what's left to the right of it, past the next exclusion, or `.zero`.
    open func lineFragmentRect(forProposedRect proposedRect: CGRect, at characterIndex: Int, writingDirection baseWritingDirection: NSWritingDirection,
                               remaining remainingRect: UnsafeMutablePointer<CGRect>?) -> CGRect {
        remainingRect?.pointee = .zero
        let limits = _layoutSize
        var rect = proposedRect
        rect.origin.x = max(0, rect.minX)
        let maxX = min(proposedRect.maxX, limits.width)
        rect.size.width = max(0, maxX - rect.minX)
        if rect.minY < 0 || rect.maxY > limits.height + 0.001 || rect.width <= 0 { return .zero }
        guard !exclusionPaths.isEmpty else { return rect }
        // Free intervals in the band, from left to right.
        var blocked = _exclusionIntervals(minY: rect.minY, maxY: rect.maxY)
        blocked.sort { $0.lowerBound < $1.lowerBound }
        var free: [ClosedRange<CGFloat>] = []
        var x = rect.minX
        for b in blocked {
            if b.lowerBound > x { free.append(x...min(b.lowerBound, rect.maxX)) }
            x = max(x, b.upperBound)
            if x >= rect.maxX { break }
        }
        if x < rect.maxX { free.append(x...rect.maxX) }
        // Gaps too narrow for a character between the paddings are skipped.
        let minimum = 2 * lineFragmentPadding + 4
        free.removeAll { $0.upperBound - $0.lowerBound < minimum }
        guard let first = free.first else { return .zero }
        if free.count > 1, let remainingRect {
            let next = free[1]
            remainingRect.pointee = CGRect(x: next.lowerBound, y: rect.minY, width: rect.maxX - next.lowerBound, height: rect.height)
        }
        return CGRect(x: first.lowerBound, y: rect.minY, width: first.upperBound - first.lowerBound, height: rect.height)
    }

    /// The horizontal extents the exclusion paths cover between `minY` and `maxY`.
    func _exclusionIntervals(minY: CGFloat, maxY: CGFloat) -> [ClosedRange<CGFloat>] {
        if _exclusionPolygons == nil {
            _exclusionPolygons = exclusionPaths.flatMap { path in
                path.cgPath.rasterizerPath().flattened(tolerance: 0.25).map { $0.points.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) } }
            }
        }
        var result: [ClosedRange<CGFloat>] = []
        for polygon in _exclusionPolygons ?? [] where polygon.count > 1 {
            var lo = CGFloat.infinity, hi = -CGFloat.infinity
            for i in polygon.indices {
                let a = polygon[i], b = polygon[(i + 1) % polygon.count]
                // The part of edge a→b inside the band.
                let y0 = min(a.y, b.y), y1 = max(a.y, b.y)
                guard y1 >= minY, y0 <= maxY else { continue }
                if a.y == b.y {
                    lo = min(lo, a.x, b.x); hi = max(hi, a.x, b.x)
                    continue
                }
                let t0 = max(0, min(1, (minY - a.y) / (b.y - a.y))), t1 = max(0, min(1, (maxY - a.y) / (b.y - a.y)))
                let xa = a.x + (b.x - a.x) * t0, xb = a.x + (b.x - a.x) * t1
                lo = min(lo, xa, xb); hi = max(hi, xa, xb)
                // Endpoints inside the band.
                if a.y >= minY, a.y <= maxY { lo = min(lo, a.x); hi = max(hi, a.x) }
                if b.y >= minY, b.y <= maxY { lo = min(lo, b.x); hi = max(hi, b.x) }
            }
            if lo <= hi { result.append(lo...hi) }
        }
        return result
    }

    // MARK: @generated stubs begin NSTextContainer
    // MARK: @generated stubs end
}
