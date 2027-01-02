// The views a map shows for its annotations: a plain image view, the balloon marker, and the user-location dot.
// AndroidKit draws them, over the tiles, like any other UIView.

import Foundation
import CoreLocation
import UIKit

/// The order of annotation views front to back: higher draws on top.
public struct MKAnnotationViewZPriority: RawRepresentable, Hashable, Comparable, Sendable {
    public var rawValue: Float
    public init(rawValue: Float) { self.rawValue = rawValue }
    public init(_ rawValue: Float) { self.rawValue = rawValue }

    public static let max = MKAnnotationViewZPriority(rawValue: 1000)
    public static let defaultSelected = MKAnnotationViewZPriority(rawValue: 1000)
    public static let defaultUnselected = MKAnnotationViewZPriority(rawValue: 500)
    public static let min = MKAnnotationViewZPriority(rawValue: 0)

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// How much a view matters when views overlap: a lower one hides behind a higher one. `required` always shows.
public struct MKFeatureDisplayPriority: RawRepresentable, Hashable, Comparable, Sendable {
    public var rawValue: Float
    public init(rawValue: Float) { self.rawValue = rawValue }
    public init(_ rawValue: Float) { self.rawValue = rawValue }

    public static let required = MKFeatureDisplayPriority(rawValue: 1000)
    public static let defaultHigh = MKFeatureDisplayPriority(rawValue: 750)
    public static let defaultLow = MKFeatureDisplayPriority(rawValue: 250)

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

extension MKAnnotationView {
    /// The shape that counts when deciding whether views overlap.
    public enum CollisionMode: Int, Sendable {
        case rectangle = 0
        case circle = 1
        case none = 2
    }

    public enum DragState: UInt, Sendable {
        case none = 0, starting, dragging, canceling, ending
    }
}

public typealias MKAnnotationViewCollisionMode = MKAnnotationView.CollisionMode
public typealias MKAnnotationViewDragState = MKAnnotationView.DragState

/// Whether a marker shows its title under it.
public enum MKFeatureVisibility: Int, Sendable {
    case adaptive = 0
    case hidden = 1
    case visible = 2
}

/// A view for an annotation. By default it shows `image`, sized to the image and centered on the annotation's
/// point (moved by `centerOffset`); subclasses draw whatever they like.
@preconcurrency @MainActor open class MKAnnotationView: UIView {
    open var reuseIdentifier: String? { _reuseIdentifier }
    private let _reuseIdentifier: String?

    open var annotation: (any MKAnnotation)?

    /// The image the view shows; setting one sizes the view to it.
    open var image: UIImage? {
        didSet {
            layer.contents = image?.cgImage
            layer.contentsScale = image?.scale ?? 1
            if let image { bounds.size = image.size }
        }
    }

    /// Where the view's center sits relative to the annotation's point, in points.
    open var centerOffset: CGPoint = .zero { didSet { _mapView?._positionAnnotationViews() } }
    open var calloutOffset: CGPoint = .zero
    open var isEnabled = true
    open var isHighlighted = false
    open var canShowCallout = false
    open var leftCalloutAccessoryView: UIView?
    open var rightCalloutAccessoryView: UIView?
    open var detailCalloutAccessoryView: UIView?
    open var isDraggable = false
    open var dragState: MKAnnotationView.DragState = .none
    open func setDragState(_ newDragState: MKAnnotationView.DragState, animated: Bool) { dragState = newDragState }

    open var zPriority: MKAnnotationViewZPriority = .defaultUnselected { didSet { _mapView?._orderAnnotationViews() } }
    open var selectedZPriority: MKAnnotationViewZPriority = .defaultSelected { didSet { _mapView?._orderAnnotationViews() } }
    open var displayPriority: MKFeatureDisplayPriority = .required { didSet { _mapView?._resolveCollisions() } }
    open var collisionMode: MKAnnotationView.CollisionMode = .rectangle
    open var clusteringIdentifier: String?
    /// Where the selection accessory sits relative to the view.
    open var accessoryOffset: CGPoint = .zero
    /// The view of the cluster this view's annotation is in. The map doesn't cluster annotations, so it's nil.
    open internal(set) weak var cluster: MKAnnotationView?

    private var _selected = false
    open var isSelected: Bool {
        get { _selected }
        set { setSelected(newValue, animated: false) }
    }

    /// Selects or deselects the view; subclasses override it to change their look, calling super.
    open func setSelected(_ selected: Bool, animated: Bool) {
        _selected = selected
        _mapView?._orderAnnotationViews()
    }

    weak var _mapView: MKMapView?
    /// The opacity to restore when the map stops hiding the view for overlapping another.
    var _collisionAlpha: Float?

    public init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        self.annotation = annotation
        _reuseIdentifier = reuseIdentifier
        super.init(frame: .zero)
        _commonInit()
    }

    public override convenience init(frame: CGRect) {
        self.init(annotation: nil, reuseIdentifier: nil)
        self.frame = frame
    }

