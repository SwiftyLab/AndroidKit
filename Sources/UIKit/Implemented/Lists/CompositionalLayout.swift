import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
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

/// A layout built from sections of groups of items (see `CompositionalLayoutItems.swift`). `prepare()` asks
/// the section provider for each section with the container's size and traits, resolves every dimension
/// against its container, and repeats each section's group until the section's items run out. Estimated
/// dimensions start at their estimate; the collection view measures the items as they come on screen and
/// lays out again. A section with `orthogonalScrollingBehavior` lays its groups out across the scrolling
/// axis, in a scroll view of its own the collection view keeps for it.
@preconcurrency @MainActor open class UICollectionViewCompositionalLayout: UICollectionViewLayout {
    private var _sectionProvider: UICollectionViewCompositionalLayoutSectionProvider
    private var _configuration: UICollectionViewCompositionalLayoutConfiguration

    public init(section: NSCollectionLayoutSection) {
        _sectionProvider = { _, _ in section }
        _configuration = UICollectionViewCompositionalLayoutConfiguration()
        super.init()
    }

    public init(section: NSCollectionLayoutSection, configuration: UICollectionViewCompositionalLayoutConfiguration) {
        _sectionProvider = { _, _ in section }
        _configuration = configuration
        super.init()
    }

    public init(sectionProvider: @escaping UICollectionViewCompositionalLayoutSectionProvider) {
        _sectionProvider = sectionProvider
        _configuration = UICollectionViewCompositionalLayoutConfiguration()
        super.init()
    }

    public init(sectionProvider: @escaping UICollectionViewCompositionalLayoutSectionProvider,
                configuration: UICollectionViewCompositionalLayoutConfiguration) {
        _sectionProvider = sectionProvider
        _configuration = configuration
        super.init()
    }

    public required init?(coder: NSCoder) {
        _sectionProvider = { _, _ in nil }
        _configuration = UICollectionViewCompositionalLayoutConfiguration()
        super.init(coder: coder)
    }

