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

/// iOS's segmented control: a gray rounded track holding the segments' titles or images, with a raised white
/// (dark gray in dark mode) indicator under the selected one that slides to a newly selected segment. Thin
/// dividers separate segments away from the indicator. Touching the selected segment and dragging moves the
/// indicator along; touching another segment highlights it and selects it on touch up. Selecting sends the
/// segment's `UIAction` (if it has one), then `.valueChanged` and `.primaryActionTriggered`. A momentary control
/// sends them on every tap and has a `selectedSegmentIndex` only while they run. Each segment is a button for
/// screen readers.
///
/// That's iOS's look. The theme has its measurements and colors (`UITheme.Controls.SegmentedControl`), and can give it
/// Material's: a connected button group, where each segment is a button with a small gap to the next. The selected one is
/// a capsule in another color, the pressed one has smaller inner corners and a state layer, and nothing slides. A momentary
/// control's segments only look pressed.
@preconcurrency @MainActor open class UISegmentedControl: UIControl, UISpringLoadedInteractionSupporting {
    private static let _indicatorInset: CGFloat = 2
    private static let _dividerHeight: CGFloat = 16

    struct _Segment {
        var title: String?
        var image: UIImage?
        var action: UIAction?
        var isEnabled = true
        /// A fixed width, or 0 to size automatically.
        var width: CGFloat = 0
        var contentOffset: CGSize = .zero
    }

    private var _segments: [_Segment] = []
    private var _selectedIndex = UISegmentedControl.noSegment
    private var _contentViews: [UIView] = []
    private var _dividers: [UIImageView] = []
    private let _background = UIImageView()
    private let _indicator = UIView()
    /// The segments' buttons, in themes with connected buttons.
    private(set) var _buttons: [_ConnectedButton] = []
    /// The theme's style that the control is laid out with.
    private var _style = UITheme.current._control(\.segmentedControl)

    private var _titleAttributes: [UInt: [NSAttributedString.Key: Any]] = [:]
    private var _backgroundImages: [String: UIImage] = [:]
    private var _dividerImages: [String: UIImage] = [:]
    private var _positionAdjustments: [String: UIOffset] = [:]

    /// The segment under the finger while it's down, and whether the touch began on the selected segment
    /// (then dragging moves the indicator).
    private var _highlightedIndex: Int?
    private var _draggingSelection = false
    private var _dragTarget: Int?
    /// While a momentary control's segment is pressed, the indicator shows under it.
    private var _momentaryShown: Int?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public init(items: [Any]?) {
        super.init(frame: .zero)
        _setUp()
        for item in items ?? [] {
            switch item {
            case let image as UIImage: _segments.append(_Segment(image: image))
            case let action as UIAction: _segments.append(_Segment(title: action.title.isEmpty ? nil : action.title, image: action.image, action: action))
            default: _segments.append(_Segment(title: item as? String ?? "\(item)"))
            }
        }
        _rebuild()
        frame.size = intrinsicContentSize
    }

    public convenience init(frame: CGRect, actions: [UIAction]) {
        self.init(frame: frame)
        for (i, action) in actions.enumerated() {
            _segments.insert(_Segment(title: action.title.isEmpty ? nil : action.title, image: action.image, action: action), at: i)
        }
        _rebuild()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        _background.isUserInteractionEnabled = false
        _background.clipsToBounds = true
        _indicator.isUserInteractionEnabled = false
        _indicator.layer.shadowColor = UIColor.black.cgColor
        _indicator.layer.shadowOpacity = 0.12
        _indicator.layer.shadowOffset = CGSize(width: 0, height: 3)
        _indicator.layer.shadowRadius = 4
        addSubview(_background)
        addSubview(_indicator)
        _updateAppearance()
    }

    /// Takes the theme's style, and the size that goes with it if the control had the last style's.
    private func _updateStyle() {
        let style = traitCollection.theme._control(\.segmentedControl)
        if style != _style {
            let hadItsSize = bounds.size == intrinsicContentSize
            _style = style
            if hadItsSize { _resize(to: intrinsicContentSize) }
        }
        _rebuild()
    }

