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

/// The spinning wheel: one `_PickerWheel` (a scroll view) per component, side by side, over a rounded
/// selection band. Each wheel lays its rows out on a cylinder: rows shrink vertically and fade with their
/// angle from the centre, as iOS draws them. A drag decelerates as any scroll view does and the target is
/// moved to the nearest row, so the wheel always comes to rest on one.
@preconcurrency @MainActor open class UIPickerView: UIView {
    /// iOS's default size, which `sizeThatFits` and the intrinsic size give.
    static let _defaultSize = CGSize(width: 320, height: 216)
    /// The default row height (iOS 14 and later).
    static let _defaultRowHeight: CGFloat = 32
    /// The space between components.
    static let _componentSpacing: CGFloat = 5
    /// How far the selection band sits from the sides.
    static let _bandInset: CGFloat = 8

    var _wheels: [_PickerWheel] = []
    private var _selected: [Int] = []
    private var _needsReload = true
    private var _reloading = false
    let _band = _PickerSelectionBand()
    /// Whether a component reads as "Title" alone rather than "Title, 3 of 12": the date picker's wheels
    /// repeat their rows, so a row's position says nothing.
    var _accessibilityOmitsPosition = false

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _pickerSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _pickerSetup()
    }

    private func _pickerSetup() {
        isOpaque = false
        clipsToBounds = true
        _band.isUserInteractionEnabled = false
        addSubview(_band)
    }

    open weak var dataSource: (any UIPickerViewDataSource)? {
        didSet {
            _needsReload = true
            setNeedsLayout()
        }
    }

    open weak var delegate: (any UIPickerViewDelegate)? {
        didSet {
            _needsReload = true
            setNeedsLayout()
        }
    }

    /// Kept for source compatibility: since iOS 7 the selection band always shows.
    open var showsSelectionIndicator = true

    // MARK: Data

    open var numberOfComponents: Int {
        _reloadIfNeeded()
        return _wheels.count
    }

    @discardableResult open func numberOfRows(inComponent component: Int) -> Int {
        _reloadIfNeeded()
        _requireComponent(component)
        return _wheels[component].rowCount
    }

    /// As on iOS, asking about a component the picker doesn't have ends the app.
    private func _requireComponent(_ component: Int) {
        precondition(_wheels.indices.contains(component), "UIKit: component \(component) is out of bounds: the picker has \(_wheels.count)")
    }

    open func reloadAllComponents() {
        _needsReload = true
        _reloadIfNeeded()
    }

    open func reloadComponent(_ component: Int) {
        if _needsReload { _reloadIfNeeded(); return }
        guard _wheels.indices.contains(component) else { return }
        _reloadWheel(component)
        setNeedsLayout()
        layoutIfNeeded()
    }

    /// Asks the data source for the components and their rows, keeping the selected rows (clamped).
    func _reloadIfNeeded() {
        guard _needsReload, !_reloading else { return }
        _needsReload = false
        _reloading = true
        defer { _reloading = false }
        let count = max(0, dataSource?.numberOfComponents(in: self) ?? 0)
        while _wheels.count > count { _wheels.removeLast().removeFromSuperview() }
        while _wheels.count < count {
            let wheel = _PickerWheel(picker: self, component: _wheels.count)
            _wheels.append(wheel)
            addSubview(wheel)
        }
        if _selected.count > count { _selected.removeLast(_selected.count - count) }
        while _selected.count < count { _selected.append(0) }
        for c in 0..<count { _reloadWheel(c) }
        _layoutWheels()
        _AccessibilityTree.setNeedsUpdate()
    }

    private func _reloadWheel(_ component: Int) {
        let wheel = _wheels[component]
        wheel.component = component
        wheel.rowCount = max(0, dataSource?.pickerView(self, numberOfRowsInComponent: component) ?? 0)
        wheel.rowHeight = _rowHeight(for: component)
        _selected[component] = wheel.rowCount == 0 ? 0 : min(max(_selected[component], 0), wheel.rowCount - 1)
        wheel.reload()
        wheel.scroll(toRow: _selected[component], animated: false)
    }

    private func _rowHeight(for component: Int) -> CGFloat {
        if let d = delegate, let h = _OptionalRequirement.probe({ d.pickerView(self, rowHeightForComponent: component) }), h > 0 { return h }
        return Self._defaultRowHeight
    }

    /// The width a delegate asks for, if it implements `widthForComponent`.
    private func _explicitWidth(for component: Int) -> CGFloat? {
        guard let d = delegate, let w = _OptionalRequirement.probe({ d.pickerView(self, widthForComponent: component) }), w > 0 else { return nil }
        return w
    }

    @discardableResult open func rowSize(forComponent component: Int) -> CGSize {
        _reloadIfNeeded()
        guard _wheels.indices.contains(component) else { return .zero }
        let widths = _componentWidths()
        return CGSize(width: widths[component], height: _wheels[component].rowHeight)
    }

    // MARK: Selection

    open func selectRow(_ row: Int, inComponent component: Int, animated: Bool) {
        _reloadIfNeeded()
        _requireComponent(component)
        precondition(row >= 0, "UIKit: row \(row) can't be selected: rows start at 0")
        let wheel = _wheels[component]
        // As on iOS, a row past the end leaves the selection as it was.
        guard row < wheel.rowCount else { return }
        _selected[component] = row
        wheel.scroll(toRow: row, animated: animated && window != nil)
        _AccessibilityTree.setNeedsUpdate()
    }

    /// Selects the nearest row there is: for UIKit's own pickers, which work out rows from dates.
    func _selectClamped(_ row: Int, inComponent component: Int, animated: Bool) {
        _reloadIfNeeded()
        guard _wheels.indices.contains(component), _wheels[component].rowCount > 0 else { return }
        selectRow(min(max(row, 0), _wheels[component].rowCount - 1), inComponent: component, animated: animated)
    }

    @discardableResult open func selectedRow(inComponent component: Int) -> Int {
        _reloadIfNeeded()
        _requireComponent(component)
        guard _wheels[component].rowCount > 0 else { return -1 }
        return _selected[component]
    }

    @discardableResult open func view(forRow row: Int, forComponent component: Int) -> UIView? {
        _reloadIfNeeded()
        guard _wheels.indices.contains(component) else { return nil }
        layoutIfNeeded()
        return _wheels[component].visibleView(forRow: row)
    }

    /// Makes the visible rows again (their titles or colors changed) without moving the wheels.
    func _refreshVisibleRows() {
        _reloadIfNeeded()
        for wheel in _wheels {
            wheel.reload()
            wheel._tile()
        }
    }

    /// A wheel came to rest on `row` after the user moved it: it becomes the selection, and the delegate hears
    /// about it if it changed.
    func _wheel(_ wheel: _PickerWheel, didSettleOn row: Int) {
        let c = wheel.component
        guard _selected.indices.contains(c) else { return }
        guard _selected[c] != row else { return }
        _selected[c] = row
        _AccessibilityTree.setNeedsUpdate()
        delegate?.pickerView(self, didSelectRow: row, inComponent: c)
    }

    /// The selected row's title, for accessibility and the date picker.
    func _title(forRow row: Int, inComponent component: Int) -> String? {
        if let d = delegate {
            if let a = d.pickerView(self, attributedTitleForRow: row, forComponent: component) { return a.string }
            if let t = d.pickerView(self, titleForRow: row, forComponent: component) { return t }
        }
        return nil
    }

    // MARK: Layout

    open override var intrinsicContentSize: CGSize { Self._defaultSize }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { Self._defaultSize }

    /// The components' widths: the delegate's, else the width left over shared equally.
    func _componentWidths() -> [CGFloat] {
        let n = _wheels.count
        guard n > 0 else { return [] }
        let explicit = (0..<n).map { _explicitWidth(for: $0) }
        let available = max(0, bounds.width - Self._bandInset * 2 - Self._componentSpacing * CGFloat(n - 1))
        let used = explicit.compactMap { $0 }.reduce(0, +)
        let flexible = explicit.filter { $0 == nil }.count
        let share = flexible > 0 ? max(0, (available - used) / CGFloat(flexible)) : 0
        return explicit.map { $0 ?? share }
    }

    /// The frame of a component's wheel, in the picker's coordinates.
    func _componentFrame(_ component: Int) -> CGRect {
        _reloadIfNeeded()
        let widths = _componentWidths()
        guard widths.indices.contains(component) else { return .zero }
        let total = widths.reduce(0, +) + Self._componentSpacing * CGFloat(widths.count - 1)
        var x = ((bounds.width - total) / 2).rounded()
        for i in 0..<component { x += widths[i] + Self._componentSpacing }
        return CGRect(x: x, y: 0, width: widths[component], height: bounds.height)
    }

    private func _layoutWheels() {
        for (i, wheel) in _wheels.enumerated() {
            let frame = _componentFrame(i)
            if wheel.frame != frame { wheel.frame = frame }
            wheel.layoutIfNeeded()
        }
        let rowHeight = _wheels.map(\.rowHeight).max() ?? Self._defaultRowHeight
        _band.frame = CGRect(x: Self._bandInset, y: ((bounds.height - rowHeight) / 2).rounded(),
                             width: max(0, bounds.width - Self._bandInset * 2), height: rowHeight)
        _band.isHidden = _wheels.isEmpty
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if let previous = previousTraitCollection?.theme, previous._control(\.picker) != traitCollection.theme._control(\.picker) { _refreshVisibleRows() }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _reloadIfNeeded()
        _layoutWheels()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { setNeedsLayout() }
    }

    // MARK: @generated stubs begin UIPickerView
    // MARK: @generated stubs end
}