    /// A layout whose every section is a list (`NSCollectionLayoutSection.list(using:layoutEnvironment:)`).
    @preconcurrency @MainActor public static func list(using configuration: UICollectionLayoutListConfiguration) -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout(sectionProvider: { index, environment in
            NSCollectionLayoutSection._list(using: configuration, layoutEnvironment: environment)
        })
    }

    open var configuration: UICollectionViewCompositionalLayoutConfiguration {
        get { _configuration }
        set { _configuration = newValue; invalidateLayout() }
    }

    // MARK: State

    /// One section's resolved layout. Frames are in the collection view's content coordinates; an
    /// orthogonal section's items are where they'd be with its scroll view at offset zero.
    final class _Section {
        let index: Int
        let section: NSCollectionLayoutSection
        var start: CGFloat = 0
        var end: CGFloat = 0
        var items: [UICollectionViewLayoutAttributes] = []
        var itemSupplementaries: [UICollectionViewLayoutAttributes] = []
        var boundary: [(attributes: UICollectionViewLayoutAttributes, item: NSCollectionLayoutBoundarySupplementaryItem)] = []
        var decorations: [UICollectionViewLayoutAttributes] = []
        /// Orthogonal sections: the strip their scroll view covers, the length of its content and its insets.
        var orthogonal = false
        var band = CGRect.zero
        var contentLength: CGFloat = 0
        var leadingInset: CGFloat = 0
        var trailingInset: CGFloat = 0
        /// The section's own leading content inset along the orthogonal axis (before any centering room).
        var contentLeading: CGFloat = 0
        /// Where each group starts and ends along the orthogonal axis, in the scroll view's content.
        var groupSpans: [(start: CGFloat, end: CGFloat)] = []
        /// The area of the section's own content (after headers and footers).
        var contentFrame = CGRect.zero

        init(index: Int, section: NSCollectionLayoutSection) {
            self.index = index
            self.section = section
        }
    }

    private(set) var _sections: [_Section] = []
    private var _global: [(attributes: UICollectionViewLayoutAttributes, item: NSCollectionLayoutBoundarySupplementaryItem)] = []
    private var _contentSize = CGSize.zero
    private var _environment: _CollectionLayoutEnvironment?
    /// Orthogonal sections' scroll offsets (along their axis), kept by the collection view's scroll views.
    var _orthogonalOffsets: [Int: CGFloat] = [:]
    /// Items laid out at an estimated size, not measured yet: the size to measure at and which axes the
    /// view decides.
    var _unmeasuredItems: [IndexPath: (size: CGSize, width: Bool, height: Bool)] = [:]
    var _unmeasuredSupplementaries: [_SupplementaryKey: (size: CGSize, width: Bool, height: Bool)] = [:]

    struct _SupplementaryKey: Hashable {
        var kind: String
        var indexPath: IndexPath
    }

    open override var collectionViewContentSize: CGSize { _contentSize }

    private var _vertical: Bool { _configuration.scrollDirection == .vertical }

    // MARK: Prepare

    open override func prepare() {
        super.prepare()
        _sections = []
        _global = []
        _unmeasuredItems = [:]
        _unmeasuredSupplementaries = [:]
        guard let cv = collectionView else { _contentSize = .zero; return }
        let vertical = _vertical
        let inset = cv.adjustedContentInset
        // The content area: the bounds less the adjusted insets across the scrolling axis.
        let crossLength = vertical ? max(0, cv.bounds.width - inset.left - inset.right) : max(0, cv.bounds.height - inset.top - inset.bottom)
        let visibleLength = vertical ? max(0, cv.bounds.height - inset.top - inset.bottom) : max(0, cv.bounds.width - inset.left - inset.right)
        let container = _CollectionLayoutContainer(contentSize: cv.bounds.size,
                                                   contentInsets: NSDirectionalEdgeInsets(top: inset.top, leading: inset.left, bottom: inset.bottom, trailing: inset.right))
        let environment = _CollectionLayoutEnvironment(container: container, traitCollection: cv.traitCollection)
        _environment = environment
        let axis = _Axis(vertical: vertical)
        var position: CGFloat = 0

        // The layout's own headers.
        let globalLeading = _configuration.boundarySupplementaryItems.enumerated().filter { _isLeadingAlignment($0.element.alignment, vertical: vertical) }
        let globalTrailing = _configuration.boundarySupplementaryItems.enumerated().filter { !_isLeadingAlignment($0.element.alignment, vertical: vertical) }
        for (i, item) in globalLeading {
            let a = _boundaryAttributes(item, indexPath: IndexPath(index: i), crossStart: 0, crossLength: crossLength, visibleLength: visibleLength,
                                        position: position, leading: true, axis: axis)
            _global.append((a, item))
            if item.extendsBoundary { position += axis.along(a.size) }
        }

        let sectionCount = cv.numberOfSections
        var appliedListBackground = false
        for s in 0..<sectionCount {
            let itemCount = cv.numberOfItems(inSection: s)
            guard let section = _sectionProvider(s, environment) else {
                if itemCount > 0 { Platforms.current?.log(.error, "UIKit: the compositional layout's section provider returned nil for section \(s), which has items") }
                continue
            }
            if s > 0 && !_sections.isEmpty { position += _configuration.interSectionSpacing }
            let laid = _layoutSection(section, index: s, itemCount: itemCount, start: position, crossLength: crossLength,
                                      visibleLength: visibleLength, axis: axis, cv: cv)
            position = laid.end
            _sections.append(laid)
            if !appliedListBackground, let list = section._list {
                appliedListBackground = true
                cv._applyLayoutBackgroundColor(list.backgroundColor)
            }
        }

        for (i, item) in globalTrailing {
            let a = _boundaryAttributes(item, indexPath: IndexPath(index: i), crossStart: 0, crossLength: crossLength, visibleLength: visibleLength,
                                        position: position, leading: false, axis: axis)
            _global.append((a, item))
            if item.extendsBoundary { position += axis.along(a.size) }
        }
        _contentSize = axis.size(along: position, cross: crossLength)
        if !appliedListBackground { cv._applyLayoutBackgroundColor(nil) }
    }

    private func _isLeadingAlignment(_ alignment: NSRectAlignment, vertical: Bool) -> Bool {
        vertical ? [.top, .topLeading, .topTrailing, .none].contains(alignment) : [.leading, .topLeading, .bottomLeading, .none].contains(alignment)
    }

    private var _attributesClass: UICollectionViewLayoutAttributes.Type {
        (Self.layoutAttributesClass as? UICollectionViewLayoutAttributes.Type) ?? UICollectionViewLayoutAttributes.self
    }

    private func _make(_ category: UICollectionView.ElementCategory, _ kind: String?, _ ip: IndexPath) -> UICollectionViewLayoutAttributes {
        let a = _attributesClass.init(_copying: ())
        a.indexPath = ip
        a._setIdentity(category: category, kind: kind)
        return a
    }

    /// A boundary item's attributes at `position` along the scrolling axis, its size resolved against the
    /// cross length (and the visible length for fractional dimensions along the scrolling axis).
    private func _boundaryAttributes(_ item: NSCollectionLayoutBoundarySupplementaryItem, indexPath: IndexPath, crossStart: CGFloat,
                                     crossLength: CGFloat, visibleLength: CGFloat, position: CGFloat, leading: Bool, axis: _Axis)
        -> UICollectionViewLayoutAttributes {
        let containerSize = axis.size(along: visibleLength, cross: crossLength)
        var size = CGSize(width: item.layoutSize.widthDimension._resolve(in: containerSize), height: item.layoutSize.heightDimension._resolve(in: containerSize))
        let a = _make(.supplementaryView, item.elementKind, indexPath)
        let key = _SupplementaryKey(kind: item.elementKind, indexPath: indexPath)
        let estW = item.layoutSize.widthDimension.isEstimated, estH = item.layoutSize.heightDimension.isEstimated
        if estW || estH {
            if let measured = collectionView?._measuredSupplementarySize(kind: item.elementKind, at: indexPath) {
                if estW { size.width = measured.width }
                if estH { size.height = measured.height }
            } else {
                _unmeasuredSupplementaries[key] = (size, estW, estH)
            }
        }
        a._fixedWidth = !estW
        a._fixedHeight = !estH
        let crossSize = axis.cross(size)
        // Across the scrolling axis: at the start, the end or the middle, as the alignment says.
        let atStart: Set<NSRectAlignment> = axis.vertical ? [.topLeading, .leading, .bottomLeading] : [.topLeading, .top, .topTrailing]
        let atEnd: Set<NSRectAlignment> = axis.vertical ? [.topTrailing, .trailing, .bottomTrailing] : [.bottomLeading, .bottom, .bottomTrailing]
        var cross = crossStart + (crossLength - crossSize) / 2
        if atStart.contains(item.alignment) { cross = crossStart } else if atEnd.contains(item.alignment) { cross = crossStart + crossLength - crossSize }
        let along = leading || item.extendsBoundary ? position : position - axis.along(size)
        let origin = axis.point(along: along, cross: cross)
        a.frame = CGRect(origin: CGPoint(x: origin.x + item.offset.x, y: origin.y + item.offset.y), size: size)
        a.zIndex = item.pinToVisibleBounds ? max(item.zIndex, 10) : item.zIndex
        return a
    }

    // MARK: Sections

    private func _layoutSection(_ section: NSCollectionLayoutSection, index s: Int, itemCount: Int, start: CGFloat, crossLength: CGFloat,
                                visibleLength: CGFloat, axis: _Axis, cv: UICollectionView) -> _Section {
        let laid = _Section(index: s, section: section)
        laid.start = start
        var position = start
        let reference = _referenceInsets(section.contentInsetsReference, cv: cv, axis: axis)
        let insets = section.contentInsets
        let leadingInset = axis.crossLeading(insets) + reference.leading
        let trailingInset = axis.crossTrailing(insets) + reference.trailing
        let contentCross = max(0, crossLength - leadingInset - trailingInset)
        // A reference other than the automatic one stands for the section's insets.
        let followsInsets = section.supplementariesFollowContentInsets && section.supplementaryContentInsetsReference == .automatic
        let supplementaryReference = _referenceInsets(section.supplementaryContentInsetsReference, cv: cv, axis: axis)
        let supplementaryStart = followsInsets ? leadingInset : supplementaryReference.leading
        let supplementaryLength = followsInsets ? contentCross
            : max(0, crossLength - supplementaryReference.leading - supplementaryReference.trailing)
        let list = section._list
        position += section._headerTopPadding + (_sections.isEmpty ? section._firstSectionExtraTop : 0)

        // Headers.
        let headers = section.boundarySupplementaryItems.filter { _isLeadingAlignment($0.alignment, vertical: axis.vertical) }
        let footers = section.boundarySupplementaryItems.filter { !_isLeadingAlignment($0.alignment, vertical: axis.vertical) }
        var kindCounts: [String: Int] = [:]
        func boundaryIndexPath(_ kind: String) -> IndexPath {
            let n = kindCounts[kind, default: 0]
            kindCounts[kind] = n + 1
            return IndexPath(item: n, section: s)
        }
        for item in headers {
            let a = _boundaryAttributes(item, indexPath: boundaryIndexPath(item.elementKind), crossStart: supplementaryStart, crossLength: supplementaryLength,
                                        visibleLength: visibleLength, position: position, leading: true, axis: axis)
            if let list { a._listInfo = list.info(role: .header, first: true, last: true, indexPath: a.indexPath) }
            laid.boundary.append((a, item))
            if item.extendsBoundary { position += axis.along(a.size) }
        }

        let contentStart = position
        position += axis.leading(insets)
        let containerSize = axis.size(along: visibleLength, cross: contentCross)
        var items: [UICollectionViewLayoutAttributes] = []
        var itemSupplementaries: [UICollectionViewLayoutAttributes] = []
        let group = section._group
        if section.orthogonalScrollingBehavior == .none {
            var next = 0
            var first = true
            while next < itemCount {
                if !first { position += section.interGroupSpacing }
                first = false
                let origin = axis.point(along: position, cross: leadingInset)
                let result = _layoutGroup(group, container: containerSize, origin: origin, section: s, start: next, count: itemCount, axis: axis)
                guard result.consumed > 0 else { break }
                items += result.items
                itemSupplementaries += result.supplementaries
                position += axis.along(result.size)
                next += result.consumed
            }
        } else {
            // Groups run across the scrolling axis, in the section's own scroll view.
            laid.orthogonal = true
            laid.leadingInset = leadingInset
            laid.contentLeading = leadingInset
            laid.trailingInset = trailingInset
            let orthogonalAxis = _Axis(vertical: !axis.vertical)
            // Fractions across the scrolling axis are of the section's width (less its insets), as on iOS.
            let groupContainer = containerSize
            var along: CGFloat = 0
            var thickness: CGFloat = 0
            var next = 0
            while next < itemCount {
                if next > 0 { along += section.interGroupSpacing }
                // Laid out with the strip at cross 0, then moved to the band.
                let origin = orthogonalAxis.point(along: along, cross: 0)
                let result = _layoutGroup(group, container: groupContainer, origin: origin, section: s, start: next, count: itemCount, axis: axis)
                guard result.consumed > 0 else { break }
                items += result.items
                itemSupplementaries += result.supplementaries
                laid.groupSpans.append((along, along + orthogonalAxis.along(result.size)))
                along += orthogonalAxis.along(result.size)
                thickness = max(thickness, orthogonalAxis.cross(result.size))
                next += result.consumed
            }
            laid.contentLength = along
            laid.band = axis.vertical ? CGRect(x: 0, y: position, width: crossLength, height: thickness)
                : CGRect(x: position, y: 0, width: thickness, height: crossLength)
            for a in items + itemSupplementaries {
                a.frame = a.frame.offsetBy(dx: laid.band.minX, dy: laid.band.minY)
                a._orthogonalSection = s
            }
            // Centered paging has room to center the first and last groups (the first shows centered), as on iOS.
            if section.orthogonalScrollingBehavior == .groupPagingCentered, let first = laid.groupSpans.first,
               let last = laid.groupSpans.last {
                laid.leadingInset = max(leadingInset, (crossLength - (first.end - first.start)) / 2)
                laid.trailingInset = max(trailingInset, (crossLength - (last.end - last.start)) / 2)
            }
            // As on iOS, a paging section starts at the page nearest offset 0: centered paging shows its second
            // group centered when the first doesn't fill the start.
            if _orthogonalOffsets[s] == nil { _orthogonalOffsets[s] = Self._nearestPage(laid, to: 0, visibleLength: crossLength) ?? -laid.leadingInset }
            position += thickness
        }
        position += axis.trailing(insets)
        let contentEnd = position
        laid.contentFrame = axis.vertical ? CGRect(x: 0, y: contentStart, width: crossLength, height: contentEnd - contentStart)
            : CGRect(x: contentStart, y: 0, width: contentEnd - contentStart, height: crossLength)

        // List styling: each cell learns its place in the section.
        if let list {
            let firstIsHeader = list.configuration.headerMode == .firstItemInSection
            for (i, a) in items.enumerated() {
                let role: _ListItemInfo.Role = firstIsHeader && i == 0 ? .header : .cell
                a._listInfo = list.info(role: role, first: i == (firstIsHeader ? 1 : 0), last: i == items.count - 1, indexPath: a.indexPath)
            }
        }

        // Footers.
        for item in footers {
            let a = _boundaryAttributes(item, indexPath: boundaryIndexPath(item.elementKind), crossStart: supplementaryStart, crossLength: supplementaryLength,
                                        visibleLength: visibleLength, position: position, leading: false, axis: axis)
            if let list { a._listInfo = list.info(role: .footer, first: true, last: true, indexPath: a.indexPath) }
            laid.boundary.append((a, item))
            if item.extendsBoundary { position += axis.along(a.size) }
        }
        laid.end = position
        laid.items = items
        laid.itemSupplementaries = itemSupplementaries

        // Backgrounds cover the whole section, less their own insets.
        let sectionFrame = axis.vertical ? CGRect(x: 0, y: start, width: crossLength, height: position - start)
            : CGRect(x: start, y: 0, width: position - start, height: crossLength)
        var decorationCounts: [String: Int] = [:]
        for d in section.decorationItems {
            let n = decorationCounts[d.elementKind, default: 0]
            decorationCounts[d.elementKind] = n + 1
            let a = _make(.decorationView, d.elementKind, IndexPath(item: n, section: s))
            let i = d.contentInsets
            a.frame = CGRect(x: sectionFrame.minX + i.leading, y: sectionFrame.minY + i.top,
                             width: max(0, sectionFrame.width - i.leading - i.trailing), height: max(0, sectionFrame.height - i.top - i.bottom))
            a.zIndex = d.zIndex
            laid.decorations.append(a)
        }
        return laid
    }

    /// The extra insets a `UIContentInsetsReference` adds across the scrolling axis, beyond the adjusted
    /// content insets the content area already leaves out.
    private func _referenceInsets(_ reference: UIContentInsetsReference, cv: UICollectionView, axis: _Axis) -> (leading: CGFloat, trailing: CGFloat) {
        let adjusted = cv.adjustedContentInset
        let base = axis.vertical ? (adjusted.left, adjusted.right) : (adjusted.top, adjusted.bottom)
        let wanted: (CGFloat, CGFloat)
        switch reference {
        case .automatic, .safeArea:
            let s = cv.safeAreaInsets
            wanted = axis.vertical ? (s.left, s.right) : (s.top, s.bottom)
        case .layoutMargins:
            let m = cv.layoutMargins
            wanted = axis.vertical ? (m.left, m.right) : (m.top, m.bottom)
        case .readableContent:
            let frame = cv.readableContentGuide.layoutFrame
            wanted = axis.vertical ? (frame.minX - cv.bounds.minX, cv.bounds.maxX - frame.maxX) : (frame.minY - cv.bounds.minY, cv.bounds.maxY - frame.maxY)
        case .none:
            return (-base.0, -base.1)
        }
        return (max(0, wanted.0 - base.0), max(0, wanted.1 - base.1))
    }

    // MARK: Groups

    struct _GroupResult {
        var size: CGSize
        var consumed: Int
        var items: [UICollectionViewLayoutAttributes]
        var supplementaries: [UICollectionViewLayoutAttributes]
    }

    /// Lays out one instance of `group` at `origin`, filled with items from `start` on (of `count` in the
    /// section). The group's dimensions are resolved against `container`.
    private func _layoutGroup(_ group: NSCollectionLayoutGroup, container: CGSize, origin: CGPoint, section s: Int, start: Int, count: Int,
                              axis sectionAxis: _Axis) -> _GroupResult {
        let ls = group.layoutSize
        var size = CGSize(width: ls.widthDimension._resolve(in: container), height: ls.heightDimension._resolve(in: container))
        let estW = ls.widthDimension.isEstimated, estH = ls.heightDimension.isEstimated
        var insets = group.contentInsets
        if estW { insets.leading = 0; insets.trailing = 0 }
        if estH { insets.top = 0; insets.bottom = 0 }
        let inner = CGSize(width: max(0, size.width - insets.leading - insets.trailing), height: max(0, size.height - insets.top - insets.bottom))
        var result = _GroupResult(size: size, consumed: 0, items: [], supplementaries: [])

        if group._axis == 2 {
            // Custom: the provider's frames, one item each.
            let environment = _CollectionLayoutEnvironment(container: _CollectionLayoutContainer(contentSize: size, contentInsets: insets),
                                                           traitCollection: collectionView?.traitCollection ?? UITraitCollection.current)
            let frames = group._itemProvider?(environment) ?? []
            for (i, custom) in frames.enumerated() where start + i < count {
                let ip = IndexPath(item: start + i, section: s)
                let a = _make(.cell, nil, ip)
                a.frame = custom.frame.offsetBy(dx: origin.x + insets.leading, dy: origin.y + insets.top)
                a.zIndex = custom.zIndex
                result.items.append(a)
                result.consumed += 1
            }
            result.supplementaries += _supplementaries(of: group, frame: CGRect(origin: origin, size: size), indexPath: IndexPath(item: start, section: s))
            return result
        }

        let axis = _Axis(vertical: group._axis == 1)
        let alongLength = axis.along(inner)
        let spacing = group.interItemSpacing
        let minSpacing = spacing?.spacing ?? 0

        // Each slot: a leaf item or a nested group, with its size and (for leaves) its index path.
        struct Slot {
            var item: NSCollectionLayoutItem
            var size: CGSize
            var leaf: IndexPath?
            var estimatedAlong: Bool
            var estimatedCross: Bool
            var fractionalCross: Bool
            var nested: _GroupResult?
            var uniformCross: Bool
        }
        var slots: [Slot] = []
        var next = start
        var used: CGFloat = 0
        let fixedCount = group._count
        // With `count:`, the slots share the group's length equally.
        let countSlotLength: CGFloat? = fixedCount.map { n in max(0, (alongLength - minSpacing * CGFloat(n - 1)) / CGFloat(n)) }
        var subitemIndex = 0
        let groupCrossEstimated = axis.vertical ? estW : estH
        let groupAlongEstimated = axis.vertical ? estH : estW
        while next < count {
            if let n = fixedCount, slots.count >= n { break }
            // A group sized by its items takes each subitem once.
            if fixedCount == nil, groupAlongEstimated, subitemIndex >= group._subitems.count { break }
            let item = fixedCount != nil ? group._subitems[0] : group._subitems[subitemIndex % group._subitems.count]
            subitemIndex += 1
            let itemSize = item.layoutSize
            var slotSize = CGSize(width: itemSize.widthDimension._resolve(in: inner), height: itemSize.heightDimension._resolve(in: inner))
            if let l = countSlotLength { slotSize = axis.size(along: l, cross: axis.cross(slotSize)) }
            let alongDim = axis.vertical ? itemSize.heightDimension : itemSize.widthDimension
            let crossDim = axis.vertical ? itemSize.widthDimension : itemSize.heightDimension
            // Fixed-size groups stop when the next item doesn't fit (the first always goes in).
            let edge = _edgeSpacingAlong(item, axis: axis)
            if fixedCount == nil, !groupAlongEstimated, !slots.isEmpty {
                let needed = used + minSpacing + edge + axis.along(slotSize)
                if needed > alongLength + 0.5 { break }
            }
            var slot = Slot(item: item, size: slotSize, leaf: nil, estimatedAlong: countSlotLength == nil && alongDim.isEstimated,
                            estimatedCross: crossDim.isEstimated, fractionalCross: axis.vertical ? crossDim.isFractionalWidth : crossDim.isFractionalHeight,
                            nested: nil, uniformCross: crossDim.isUniformAcrossSiblings)
            if let nested = item as? NSCollectionLayoutGroup {
                let r = _layoutGroup(nested, container: inner, origin: .zero, section: s, start: next, count: count, axis: sectionAxis)
                guard r.consumed > 0 else { break }
                slot.size = countSlotLength.map { axis.size(along: $0, cross: axis.cross(r.size)) } ?? r.size
                slot.nested = r
                next += r.consumed
            } else {
                let ip = IndexPath(item: next, section: s)
                slot.leaf = ip
                if slot.estimatedAlong || slot.estimatedCross {
                    if let measured = collectionView?._measuredItemSize(at: ip) {
                        var m = slot.size
                        if slot.estimatedAlong { m = axis.size(along: axis.along(measured), cross: axis.cross(m)) }
                        if slot.estimatedCross { m = axis.size(along: axis.along(m), cross: axis.cross(measured)) }
                        slot.size = m
                    }
                }
                next += 1
            }
            used += (slots.isEmpty ? 0 : minSpacing) + edge + axis.along(slot.size)
            slots.append(slot)
            if fixedCount == nil && group._subitems.count == 1 && axis.along(slot.size) <= 0 { break }
        }
        guard !slots.isEmpty else { return result }
        result.consumed = next - start

        // The group's cross size: its own, or (estimated) the biggest slot's.
        var crossLength = axis.cross(inner)
        if groupCrossEstimated {
            let fixed = slots.filter { !$0.fractionalCross }.map { axis.cross($0.size) + _edgeSpacingCross(of: $0.item, axis: axis) }
            if let m = fixed.max() { crossLength = m }
        }
        // Siblings uniform across the cross axis take the biggest one's size.
        let uniform = slots.filter(\.uniformCross).map { axis.cross($0.size) }.max()
        for i in slots.indices {
            if slots[i].fractionalCross {
                let dim = axis.vertical ? slots[i].item.layoutSize.widthDimension : slots[i].item.layoutSize.heightDimension
                slots[i].size = axis.size(along: axis.along(slots[i].size), cross: dim._value * crossLength)
            }
            if slots[i].uniformCross, let uniform { slots[i].size = axis.size(along: axis.along(slots[i].size), cross: uniform) }
        }
        // The group's length along its axis: its own, or (estimated) what the slots take.
        var length = alongLength
        let totalAlong = slots.reduce(CGFloat(0)) { $0 + axis.along($1.size) } + slots.reduce(CGFloat(0)) { $0 + _edgeSpacingAlong($1.item, axis: axis) }
        if groupAlongEstimated { length = totalAlong + minSpacing * CGFloat(slots.count - 1) }

        // Spacing: fixed amounts first, then what's left shared by the flexible spacings.
        var flexibleCount = spacing?.isFlexible == true ? slots.count - 1 : 0
        for slot in slots {
            if let e = slot.item.edgeSpacing {
                if axis.leadingSpacing(e)?.isFlexible == true { flexibleCount += 1 }
                if axis.trailingSpacing(e)?.isFlexible == true { flexibleCount += 1 }
            }
        }
        let leftover = max(0, length - totalAlong - minSpacing * CGFloat(slots.count - 1))
        let extra = flexibleCount > 0 ? leftover / CGFloat(flexibleCount) : 0

        var along: CGFloat = 0
        for (i, slot) in slots.enumerated() {
            if i > 0 { along += minSpacing + (spacing?.isFlexible == true ? extra : 0) }
            if let e = slot.item.edgeSpacing, let lead = axis.leadingSpacing(e) { along += lead.spacing + (lead.isFlexible ? extra : 0) }
            // Across the group: after the leading edge spacing, or centered between flexible ones.
            var cross: CGFloat = 0
            let slotCross = axis.cross(slot.size)
            if let e = slot.item.edgeSpacing {
                let top = axis.crossLeadingSpacing(e), bottom = axis.crossTrailingSpacing(e)
                let room = max(0, crossLength - slotCross - (top?.spacing ?? 0) - (bottom?.spacing ?? 0))
                let flexibles = (top?.isFlexible == true ? 1 : 0) + (bottom?.isFlexible == true ? 1 : 0)
                cross = (top?.spacing ?? 0) + (top?.isFlexible == true ? room / CGFloat(max(1, flexibles)) : 0)
            }
            let slotOrigin = axis.point(along: along, cross: cross)
            let frame = CGRect(x: origin.x + insets.leading + slotOrigin.x, y: origin.y + insets.top + slotOrigin.y, width: slot.size.width, height: slot.size.height)
            if let nested = slot.nested {
                let dx = frame.minX, dy = frame.minY
                for a in nested.items + nested.supplementaries { a.frame = a.frame.offsetBy(dx: dx, dy: dy) }
                result.items += nested.items
                result.supplementaries += nested.supplementaries
            } else if let ip = slot.leaf {
                let a = _make(.cell, nil, ip)
                var ci = slot.item.contentInsets
                let itemEstW = slot.item.layoutSize.widthDimension.isEstimated, itemEstH = slot.item.layoutSize.heightDimension.isEstimated
                if itemEstW { ci.leading = 0; ci.trailing = 0 }
                if itemEstH { ci.top = 0; ci.bottom = 0 }
                a.frame = CGRect(x: frame.minX + ci.leading, y: frame.minY + ci.top,
                                 width: max(0, frame.width - ci.leading - ci.trailing), height: max(0, frame.height - ci.top - ci.bottom))
                a._fixedWidth = !itemEstW || (countSlotLength != nil && !axis.vertical)
                a._fixedHeight = !itemEstH || (countSlotLength != nil && axis.vertical)
                if (!a._fixedWidth || !a._fixedHeight), collectionView?._measuredItemSize(at: ip) == nil {
                    _unmeasuredItems[ip] = (a.size, !a._fixedWidth, !a._fixedHeight)
                }
                result.items.append(a)
                result.supplementaries += _supplementaries(of: slot.item, frame: a.frame, indexPath: ip)
            }
            along += axis.along(slot.size)
            if let e = slot.item.edgeSpacing, let trail = axis.trailingSpacing(e) { along += trail.spacing + (trail.isFlexible ? extra : 0) }
        }
        let used2 = groupAlongEstimated ? along : length
        size = axis.size(along: used2 + axis.leading(insets) + axis.trailing(insets), cross: crossLength + axis.crossLeading(insets) + axis.crossTrailing(insets))
        result.size = size
        result.supplementaries += _supplementaries(of: group, frame: CGRect(origin: origin, size: size), indexPath: IndexPath(item: start, section: s))
        return result
    }

    private func _edgeSpacingAlong(_ item: NSCollectionLayoutItem, axis: _Axis) -> CGFloat {
        guard let e = item.edgeSpacing else { return 0 }
        return (axis.leadingSpacing(e)?.spacing ?? 0) + (axis.trailingSpacing(e)?.spacing ?? 0)
    }

    private func _edgeSpacingCross(of item: NSCollectionLayoutItem, axis: _Axis) -> CGFloat {
        guard let e = item.edgeSpacing else { return 0 }
        return (axis.crossLeadingSpacing(e)?.spacing ?? 0) + (axis.crossTrailingSpacing(e)?.spacing ?? 0)
    }

    /// An item's or group's supplementary items, anchored to its frame.
    private func _supplementaries(of item: NSCollectionLayoutItem, frame: CGRect, indexPath: IndexPath) -> [UICollectionViewLayoutAttributes] {
        item.supplementaryItems.map { sup in
            let size = CGSize(width: sup.layoutSize.widthDimension._resolve(in: frame.size), height: sup.layoutSize.heightDimension._resolve(in: frame.size))
            let a = _make(.supplementaryView, sup.elementKind, indexPath)
            a.frame = sup._frame(in: frame, size: size)
            a.zIndex = sup.zIndex
            return a
        }
    }

    // MARK: Queries

    /// An orthogonal section's attributes as they show: moved by its scroll view's offset.
    private func _shown(_ a: UICollectionViewLayoutAttributes, in section: _Section) -> UICollectionViewLayoutAttributes {
        guard section.orthogonal else { return a }
        let offset = _orthogonalOffsets[section.index] ?? -section.leadingInset
        let copy = a.copy() as! UICollectionViewLayoutAttributes
        copy.frame = _vertical ? a.frame.offsetBy(dx: -offset, dy: 0) : a.frame.offsetBy(dx: 0, dy: -offset)
        return copy
    }

    /// A pinned boundary item's frame: held at the visible edge while its section shows.
    private func _pinned(_ a: UICollectionViewLayoutAttributes, item: NSCollectionLayoutBoundarySupplementaryItem, section: _Section?) -> UICollectionViewLayoutAttributes {
        guard item.pinToVisibleBounds, let cv = collectionView else { return a }
        let vertical = _vertical
        let inset = cv.adjustedContentInset
        let b = cv.bounds
        let copy = a.copy() as! UICollectionViewLayoutAttributes
        var f = copy.frame
        let lo = section?.start ?? 0, hi = section?.end ?? _contentSize.height
        let leading = _isLeadingAlignment(item.alignment, vertical: vertical)
        if vertical {
            if leading { f.origin.y = min(max(f.minY, b.minY + inset.top), max(f.minY, hi - f.height)) }
            else { f.origin.y = max(min(f.minY, b.maxY - inset.bottom - f.height), lo) }
        } else {
            let hiX = section?.end ?? _contentSize.width
            if leading { f.origin.x = min(max(f.minX, b.minX + inset.left), max(f.minX, hiX - f.width)) }
            else { f.origin.x = max(min(f.minX, b.maxX - inset.right - f.width), lo) }
        }
        copy.frame = f
        return copy
    }

    open override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        let vertical = _vertical
        let lo = vertical ? rect.minY : rect.minX, hi = vertical ? rect.maxY : rect.maxX
        var result: [UICollectionViewLayoutAttributes] = []
        for (a, item) in _global {
            let shown = _pinned(a, item: item, section: nil)
            if shown.frame.intersects(rect) { result.append(shown) }
        }
        for section in _sections where section.end >= lo && section.start <= hi {
            var visible: [UICollectionViewLayoutAttributes] = []
            // Laid-out attributes whose shown frame meets the rect.
            var laidOut: [UICollectionViewLayoutAttributes] = []
            for a in section.items + section.itemSupplementaries {
                let shown = _shown(a, in: section)
                if shown.frame.intersects(rect) { visible.append(shown); laidOut.append(a) }
            }
            if let handler = section.section.visibleItemsInvalidationHandler, let environment = _environment {
                let offset: CGPoint
                let wrapped: [_CollectionLayoutVisibleItem]
                if section.orthogonal {
                    // As on iOS: frames in the section's own coordinates (its leading inset included), and the
                    // offset they are moved back by to show.
                    let lead = section.contentLeading
                    let o = (_orthogonalOffsets[section.index] ?? -section.leadingInset) + lead
                    offset = vertical ? CGPoint(x: o, y: 0) : CGPoint(x: 0, y: o)
                    wrapped = laidOut.map {
                        let copy = $0.copy() as! UICollectionViewLayoutAttributes
                        copy.frame = vertical ? copy.frame.offsetBy(dx: lead, dy: 0) : copy.frame.offsetBy(dx: 0, dy: lead)
                        return _CollectionLayoutVisibleItem(attributes: copy, name: $0.representedElementKind ?? "")
                    }
                    handler(wrapped, offset, environment)
                    visible = wrapped.map {
                        let a = $0.attributes
                        a.frame = vertical ? a.frame.offsetBy(dx: -o, dy: 0) : a.frame.offsetBy(dx: 0, dy: -o)
                        return a
                    }
                } else {
                    offset = collectionView?.contentOffset ?? .zero
                    wrapped = visible.map { _CollectionLayoutVisibleItem(attributes: $0.copy() as! UICollectionViewLayoutAttributes, name: $0.representedElementKind ?? "") }
                    handler(wrapped, offset, environment)
                    visible = wrapped.map(\.attributes)
                }
            }
            result += visible
            for (a, item) in section.boundary {
                let shown = _pinned(a, item: item, section: section)
                if shown.frame.intersects(rect) { result.append(shown) }
            }
            for a in section.decorations where a.frame.intersects(rect) { result.append(a) }
        }
        return result
    }

    open override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard indexPath.count == 2, let section = _sections.first(where: { $0.index == indexPath.section }),
              indexPath.item >= 0, indexPath.item < section.items.count else { return nil }
        return _shown(section.items[indexPath.item], in: section)
    }

    open override func layoutAttributesForSupplementaryView(ofKind elementKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        if indexPath.count == 1 {
            return _global.first { $0.attributes.representedElementKind == elementKind && $0.attributes.indexPath == indexPath }
                .map { _pinned($0.attributes, item: $0.item, section: nil) }
        }
        guard indexPath.count == 2, let section = _sections.first(where: { $0.index == indexPath.section }) else { return nil }
        if let b = section.boundary.first(where: { $0.attributes.representedElementKind == elementKind && $0.attributes.indexPath == indexPath }) {
            return _pinned(b.attributes, item: b.item, section: section)
        }
        return section.itemSupplementaries.first { $0.representedElementKind == elementKind && $0.indexPath == indexPath }.map { _shown($0, in: section) }
    }

    open override func layoutAttributesForDecorationView(ofKind elementKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard indexPath.count == 2, let section = _sections.first(where: { $0.index == indexPath.section }) else { return nil }
        return section.decorations.first { $0.representedElementKind == elementKind && $0.indexPath == indexPath }
    }

    /// Pinned headers move as the content scrolls; a new size lays everything out again.
    open override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        guard let cv = collectionView else { return false }
        return newBounds.size != cv.bounds.size
    }

    // MARK: Orthogonal sections

    /// The orthogonal section whose strip holds `point` (content coordinates).
    func _orthogonalSection(at point: CGPoint) -> _Section? {
        _sections.first { $0.orthogonal && $0.band.contains(point) }
    }

    /// A paging section's page offset nearest `offset`, or nil for a section that doesn't page by groups.
    static func _nearestPage(_ section: _Section, to offset: CGFloat, visibleLength: CGFloat) -> CGFloat? {
        let behavior = section.section.orthogonalScrollingBehavior
        guard behavior == .groupPaging || behavior == .groupPagingCentered, !section.groupSpans.isEmpty else { return nil }
        let lead = section.leadingInset
        let maxOffset = max(-lead, section.contentLength + section.trailingInset - visibleLength)
        let centered = behavior == .groupPagingCentered
        let targets = section.groupSpans.map { span -> CGFloat in
            let target = centered ? (span.start + span.end) / 2 - visibleLength / 2 : span.start - lead
            return centered ? target : min(max(target, -lead), maxOffset)
        }
        return targets.min { abs($0 - offset) < abs($1 - offset) }
    }

    /// An offset an app set on a paging section's scroll view: iOS moves it to the nearest page when it lays out.
    final func _snappedOrthogonalOffset(section s: Int, offset: CGFloat) -> CGFloat {
        guard let section = _sections.first(where: { $0.index == s }) else { return offset }
        let length = _vertical ? section.band.width : section.band.height
        return Self._nearestPage(section, to: offset, visibleLength: length) ?? offset
    }

    /// Where an orthogonal section's scroll view comes to rest after a drag, for its scrolling behavior.
    func _orthogonalTarget(section s: Int, proposed: CGFloat, current: CGFloat, start: CGFloat, velocity: CGFloat, visibleLength: CGFloat) -> CGFloat {
        guard let section = _sections.first(where: { $0.index == s }), !section.groupSpans.isEmpty else { return proposed }
        let lead = section.leadingInset
        let maxOffset = max(-lead, section.contentLength + section.trailingInset - visibleLength)
        func clamp(_ x: CGFloat) -> CGFloat { min(max(x, -lead), maxOffset) }
        switch section.section.orthogonalScrollingBehavior {
        case .continuousGroupLeadingBoundary:
            let targets = section.groupSpans.map { $0.start - lead }
            return clamp(targets.min { abs($0 - proposed) < abs($1 - proposed) } ?? proposed)
        case .groupPaging, .groupPagingCentered:
            let centered = section.section.orthogonalScrollingBehavior == .groupPagingCentered
            let targets = section.groupSpans.map { centered ? ($0.start + $0.end) / 2 - visibleLength / 2 : $0.start - lead }
            // One group at a time, in the fling's direction.
            let nearestToStart = targets.indices.min { abs(targets[$0] - start) < abs(targets[$1] - start) } ?? 0
            var index = nearestToStart
            if velocity > 200 { index += 1 } else if velocity < -200 { index -= 1 } else {
                index = targets.indices.min { abs(targets[$0] - current) < abs(targets[$1] - current) } ?? nearestToStart
            }
            index = min(max(index, 0), targets.count - 1)
            return centered ? min(max(targets[index], -lead - visibleLength), maxOffset + visibleLength) : clamp(targets[index])
        default:
            return proposed
        }
    }

    // MARK: @generated stubs begin UICollectionViewCompositionalLayout
    // MARK: @generated stubs end
}