    // MARK: Segments

    public class var noSegment: Int { -1 }

    open var numberOfSegments: Int { _segments.count }

    private func _insert(_ segment: _Segment, at index: Int, animated: Bool) {
        let i = max(0, min(index, _segments.count))
        _segments.insert(segment, at: i)
        if _selectedIndex >= i, _selectedIndex != UISegmentedControl.noSegment { _selectedIndex += 1 }
        _rebuild()
        if animated, window != nil {
            let view = _contentViews[i]
            view.alpha = 0
            UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction]) { view.alpha = 1 }
        }
    }

    open func insertSegment(withTitle title: String?, at segment: Int, animated: Bool) {
        _insert(_Segment(title: title), at: segment, animated: animated)
    }

    open func insertSegment(with image: UIImage?, at segment: Int, animated: Bool) {
        _insert(_Segment(image: image), at: segment, animated: animated)
    }

    open func insertSegment(action: UIAction, at segment: Int, animated: Bool) {
        _insert(_Segment(title: action.title.isEmpty ? nil : action.title, image: action.image, action: action), at: segment, animated: animated)
    }

    open func removeSegment(at segment: Int, animated: Bool) {
        guard _segments.indices.contains(segment) else { return }
        _segments.remove(at: segment)
        if _selectedIndex == segment { _selectedIndex = UISegmentedControl.noSegment }
        else if _selectedIndex > segment { _selectedIndex -= 1 }
        _rebuild()
    }

    open func removeAllSegments() {
        _segments.removeAll()
        _selectedIndex = UISegmentedControl.noSegment
        _rebuild()
    }

    open func setTitle(_ title: String?, forSegmentAt segment: Int) {
        _requireSegment(segment)
        _segments[segment].title = title
        _segments[segment].image = nil
        _rebuild()
    }

    open func titleForSegment(at segment: Int) -> String? {
        _requireSegment(segment)
        return _segments[segment].title
    }

    /// As on iOS, these segment accessors end the app for a segment the control doesn't have.
    private func _requireSegment(_ segment: Int) {
        precondition(_segments.indices.contains(segment), "UIKit: segment \(segment) is out of bounds: the control has \(_segments.count)")
    }

    open func setImage(_ image: UIImage?, forSegmentAt segment: Int) {
        guard _segments.indices.contains(segment) else { return }
        _segments[segment].image = image
        _segments[segment].title = nil
        _rebuild()
    }

    open func imageForSegment(at segment: Int) -> UIImage? { _segments.indices.contains(segment) ? _segments[segment].image : nil }

    open func setAction(_ action: UIAction, forSegmentAt segment: Int) {
        guard _segments.indices.contains(segment) else { return }
        _segments[segment] = _Segment(title: action.title.isEmpty ? nil : action.title, image: action.image, action: action,
                                      isEnabled: _segments[segment].isEnabled, width: _segments[segment].width,
                                      contentOffset: _segments[segment].contentOffset)
        _rebuild()
    }

    open func actionForSegment(at segment: Int) -> UIAction? { _segments.indices.contains(segment) ? _segments[segment].action : nil }

    open func segmentIndex(identifiedBy actionIdentifier: UIAction.Identifier) -> Int {
        _segments.firstIndex { $0.action?.identifier == actionIdentifier } ?? UISegmentedControl.noSegment
    }

    open func setEnabled(_ enabled: Bool, forSegmentAt segment: Int) {
        guard _segments.indices.contains(segment) else { return }
        _segments[segment].isEnabled = enabled
        _updateAppearance()
    }

    open func isEnabledForSegment(at segment: Int) -> Bool {
        _requireSegment(segment)
        return _segments[segment].isEnabled
    }

    open func setWidth(_ width: CGFloat, forSegmentAt segment: Int) {
        guard _segments.indices.contains(segment) else { return }
        _segments[segment].width = max(0, width)
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    open func widthForSegment(at segment: Int) -> CGFloat { _segments.indices.contains(segment) ? _segments[segment].width : 0 }

    open func setContentOffset(_ offset: CGSize, forSegmentAt segment: Int) {
        guard _segments.indices.contains(segment) else { return }
        _segments[segment].contentOffset = offset
        setNeedsLayout()
    }

    open func contentOffsetForSegment(at segment: Int) -> CGSize { _segments.indices.contains(segment) ? _segments[segment].contentOffset : .zero }

    open var apportionsSegmentWidthsByContent = false { didSet { invalidateIntrinsicContentSize(); setNeedsLayout() } }

    // MARK: Selection

    open var selectedSegmentIndex: Int {
        get { _selectedIndex }
        set {
            let index = _segments.indices.contains(newValue) ? newValue : UISegmentedControl.noSegment
            guard index != _selectedIndex else { return }
            _selectedIndex = index
            _AccessibilityTree.setNeedsUpdate()
            _updateAppearance()
            _layoutParts()
        }
    }

    open var isMomentary = false { didSet { _updateAppearance() } }
    open var isSpringLoaded = false

    /// The segment the indicator sits under, if any.
    private var _shownIndex: Int? {
        if let target = _dragTarget { return target }
        if isMomentary { return _style.buttons == nil ? _momentaryShown : nil }
        return _selectedIndex == UISegmentedControl.noSegment ? nil : _selectedIndex
    }

    // MARK: Appearance

    open var selectedSegmentTintColor: UIColor? {
        didSet {
            _updateAppearance()
            _appearanceDidSet(.segmentSelectedTint, \UISegmentedControl.selectedSegmentTintColor)
        }
    }

    open func setTitleTextAttributes(_ attributes: [NSAttributedString.Key: Any]?, for state: UIControl.State) {
        _titleAttributes[state.rawValue] = attributes
        _rebuild()
        _appearanceDidSet(_AppearanceKey(slot: .segmentTitleAttributes, a: Int(state.rawValue))) {
            ($0 as? UISegmentedControl)?.setTitleTextAttributes(attributes, for: state)
        }
    }

    open func titleTextAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any]? { _titleAttributes[state.rawValue] }

    private static func _key(_ a: UInt, _ b: UInt) -> String { "\(a)-\(b)" }

    open func setBackgroundImage(_ backgroundImage: UIImage?, for state: UIControl.State, barMetrics: UIBarMetrics) {
        _backgroundImages[Self._key(state.rawValue, UInt(barMetrics.rawValue))] = backgroundImage
        _updateAppearance()
        _appearanceDidSet(_AppearanceKey(slot: .segmentBackgroundImage, a: Int(state.rawValue), b: barMetrics.rawValue)) {
            ($0 as? UISegmentedControl)?.setBackgroundImage(backgroundImage, for: state, barMetrics: barMetrics)
        }
    }

    open func backgroundImage(for state: UIControl.State, barMetrics: UIBarMetrics) -> UIImage? {
        _backgroundImages[Self._key(state.rawValue, UInt(barMetrics.rawValue))]
    }

    open func setDividerImage(_ dividerImage: UIImage?, forLeftSegmentState leftState: UIControl.State, rightSegmentState rightState: UIControl.State, barMetrics: UIBarMetrics) {
        _dividerImages[Self._key(leftState.rawValue, rightState.rawValue) + "-\(barMetrics.rawValue)"] = dividerImage
        _updateAppearance()
        _appearanceDidSet(_AppearanceKey(slot: .segmentDividerImage, a: Int(leftState.rawValue), b: Int(rightState.rawValue), c: barMetrics.rawValue)) {
            ($0 as? UISegmentedControl)?.setDividerImage(dividerImage, forLeftSegmentState: leftState, rightSegmentState: rightState, barMetrics: barMetrics)
        }
    }

    open func dividerImage(forLeftSegmentState leftState: UIControl.State, rightSegmentState rightState: UIControl.State, barMetrics: UIBarMetrics) -> UIImage? {
        _dividerImages[Self._key(leftState.rawValue, rightState.rawValue) + "-\(barMetrics.rawValue)"]
    }

    open func setContentPositionAdjustment(_ adjustment: UIOffset, forSegmentType leftCenterRightOrAlone: UISegmentedControl.Segment, barMetrics: UIBarMetrics) {
        _positionAdjustments["\(leftCenterRightOrAlone.rawValue)-\(barMetrics.rawValue)"] = adjustment
        setNeedsLayout()
        _appearanceDidSet(_AppearanceKey(slot: .segmentContentAdjustment, a: leftCenterRightOrAlone.rawValue, b: barMetrics.rawValue)) {
            ($0 as? UISegmentedControl)?.setContentPositionAdjustment(adjustment, forSegmentType: leftCenterRightOrAlone, barMetrics: barMetrics)
        }
    }

    open func contentPositionAdjustment(forSegmentType leftCenterRightOrAlone: UISegmentedControl.Segment, barMetrics: UIBarMetrics) -> UIOffset {
        _positionAdjustments["\(leftCenterRightOrAlone.rawValue)-\(barMetrics.rawValue)"] ?? .zero
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _updateAppearance()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _updateStyle()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateStyle()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        _updateAppearance()
    }

    /// A segment's state for its title attributes.
    private func _state(ofSegment i: Int) -> UIControl.State {
        if !isEnabled || !_segments[i].isEnabled { return .disabled }
        var s: UIControl.State = []
        if _shownIndex == i { s.insert(.selected) }
        if _highlightedIndex == i && _pressedInside && !_draggingSelection { s.insert(.highlighted) }
        return s
    }

    /// The title attributes for a state: what was set for it (selected and highlighted fall back to selected),
    /// over what was set for `.normal`, over the theme's.
    private func _attributes(for state: UIControl.State) -> [NSAttributedString.Key: Any] {
        let traits = traitCollection
        let selected = state.contains(.selected), title = selected ? _style.selectedTitle : _style.title
        var color = (selected ? _style.selectedContent : _style.content).resolved(state.contains(.disabled) ? .disabled : .normal, with: traits)
        // The theme's color goes with its own selection, and not with one the app colors.
        if selected, _style.buttons != nil, let own = selectedSegmentTintColor?.resolvedColor(with: traits), own._a > 0.5 { color = own._contrasting }
        var result: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: title.size, weight: title.weight), .foregroundColor: color]
        func merge(_ s: UIControl.State) { if let a = _titleAttributes[s.rawValue] { result.merge(a) { $1 } } }
        merge(.normal)
        if selected { merge(.selected) }
        if state.contains(.highlighted) { merge(.highlighted) }
        if state.contains(.disabled) { merge(.disabled) }
        if state == [.selected, .highlighted] { merge([.selected, .highlighted]) }
        if let color = result[.foregroundColor] as? UIColor { result[.foregroundColor] = color.resolvedColor(with: traits) }
        return result
    }

    /// Makes one content view per segment (a label or an image view) and the dividers between them.
    private func _rebuild() {
        for v in _contentViews { v.removeFromSuperview() }
        for d in _dividers { d.removeFromSuperview() }
        // Buttons stay as they are, so that a title set during a press doesn't interrupt their state layers.
        let buttons = _style.buttons == nil ? 0 : _segments.count
        while _buttons.count > buttons { _buttons.removeLast().removeFromSuperview() }
        while _buttons.count < buttons {
            let button = _ConnectedButton()
            insertSubview(button, aboveSubview: _buttons.last ?? _background)
            _buttons.append(button)
        }
        _contentViews = _segments.map { segment -> UIView in
            if let image = segment.image {
                let view = UIImageView(image: image.renderingMode == .automatic ? image.withRenderingMode(.alwaysTemplate) : image)
                view.contentMode = .center
                return view
            }
            let label = UILabel()
            label.textAlignment = .center
            label.lineBreakMode = .byTruncatingTail
            return label
        }
        for v in _contentViews {
            v.isUserInteractionEnabled = false
            addSubview(v)
        }
        _dividers = (0..<max(0, _segments.count - 1)).map { _ in
            let d = UIImageView()
            d.isUserInteractionEnabled = false
            insertSubview(d, belowSubview: _indicator)
            return d
        }
        if !_segments.indices.contains(_selectedIndex) { _selectedIndex = UISegmentedControl.noSegment }
        _AccessibilityTree.setNeedsUpdate()
        _updateAppearance()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    private func _updateAppearance() {
        let traits = traitCollection
        if let image = _backgroundImages[Self._key(state.rawValue, 0)] ?? _backgroundImages[Self._key(0, 0)] {
            _background.image = image
            _background.backgroundColor = nil
        } else {
            _background.image = nil
            _background.backgroundColor = _style.buttons == nil ? _style.track.resolved(_styleState, with: traits) : nil
        }
        _indicator.backgroundColor = _style.selection.resolved(_styleState, own: selectedSegmentTintColor, with: traits)
        _indicator.isHidden = _shownIndex == nil || !_backgroundImages.isEmpty || _style.buttons != nil
        _indicator.alpha = isEnabled ? 1 : _style.disabledSelectionOpacity
        _updateButtons()
        for (i, view) in _contentViews.enumerated() where i < _segments.count {
            let state = _state(ofSegment: i)
            let attributes = _attributes(for: state)
            if let label = view as? UILabel {
                label.attributedText = NSAttributedString(string: _segments[i].title ?? "", attributes: attributes)
            } else if let imageView = view as? UIImageView {
                imageView.tintColor = (attributes[.foregroundColor] as? UIColor) ?? .label
            }
            // A pressed segment that isn't selected dims its content, unless it has a state layer.
            view.alpha = state.contains(.highlighted) && !state.contains(.selected) && _style.buttons == nil ? 0.35 : 1
        }
        for (i, divider) in _dividers.enumerated() {
            let left = _state(ofSegment: i), right = _state(ofSegment: i + 1)
            if let image = _dividerImages[Self._key(left.rawValue, right.rawValue) + "-0"] ?? _dividerImages[Self._key(0, 0) + "-0"] {
                divider.image = image
                divider.backgroundColor = nil
                divider.alpha = 1
            } else {
                divider.image = nil
                divider.backgroundColor = UIColor.separator.resolvedColor(with: traits)
                // Dividers next to the indicator or a pressed segment fade out.
                let near = [i, i + 1].contains { _shownIndex == $0 || (_highlightedIndex == $0 && _pressedInside && !_draggingSelection) }
                divider.alpha = near || _style.buttons != nil || _style.showsDividers == false ? 0 : 1
            }
        }
        setNeedsLayout()
    }

    /// The segment under the finger: while the selection is dragged that's where it is now, not where the drag began.
    private func _isPressed(_ i: Int) -> Bool { _draggingSelection ? _dragTarget == i : _highlightedIndex == i && _pressedInside }

    private func _updateButtons() {
        let traits = traitCollection
        for (i, button) in _buttons.enumerated() where i < _segments.count {
            let state = _state(ofSegment: i), isSelected = _shownIndex == i
            let interaction: UITheme._InteractionState = state.contains(.disabled) ? .disabled : .normal
            button.isHidden = !_backgroundImages.isEmpty
            button.update(for: self, isPressed: _isPressed(i), isFocused: isFocused && isSelected,
                          color: isSelected ? _style.selection.resolved(interaction, own: selectedSegmentTintColor, with: traits)
                              : _style.track.resolved(interaction, with: traits),
                          content: (_attributes(for: state)[.foregroundColor] as? UIColor) ?? .label)
        }
    }

    private func _layoutButtons(_ frames: [CGRect]) {
        guard let style = _style.buttons else { return }
        let shapes = traitCollection.theme.shapes, isMirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
        for (i, button) in _buttons.enumerated() where i < frames.count {
            let first = i == 0, last = i == frames.count - 1
            button.layout(in: frames[i], isFirst: isMirrored ? last : first, isLast: isMirrored ? first : last, isPressed: _isPressed(i), style: style,
                          outerCorner: _style.trackCorner, ownCorner: _shownIndex == i ? _style.selectionCorner : nil, shapes: shapes)
        }
    }

    // MARK: Layout

    private func _contentWidth(_ i: Int) -> CGFloat {
        let segment = _segments[i]
        if let image = segment.image { return image.size.width }
        let attributes = _attributes(for: [.selected])
        return ceil(NSAttributedString(string: segment.title ?? "", attributes: attributes).size().width)
    }

    /// Each segment's frame across `width`: fixed widths as set, the rest split equally (or by content with
    /// `apportionsSegmentWidthsByContent`).
    private func _segmentFrames(width: CGFloat) -> [CGRect] {
        let n = _segments.count
        guard n > 0 else { return [] }
        let fixed = _segments.reduce(CGFloat(0)) { $0 + $1.width }
        let autoIndices = _segments.indices.filter { _segments[$0].width == 0 }
        let remaining = max(0, width - fixed)
        var widths = _segments.map(\.width)
        if !autoIndices.isEmpty {
            if apportionsSegmentWidthsByContent {
                let contents = autoIndices.map { _contentWidth($0) + 2 * _style.padding }
                let total = contents.reduce(0, +)
                for (k, i) in autoIndices.enumerated() { widths[i] = total > 0 ? remaining * contents[k] / total : remaining / CGFloat(autoIndices.count) }
            } else {
                for i in autoIndices { widths[i] = remaining / CGFloat(autoIndices.count) }
            }
        }
        var x: CGFloat = 0
        var frames: [CGRect] = []
        for w in widths {
            frames.append(CGRect(x: x, y: 0, width: w, height: bounds.height))
            x += w
        }
        if effectiveUserInterfaceLayoutDirection == .rightToLeft {
            frames = frames.map { CGRect(x: width - $0.maxX, y: $0.minY, width: $0.width, height: $0.height) }
        }
        return frames
    }

    private func _indicatorFrame(_ segment: CGRect) -> CGRect {
        segment.insetBy(dx: UISegmentedControl._indicatorInset, dy: UISegmentedControl._indicatorInset)
    }

    private func _layoutParts() {
        let frames = _segmentFrames(width: bounds.width), shapes = traitCollection.theme.shapes
        _background.frame = bounds
        _background.layer.cornerRadius = _background.image == nil ? shapes.radius(_style.trackCorner, for: bounds.size) : 0
        _layoutButtons(frames)
        for (i, view) in _contentViews.enumerated() where i < frames.count {
            let f = frames[i]
            var type: UISegmentedControl.Segment = .center
            if frames.count == 1 { type = .alone } else if i == 0 { type = .left } else if i == frames.count - 1 { type = .right }
            let adjust = _positionAdjustments["\(type.rawValue)-0"] ?? _positionAdjustments["\(UISegmentedControl.Segment.any.rawValue)-0"] ?? .zero
            let offset = _segments[i].contentOffset
            let size: CGSize
            if let label = view as? UILabel {
                let fit = label.sizeThatFits(CGSize(width: max(0, f.width - 8), height: f.height))
                size = CGSize(width: min(fit.width, max(0, f.width - 8)), height: fit.height)
            } else {
                size = _segments[i].image?.size ?? .zero
            }
            let origin = CGPoint(x: f.midX - size.width / 2 + offset.width + adjust.horizontal,
                                 y: f.midY - size.height / 2 + offset.height + adjust.vertical)
            view.frame = CGRect(origin: origin, size: size)
        }
        for (i, divider) in _dividers.enumerated() where i + 1 < frames.count {
            let x = effectiveUserInterfaceLayoutDirection == .rightToLeft ? frames[i].minX : frames[i].maxX
            if let image = divider.image {
                divider.frame = CGRect(x: x - image.size.width / 2, y: (bounds.height - image.size.height) / 2, width: image.size.width, height: image.size.height)
            } else {
                let h = min(UISegmentedControl._dividerHeight, bounds.height)
                divider.frame = CGRect(x: x - 0.5, y: (bounds.height - h) / 2, width: 1, height: h)
            }
        }
        if let shown = _shownIndex, shown < frames.count {
            _indicator.bounds = CGRect(origin: .zero, size: _indicatorFrame(frames[shown]).size)
            _indicator.center = CGPoint(x: frames[shown].midX, y: frames[shown].midY)
            _indicator.layer.cornerRadius = shapes.radius(_style.selectionCorner, for: _indicator.bounds.size)
        }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _layoutParts()
    }

    open override var intrinsicContentSize: CGSize {
        guard !_segments.isEmpty else { return CGSize(width: 0, height: _style.height) }
        let pad = 2 * _style.padding
        var width: CGFloat = 0
        if apportionsSegmentWidthsByContent {
            for i in _segments.indices { width += _segments[i].width > 0 ? _segments[i].width : _contentWidth(i) + pad }
        } else {
            let autoIndices = _segments.indices.filter { _segments[$0].width == 0 }
            let widest = autoIndices.map { _contentWidth($0) + pad }.max() ?? 0
            width = _segments.reduce(0) { $0 + $1.width } + widest * CGFloat(autoIndices.count)
        }
        var height = _style.height
        for s in _segments { if let h = s.image?.size.height { height = max(height, h + 8) } }
        return CGSize(width: ceil(width), height: height)
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    // MARK: Tracking

    override var _primaryActionIsValueChange: Bool { true }
    override var _hasMinimumTouchTarget: Bool { true }

    private func _segmentIndex(at point: CGPoint) -> Int? {
        let frames = _segmentFrames(width: bounds.width)
        if let i = frames.firstIndex(where: { $0.minX <= point.x && point.x < $0.maxX }) { return i }
        guard let first = frames.first, let last = frames.last else { return nil }
        let leftmost = first.minX < last.minX ? 0 : frames.count - 1
        return point.x < min(first.minX, last.minX) ? leftmost : frames.count - 1 - leftmost
    }

    private func _isSelectable(_ i: Int) -> Bool { _segments.indices.contains(i) && _segments[i].isEnabled }

    private func _animateLayout(spring: Bool = true) {
        guard window != nil else { _updateAppearance(); setNeedsLayout(); return }
        _animate(spring ? \.segment : \.segmentPress, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self._updateAppearance()
            self._layoutParts()
        }
    }

    open override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard let i = _segmentIndex(at: touch.location(in: self)), _isSelectable(i) else { return false }
        if i == _selectedIndex && !isMomentary {
            _draggingSelection = true
            _dragTarget = i
            _highlightedIndex = i
            if _style.buttons != nil { _animateLayout(spring: false) }
            // The pressed indicator shrinks a little, as on iOS.
            UIView.animate(withDuration: 0.15, delay: 0, options: [.allowUserInteraction]) { self._indicator.transform = CGAffineTransform(scaleX: 0.95, y: 0.95) }
        } else {
            _highlightedIndex = i
            if isMomentary { _momentaryShown = i }
            _animateLayout(spring: false)
        }
        return true
    }

    open override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let p = touch.location(in: self)
        if _draggingSelection {
            if let i = _segmentIndex(at: p), _isSelectable(i), i != _dragTarget {
                _dragTarget = i
                _animateLayout()
            }
        } else if let pressed = _highlightedIndex {
            let frames = _segmentFrames(width: bounds.width)
            let inside = pressed < frames.count && frames[pressed].insetBy(dx: -8, dy: -30).contains(p)
            if inside != _pressedInside {
                _pressedInside = inside
                if isMomentary { _momentaryShown = inside ? pressed : nil }
                _animateLayout(spring: false)
            }
        }
        return true
    }

    private var _pressedInside = true

    open override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        var chosen: Int?
        if _draggingSelection {
            chosen = _dragTarget
        } else if let pressed = _highlightedIndex, _pressedInside {
            chosen = pressed
        }
        _finishTracking()
        guard let chosen else { return }
        _select(chosen, userInitiated: true)
    }

    open override func cancelTracking(with event: UIEvent?) { _finishTracking() }

    private func _finishTracking() {
        _draggingSelection = false
        _dragTarget = nil
        _highlightedIndex = nil
        _pressedInside = true
        UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction]) { self._indicator.transform = .identity }
        if isMomentary {
            // A momentary control shows the pressed segment briefly, then nothing.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self._highlightedIndex == nil else { return }
                    self._momentaryShown = nil
                    self._animateLayout(spring: false)
                }
            }
        }
        _animateLayout()
    }

    /// Selects a segment as a tap does: slides the indicator there, then performs its action and sends
    /// `.valueChanged` if the selection changed (always, for a momentary control).
    private func _select(_ index: Int, userInitiated: Bool) {
        let changed = index != _selectedIndex
        _selectedIndex = index
        _AccessibilityTree.setNeedsUpdate()
        _animateLayout()
        guard changed || isMomentary else { return }
        if let action = _segments[index].action { sendAction(action) }
        _sendValueChanged()
        // A momentary control keeps no selection: the index is there for the actions, then it's gone.
        if isMomentary, _selectedIndex == index {
            _selectedIndex = UISegmentedControl.noSegment
            _AccessibilityTree.setNeedsUpdate()
        }
    }

    // MARK: Accessibility

    /// The control reads as its segments, each a button, as on iOS.
    open override var isAccessibilityElement: Bool {
        get { _ax("isElement") ?? false }
        set { super.isAccessibilityElement = newValue }
    }

    private var _axElements: [_SegmentAccessibilityElement] = []

    open override var accessibilityElements: [Any]? {
        get {
            if let custom: [Any] = _ax("elements") { return custom }
            let frames = _segmentFrames(width: bounds.width)
            while _axElements.count < _segments.count { _axElements.append(_SegmentAccessibilityElement(control: self)) }
            _axElements.removeLast(_axElements.count - _segments.count)
            for (i, element) in _axElements.enumerated() {
                element.index = i
                element.accessibilityFrameInContainerSpace = i < frames.count ? frames[i] : .zero
            }
            return _axElements
        }
        set { super.accessibilityElements = newValue }
    }

    func _axLabel(ofSegment i: Int) -> String? {
        guard _segments.indices.contains(i) else { return nil }
        return _segments[i].title ?? _segments[i].image?.accessibilityIdentifier ?? _segments[i].action?.title
    }

    func _axTraits(ofSegment i: Int) -> UIAccessibilityTraits {
        var traits: UIAccessibilityTraits = .button
        if i == _selectedIndex && !isMomentary { traits.insert(.selected) }
        if !isEnabled || !_isSelectable(i) { traits.insert(.notEnabled) }
        return traits
    }

    func _axActivate(segment i: Int) -> Bool {
        guard isEnabled, _isSelectable(i) else { return false }
        _select(i, userInitiated: true)
        if isMomentary {
            _momentaryShown = nil
            _animateLayout(spring: false)
        }
        return true
    }

    // MARK: @generated stubs begin UISegmentedControl
    // MARK: @generated stubs end
}

/// One segment for screen readers: a button with the segment's title, "n of m" as its value.
@MainActor final class _SegmentAccessibilityElement: UIAccessibilityElement {
    weak var control: UISegmentedControl?
    var index = 0

    init(control: UISegmentedControl) {
        self.control = control
        super.init(accessibilityContainer: control)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override var accessibilityLabel: String? {
        get { super.accessibilityLabel ?? control?._axLabel(ofSegment: index) }
        set { super.accessibilityLabel = newValue }
    }

    override var accessibilityValue: String? {
        get { super.accessibilityValue ?? control.map { "\(index + 1) of \($0.numberOfSegments)" } }
        set { super.accessibilityValue = newValue }
    }

    override var accessibilityTraits: UIAccessibilityTraits {
        get { super.accessibilityTraits.union(control?._axTraits(ofSegment: index) ?? []) }
        set { super.accessibilityTraits = newValue }
    }

    override func accessibilityActivate() -> Bool {
        if super.accessibilityActivate() { return true }
        return control?._axActivate(segment: index) ?? false
    }
}