/// The rounded band behind the selected rows.
final class _PickerSelectionBand: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = UIColor(dynamicProvider: { $0.theme._control(\.picker).band.resolved(with: $0) })
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let theme = traitCollection.theme
        layer.cornerRadius = theme.shapes.radius(theme._control(\.picker).bandCorner, for: bounds.size)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsLayout()
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }
}

/// A title row: a centred label.
final class _PickerRowLabel: UILabel {
    static let themeColor = UIColor(dynamicProvider: { $0.theme._control(\.picker).content.resolved(with: $0) })

    override init(frame: CGRect) {
        super.init(frame: frame)
        textAlignment = .center
        font = UITheme.current._control(\.picker).title._font
        textColor = Self.themeColor
        lineBreakMode = .byTruncatingTail
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }
}

/// One component: a vertical scroll view whose content is `rowCount` rows of `rowHeight`, inset so the first
/// and last rows can reach the centre. Only the rows near the centre have views; they're placed on the
/// cylinder each time the content moves.
final class _PickerWheel: UIScrollView, UIScrollViewDelegate {
    /// Weak: a wheel an animation or the accessibility tree still holds may outlive its picker.
    weak var picker: UIPickerView?
    var component: Int
    var rowCount = 0
    var rowHeight: CGFloat = UIPickerView._defaultRowHeight
    private var _rows: [Int: UIView] = [:]
    private var _reusableViews: [UIView] = []
    private var _reusableLabels: [_PickerRowLabel] = []
    /// Whether the delegate supplies views (`viewForRow`); found out on the first row of each reload.
    private var _usesViews: Bool?
    /// The row to show once the wheel has a size.
    private var _pendingRow: Int?
    private var _lastHeight: CGFloat = 0
    /// What the rows were last placed for, so a pass with nothing new (layout after a scroll that already
    /// tiled) does no work.
    private var _tiledOffset: CGFloat = .nan
    private var _tiledSize = CGSize.zero