    /// How MKMapView makes a view of a registered class (Swift can only construct a class from a metatype
    /// through a `required` initializer). Subclasses inherit it as long as they declare no designated
    /// initializers, or override `init(annotation:reuseIdentifier:)` and `init(coder:)`.
    public required convenience init(_annotation annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        self.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
    }

    public required init?(coder: NSCoder) {
        _reuseIdentifier = nil
        super.init(coder: coder)
        _commonInit()
    }

    func _commonInit() {
        backgroundColor = .clear
    }

    /// Called before a dequeued view is given a new annotation.
    open func prepareForReuse() {
        isHighlighted = false
        _selected = false
    }

    /// Called just before the view appears on the map.
    open func prepareForDisplay() {}
}

/// The balloon marker iOS shows by default: a colored pin with a glyph (text, an image or a dot), and the
/// annotation's title under it.
@preconcurrency @MainActor open class MKMarkerAnnotationView: MKAnnotationView {
    open var markerTintColor: UIColor? { didSet { setNeedsDisplay() } }
    open var glyphTintColor: UIColor? { didSet { setNeedsDisplay() } }
    open var glyphText: String? { didSet { setNeedsDisplay() } }
    open var glyphImage: UIImage? { didSet { setNeedsDisplay() } }
    open var selectedGlyphImage: UIImage? { didSet { setNeedsDisplay() } }
    open var titleVisibility: MKFeatureVisibility = .adaptive { didSet { _updateTitle() } }
    open var subtitleVisibility: MKFeatureVisibility = .adaptive
    open var animatesWhenAdded = false

    private let _titleLabel = UILabel()

    static let _size = CGSize(width: 30, height: 40)
    static let _selectedSize = CGSize(width: 40, height: 54)

    open override var annotation: (any MKAnnotation)? { didSet { _updateTitle() } }

    override func _commonInit() {
        super._commonInit()
        bounds.size = Self._size
        centerOffset = CGPoint(x: 0, y: -Self._size.height / 2)
        _titleLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        _titleLabel.textAlignment = .center
        _titleLabel.textColor = .label
        addSubview(_titleLabel)
        _updateTitle()
    }

    open override func setSelected(_ selected: Bool, animated: Bool) {
        let size = selected ? Self._selectedSize : Self._size
        bounds.size = size
        centerOffset = CGPoint(x: 0, y: -size.height / 2)
        super.setSelected(selected, animated: animated)
        setNeedsDisplay()
        setNeedsLayout()
    }

    private func _updateTitle() {
        let title = annotation?.title ?? nil
        _titleLabel.text = title
        _titleLabel.isHidden = title == nil || titleVisibility == .hidden
        setNeedsLayout()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let fitting = _titleLabel.sizeThatFits(CGSize(width: 120, height: 40))
        let width = min(fitting.width, 120)
        _titleLabel.frame = CGRect(x: (bounds.width - width) / 2, y: bounds.height + 2, width: width, height: fitting.height)
    }

    open override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width, h = bounds.height
        let radius = w / 2
        // The head, and a tail narrowing to the bottom center, where the coordinate is.
        let path = CGMutablePath()
        path.addArc(center: CGPoint(x: w / 2, y: radius), radius: radius - 1, startAngle: .pi * 0.8, endAngle: .pi * 0.2, clockwise: false)
        path.addLine(to: CGPoint(x: w / 2, y: h - 1))
        path.closeSubpath()
        ctx.addPath(path)
        ctx.setFillColor((markerTintColor ?? .systemRed).cgColor)
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(UIColor(white: 0, alpha: 0.15).cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()

        let glyphColor = glyphTintColor ?? .white
        let head = CGRect(x: w * 0.2, y: radius - w * 0.3, width: w * 0.6, height: w * 0.6)
        if let image = (isSelected ? selectedGlyphImage ?? glyphImage : glyphImage) {
            image.withTintColor(glyphColor).draw(in: head)
        } else if let text = glyphText, !text.isEmpty {
            let font = UIFont.systemFont(ofSize: w * 0.4, weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: glyphColor]
            let size = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(at: CGPoint(x: (w - size.width) / 2, y: radius - size.height / 2), withAttributes: attrs)
        } else {
            ctx.setFillColor(glyphColor.cgColor)
            ctx.fillEllipse(in: head.insetBy(dx: w * 0.15, dy: w * 0.15))
        }
    }
}

/// The dot the map shows for the user's location, in the tint color.
@preconcurrency @MainActor open class MKUserLocationView: MKAnnotationView {
    override func _commonInit() {
        super._commonInit()
        bounds.size = CGSize(width: 22, height: 22)
        zPriority = .max
        displayPriority = .required
    }

    open override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(UIColor.white.cgColor)
        ctx.fillEllipse(in: bounds.insetBy(dx: 1, dy: 1))
        ctx.setFillColor((tintColor ?? .systemBlue).cgColor)
        ctx.fillEllipse(in: bounds.insetBy(dx: 4, dy: 4))
    }
}