/// Picks the scrolling axis's or the cross axis's half of sizes, points, insets and spacings.
struct _Axis {
    /// Whether "along" is the vertical axis.
    let vertical: Bool

    func along(_ s: CGSize) -> CGFloat { vertical ? s.height : s.width }
    func cross(_ s: CGSize) -> CGFloat { vertical ? s.width : s.height }
    func size(along: CGFloat, cross: CGFloat) -> CGSize { vertical ? CGSize(width: cross, height: along) : CGSize(width: along, height: cross) }
    func point(along: CGFloat, cross: CGFloat) -> CGPoint { vertical ? CGPoint(x: cross, y: along) : CGPoint(x: along, y: cross) }
    func leading(_ i: NSDirectionalEdgeInsets) -> CGFloat { vertical ? i.top : i.leading }
    func trailing(_ i: NSDirectionalEdgeInsets) -> CGFloat { vertical ? i.bottom : i.trailing }
    func crossLeading(_ i: NSDirectionalEdgeInsets) -> CGFloat { vertical ? i.leading : i.top }
    func crossTrailing(_ i: NSDirectionalEdgeInsets) -> CGFloat { vertical ? i.trailing : i.bottom }
    @MainActor func leadingSpacing(_ e: NSCollectionLayoutEdgeSpacing) -> NSCollectionLayoutSpacing? { vertical ? e._top : e._leading }
    @MainActor func trailingSpacing(_ e: NSCollectionLayoutEdgeSpacing) -> NSCollectionLayoutSpacing? { vertical ? e._bottom : e._trailing }
    @MainActor func crossLeadingSpacing(_ e: NSCollectionLayoutEdgeSpacing) -> NSCollectionLayoutSpacing? { vertical ? e._leading : e._top }
    @MainActor func crossTrailingSpacing(_ e: NSCollectionLayoutEdgeSpacing) -> NSCollectionLayoutSpacing? { vertical ? e._trailing : e._bottom }
}