    /// The angle at which a row reaches the wheel's top or bottom edge, in radians.
    static let edgeAngle: CGFloat = 1.1

    init(picker: UIPickerView, component: Int) {
        self.picker = picker
        self.component = component
        super.init(frame: .zero)
        delegate = self
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        alwaysBounceVertical = true
        delaysContentTouches = false
        let tap = UITapGestureRecognizer(handler: { [weak self] g in self?._tapped(g) })
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Geometry

    private var _inset: CGFloat { max(0, (bounds.height - rowHeight) / 2) }
    /// The wheel's radius: rows at `edgeAngle` touch the top and bottom edges.
    var radius: CGFloat { max(1, (bounds.height / 2) / sin(Self.edgeAngle)) }

    func offset(forRow row: Int) -> CGFloat { CGFloat(row) * rowHeight - _inset }

    func row(atOffset y: CGFloat) -> Int {
        guard rowCount > 0, rowHeight > 0 else { return 0 }
        return min(max(Int(((y + _inset) / rowHeight).rounded()), 0), rowCount - 1)
    }

    /// The row the wheel shows in its centre now.
    var centeredRow: Int { row(atOffset: contentOffset.y) }

    func reload() {
        for (_, view) in _rows { _recycle(view) }
        _rows = [:]
        _usesViews = nil
        _tiledOffset = .nan
        _updateContent()
        setNeedsLayout()
    }

    private func _updateContent() {
        let inset = _inset
        if contentInset.top != inset || contentInset.bottom != inset {
            contentInset = UIEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
        }
        let size = CGSize(width: bounds.width, height: CGFloat(rowCount) * rowHeight)
        if contentSize != size { contentSize = size }
    }

    func scroll(toRow row: Int, animated: Bool) {
        guard bounds.height > 0 else {
            _pendingRow = row
            return
        }
        _pendingRow = nil
        _updateContent()
        let target = CGPoint(x: 0, y: offset(forRow: row))
        if animated {
            setContentOffset(target, animated: true)
        } else {
            setContentOffset(target, animated: false)
            _tile()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.height != _lastHeight {
            // A new height moves the centre: keep the selected row there. (The row under the old centre can't
            // be read back from the offset, which belongs to the old height.)
            let row = _pendingRow ?? picker?._selectedRowForLayout(component) ?? 0
            _lastHeight = bounds.height
            _updateContent()
            if !isDragging, !isDecelerating { contentOffset = CGPoint(x: 0, y: offset(forRow: row)) }
            _pendingRow = nil
        } else if let row = _pendingRow {
            _pendingRow = nil
            _updateContent()
            contentOffset = CGPoint(x: 0, y: offset(forRow: row))
        } else {
            _updateContent()
        }
        _tile()
    }

    // MARK: Rows

    func visibleView(forRow row: Int) -> UIView? { _rows[row] }

    private func _recycle(_ view: UIView) {
        view.removeFromSuperview()
        view.transform = .identity
        if let label = view as? _PickerRowLabel { _reusableLabels.append(label) } else { _reusableViews.append(view) }
    }

    private func _makeView(forRow row: Int) -> UIView {
        guard let p = picker else { return _reusableLabels.popLast() ?? _PickerRowLabel() }
        if let d = p.delegate, _usesViews != false {
            let reuse = _reusableViews.popLast()
            if let view = _OptionalRequirement.probe({ d.pickerView(p, viewForRow: row, forComponent: component, reusing: reuse) }) {
                _usesViews = true
                return view
            }
            _usesViews = false
            if let reuse { _reusableViews.append(reuse) }
        }
        let label = _reusableLabels.popLast() ?? _PickerRowLabel()
        if let d = p.delegate, let attributed = d.pickerView(p, attributedTitleForRow: row, forComponent: component) {
            // Attributed titles keep their own attributes; the label supplies what they lack.
            label.font = traitCollection.theme._control(\.picker).title._font
            label.textColor = _PickerRowLabel.themeColor
            label.attributedText = attributed
        } else {
            label.attributedText = nil
            label.font = traitCollection.theme._control(\.picker).title._font
            label.textColor = _PickerRowLabel.themeColor
            label.text = p.delegate?.pickerView(p, titleForRow: row, forComponent: component) ?? "?"
        }
        return label
    }

    /// Places the rows near the centre on the cylinder, making views for rows that came into view and
    /// recycling those that left.
    func _tile() {
        let h = bounds.height, w = bounds.width
        guard h > 0, rowCount > 0, rowHeight > 0 else {
            for (_, v) in _rows { _recycle(v) }
            _rows = [:]
            _tiledOffset = .nan
            return
        }
        guard contentOffset.y != _tiledOffset || bounds.size != _tiledSize else { return }
        _tiledOffset = contentOffset.y
        _tiledSize = bounds.size
        let r = radius
        let centerY = contentOffset.y + h / 2
        let reach = r * .pi / 2
        let first = max(0, Int(((centerY - reach) / rowHeight).rounded(.down)))
        let last = min(rowCount - 1, Int(((centerY + reach) / rowHeight).rounded(.up)))
        var visible = Set<Int>()
        if first <= last {
            for row in first...last {
                let rowCenter = (CGFloat(row) + 0.5) * rowHeight
                let angle = (rowCenter - centerY) / r
                guard abs(angle) < .pi / 2 - 0.01 else { continue }
                visible.insert(row)
            }
        }
        for (row, view) in _rows where !visible.contains(row) {
            _recycle(view)
            _rows[row] = nil
        }
        for row in visible.sorted() {
            let view: UIView
            if let existing = _rows[row] {
                view = existing
            } else {
                view = _makeView(forRow: row)
                _rows[row] = view
                addSubview(view)
            }
            let rowCenter = (CGFloat(row) + 0.5) * rowHeight
            let angle = (rowCenter - centerY) / r
            let c = cos(angle)
            // Rows also narrow a little with distance, like a cylinder seen in perspective.
            let sx = 1 - 0.12 * (1 - c)
            view.transform = .identity
            view.bounds = CGRect(x: 0, y: 0, width: w, height: rowHeight)
            view.center = CGPoint(x: contentOffset.x + w / 2, y: centerY + r * sin(angle))
            view.transform = CGAffineTransform(scaleX: sx, y: max(0.01, c))
            // The selected row is drawn at full strength; the others fade with distance.
            let distance = abs(rowCenter - centerY) / rowHeight
            let fade = 1 - 0.45 * min(1, distance)
            view.alpha = max(0.15, fade * (0.35 + 0.65 * c))
        }
    }

    // MARK: Motion

    func scrollViewDidScroll(_ scrollView: UIScrollView) { _tile() }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        targetContentOffset.pointee.y = offset(forRow: row(atOffset: targetContentOffset.pointee.y))
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { _settle() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { _settle() }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { _settle() }

    /// The wheel stopped: snap exactly onto the centred row and report it.
    private func _settle() {
        guard rowCount > 0, !isDragging else { return }
        let row = centeredRow
        let exact = offset(forRow: row)
        if abs(contentOffset.y - exact) > 0.5 {
            setContentOffset(CGPoint(x: 0, y: exact), animated: window != nil)
            if window != nil { return }
        } else if contentOffset.y != exact {
            contentOffset.y = exact
        }
        picker?._wheel(self, didSettleOn: row)
    }

    /// A tap on a row above or below the centre turns the wheel to it.
    private func _tapped(_ g: UIGestureRecognizer) {
        guard g.state == .ended, rowCount > 0 else { return }
        let p = g.location(in: self)
        let centerY = contentOffset.y + bounds.height / 2
        let r = radius
        let dy = max(-r, min(r, p.y - centerY))
        let distance = asin(dy / r) * r
        let row = min(max(Int(((centerY + distance) / rowHeight - 0.5).rounded()), 0), rowCount - 1)
        guard row != centeredRow || abs(contentOffset.y - offset(forRow: row)) > 0.5 else { return }
        setContentOffset(CGPoint(x: 0, y: offset(forRow: row)), animated: window != nil)
        if window == nil { _settle() }
    }

    // MARK: Accessibility: each component is an adjustable element

    override var isAccessibilityElement: Bool { get { true } set { super.isAccessibilityElement = newValue } }

    override var accessibilityTraits: UIAccessibilityTraits {
        get { .adjustable }
        set { super.accessibilityTraits = newValue }
    }

    private var _accessibilityDelegate: (any UIPickerViewAccessibilityDelegate)? {
        picker?.delegate as? any UIPickerViewAccessibilityDelegate
    }

    override var accessibilityLabel: String? {
        get {
            if let d = _accessibilityDelegate, let picker {
                if let label = d.pickerView(picker, accessibilityLabelForComponent: component) { return label }
                if let label = d.pickerView(picker, accessibilityAttributedLabelForComponent: component) { return label.string }
            }
            // Not the rows' labels joined, which is what a container element would read.
            return _ax("label")
        }
        set { super.accessibilityLabel = newValue }
    }

    override var accessibilityHint: String? {
        get {
            if let d = _accessibilityDelegate, let picker {
                if let hint = d.pickerView(picker, accessibilityHintForComponent: component) { return hint }
                if let hint = d.pickerView(picker, accessibilityAttributedHintForComponent: component) { return hint.string }
            }
            return super.accessibilityHint
        }
        set { super.accessibilityHint = newValue }
    }

    override var accessibilityUserInputLabels: [String]! {
        get {
            if let d = _accessibilityDelegate, let picker,
               let labels = _OptionalRequirement.probe({ d.pickerView(picker, accessibilityUserInputLabelsForComponent: component) }) { return labels }
            return super.accessibilityUserInputLabels
        }
        set { super.accessibilityUserInputLabels = newValue }
    }

    /// "Title, 3 of 12", as VoiceOver reads a picker item.
    override var accessibilityValue: String? {
        get {
            guard rowCount > 0, let picker else { return nil }
            let row = picker.selectedRow(inComponent: component)
            let title = picker._title(forRow: row, inComponent: component)
                ?? _rows[row].flatMap { $0.accessibilityLabel }
            let position = "\(row + 1) of \(rowCount)"
            if picker._accessibilityOmitsPosition, let title { return title }
            return title.map { "\($0), \(position)" } ?? position
        }
        set { super.accessibilityValue = newValue }
    }

    override func accessibilityIncrement() { _step(1) }
    override func accessibilityDecrement() { _step(-1) }

    private func _step(_ delta: Int) {
        guard rowCount > 0, let picker else { return }
        let row = min(max(picker.selectedRow(inComponent: component) + delta, 0), rowCount - 1)
        scroll(toRow: row, animated: false)
        picker._wheel(self, didSettleOn: row)
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }
}

extension UIPickerView {
    /// The row a wheel without a centred row yet (its first layout) should show.
    func _selectedRowForLayout(_ component: Int) -> Int {
        _selected.indices.contains(component) ? _selected[component] : 0
    }
}
