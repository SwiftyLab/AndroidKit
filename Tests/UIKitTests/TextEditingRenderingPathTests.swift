import Foundation
import Testing
import TextEngine
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TextEditingRenderingPathTests {
        private final class RedactedField: UITextField {
            var hidesText = false
            override func text(in range: UITextRange) -> String? { hidesText ? nil : super.text(in: range) }
        }

        @Test func tokenizationDistinguishesWordDirectionAndAnUnavailableDocumentSnapshot() throws {
            useTestFonts()
            let field = RedactedField(frame: CGRect(x: 0, y: 0, width: 280, height: 48))
            field.text = "One two"
            let tokenizer = UITextInputStringTokenizer(textInput: field)
            let first = field.beginningOfDocument
            let end = field.endOfDocument
            let afterOne = try #require(field.position(from: first, offset: 3))
            let forward = UITextDirection.storage(.forward)
            let backward = UITextDirection.storage(.backward)
            #expect(tokenizer.isPosition(afterOne, atBoundary: .character, inDirection: forward))
            #expect(!tokenizer.isPosition(afterOne, withinTextUnit: .word, inDirection: forward))
            #expect(tokenizer.isPosition(afterOne, withinTextUnit: .word, inDirection: backward))
            let previous = try #require(tokenizer.rangeEnclosingPosition(afterOne, with: .word, inDirection: backward))
            #expect(field.text(in: previous) == "One")
            #expect(tokenizer.rangeEnclosingPosition(end, with: .word, inDirection: forward) == nil)
            for unit in [UITextGranularity.document, .paragraph, .line] {
                let enclosing = try #require(tokenizer.rangeEnclosingPosition(end, with: unit, inDirection: forward))
                #expect(field.text(in: enclosing) == "One two")
            }
            #expect(field.offset(from: UITextPosition(), to: end) == 7)
            field.hidesText = true
            #expect(tokenizer.rangeEnclosingPosition(afterOne, with: .word, inDirection: backward) == nil)
            #expect(tokenizer.isPosition(afterOne, atBoundary: .character, inDirection: backward))
            #expect(field.text == "One two")
        }

        @Test func editingBeforeTheViewAttachesRespectsUnicodeOffsetsAndClampsArrowKeys() {
            useTestFonts()
            let editor = _TextEditor()
            editor.setText(NSAttributedString(string: "A B"))
            #expect(editor.replace(NSRange(location: 1, length: 1), with: "🚆"))
            #expect(editor.string == "A🚆B" && editor.selection.location == 3)
            #expect(editor.handleKey(code: 19, modifiers: 0))
            #expect(editor.selection == NSRange(location: 0, length: 0))
            #expect(editor.handleKey(code: 20, modifiers: 0))
            #expect(editor.selection == NSRange(location: 4, length: 0))
            #expect(editor.replace(NSRange(location: 1, length: 2), with: " "))
            #expect(editor.string == "A B" && editor.selection.location == 2)
            #expect(editor.storage.attributes(at: 1, effectiveRange: nil).isEmpty)
        }

        @Test func aWrappedCaretUsesOnlyOneLineForEachAffinity() throws {
            useTestFonts()
            let storage = NSTextContentStorage()
            storage.attributedString = NSAttributedString(string: "Visit the south shore by train.")
            let manager = NSTextLayoutManager()
            manager.textContainer = NSTextContainer(size: CGSize(width: 88, height: 300))
            storage.addTextLayoutManager(manager)
            let start = storage.documentRange.location
            let fragment = try #require(manager.textLayoutFragment(for: start))
            let lines = fragment.textLineFragments
            try #require(lines.count > 1)
            let edge = try #require(storage.location(start, offsetBy: lines[1].characterRange.location))
            let caret = NSTextRange(location: edge)
            var upstream = [CGRect]()
            var downstream = [CGRect]()
            manager.enumerateTextSegments(in: caret, type: .selection, options: [.upstreamAffinity]) { _, rect, _, _ in
                upstream.append(rect)
                return true
            }
            manager.enumerateTextSegments(in: caret, type: .selection, options: []) { _, rect, _, _ in
                downstream.append(rect)
                return true
            }
            try #require(upstream.count == 1 && downstream.count == 1)
            #expect(upstream[0].minY < downstream[0].minY && upstream[0].minX > downstream[0].minX)
        }

        private final class Observer: NSObject, NSTextContentStorageDelegate {}

        @Test func defaultEnumerationRetainsEveryParagraphAndAllowsClippedFragments() throws {
            useTestFonts()
            let storage = NSTextContentStorage()
            let observer = Observer()
            defer { withExtendedLifetime(observer) {} }
            storage.delegate = observer
            storage.attributedString = NSAttributedString(string: "City light\nFerry")
            var elements = [NSTextElement]()
            _ = storage.enumerateTextElements(from: nil, options: []) { elements.append($0); return true }
            try #require(elements.count == 2)
            let start = storage.documentRange.location
            let split = try #require(storage.location(start, offsetBy: 4))
            let prefix = try #require(NSTextRange(location: start, end: split))
            let fragment = NSTextLayoutFragment(textElement: elements[0], range: prefix)
            #expect(fragment._text.string == "City")
            #expect(fragment.textLineFragments.first?.characterRange.length == 4)
            let placeholder = _TK2.estimatedLines(NSAttributedString(string: ""), content: 0, width: 42)
            #expect(placeholder.count == 1 && placeholder.first?.width == 0)
        }

        @Test func clearingIgnoredWordsRemovesOnlyThisCheckersExceptions() {
            let first = UITextChecker()
            let other = UITextChecker()
            first.ignoreWord("Pinebridge")
            #expect(first.ignoredWords == ["Pinebridge"])
            first.ignoredWords = nil
            #expect(first.ignoredWords == nil && other.ignoredWords == nil)
        }

        @Test func anUnattachedContainerClaimsNoGlyphsBeforeTheFirstLayout() {
            useTestFonts()
            let storage = NSTextStorage(string: "Place", attributes: [.font: UIFont.systemFont(ofSize: 15)])
            let manager = NSLayoutManager()
            let column = NSTextContainer(size: CGSize(width: 200, height: 60))
            storage.addLayoutManager(manager)
            #expect(manager.glyphRange(for: column) == NSRange(location: 0, length: 0))
            manager.addTextContainer(column)
            #expect(manager.glyphRange(for: column) == NSRange(location: 0, length: 5))
        }
    }
}

extension SharedStateTests.TextEditingRenderingPathTests {
    @Test func compressedSingleLineKeepsTheOriginalLinkAndUnscaledAttributes() throws {
        useTestFonts()
        let text = NSMutableAttributedString(string: "Board & transfer at gate twelve")
        let link = NSRange(location: 0, length: 16)
        text.addAttribute(.link, value: "route?id=\"B\"", range: link)
        let full = NSRange(location: 0, length: text.length)
        text.fixAttributes(in: NSRange(location: text.length, length: 0))
        let context = NSStringDrawingContext()
        context.minimumScaleFactor = 0.3
        let wide = text.boundingRect(with: CGSize(width: 1000, height: 80), options: [], context: context)
        #expect(context.actualScaleFactor == 1)
        let limit = wide.width * 0.65
        let small = text.boundingRect(with: CGSize(width: limit, height: 80), options: [], context: context)
        #expect(context.actualScaleFactor >= 0.3 && context.actualScaleFactor < 1)
        #expect(small.width <= limit + 1 && small.height < wide.height)
        #expect(text.attribute(.font, at: 0, effectiveRange: nil) == nil)
        let data = try text.data(from: full, documentAttributes: [.documentType: "NSHTML"])
        let html = String(decoding: data, as: UTF8.self)
        #expect(html.contains("href=\"route?id=&quot;B&quot;\""))
        #expect(html.contains("Board &amp; transfer"))
        #expect(text.string == "Board & transfer at gate twelve")
    }

    @Test func movingOneLineKeepsOtherGlyphsInPlaceAndUsesItsInkForHitTests() throws {
        useTestFonts()
        let storage = NSTextStorage(string: "North\nSouth")
        defer { withExtendedLifetime(storage) {} }
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 180, height: 300))
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        var first = NSRange(location: 0, length: 0)
        let line = manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: &first)
        try #require(first == NSRange(location: 0, length: 6))
        let second = manager.lineFragmentRect(forGlyphAt: 6, effectiveRange: nil)
        let moved = line.offsetBy(dx: 0, dy: 80)
        let ink = CGRect(x: 2, y: moved.maxY + 6, width: 64, height: 14)
        manager.setLineFragmentRect(moved, forGlyphRange: first, usedRect: ink)
        #expect(manager.lineFragmentRect(forGlyphAt: 6, effectiveRange: nil) == second)
        #expect(manager.glyphRange(forBoundingRect: ink, in: container) == first)
        #expect(manager.glyphRange(forBoundingRect: line.insetBy(dx: 2, dy: 2), in: container).length == 0)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 180, height: 180))
        func draw(_ range: NSRange) throws -> Data {
            let image = renderer.image { _ in manager.drawGlyphs(forGlyphRange: range, at: .zero) }
            return try #require(image.pngData())
        }
        let blank = try draw(NSRange(location: 0, length: 0))
        let atEnd = try draw(NSRange(location: storage.length, length: 0))
        let glyphs = try draw(first)
        #expect(blank == atEnd)
        #expect(glyphs != blank)
    }

    @Test func blankFirstParagraphRespectsTheLineLimitBeforeASecondParagraph() {
        useTestFonts()
        let storage = NSTextStorage(string: "\nLonger message")
        defer { withExtendedLifetime(storage) {} }
        let container = NSTextContainer(size: CGSize(width: 185, height: 300))
        container.maximumNumberOfLines = 1
        container.lineBreakMode = .byTruncatingTail
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        #expect(manager.glyphRange(for: container) == NSRange(location: 0, length: 1))
        #expect(manager.truncatedGlyphRange(inLineFragmentForGlyphAt: 0).location == NSNotFound)
        container.maximumNumberOfLines = 0
        #expect(manager.glyphRange(for: container).length == storage.length)
        let second = manager.lineFragmentRect(forGlyphAt: 1, effectiveRange: nil)
        #expect(second.minY > manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).minY)
    }

    @Test func tableWithOneFixedColumnGivesTheOtherColumnTheRemainingSpace() {
        useTestFonts()
        let table = NSTextTable()
        table.numberOfColumns = 2
        let storage = NSTextStorage(string: "")
        defer { withExtendedLifetime(storage) {} }
        for (index, word) in ["Bay\n", "Time"].enumerated() {
            let block = NSTextTableBlock(table: table, startingRow: 0, rowSpan: 1, startingColumn: index, columnSpan: 1)
            if index == 0 { block.setValue(76, type: .absolute, for: .width) }
            let paragraph = NSMutableParagraphStyle()
            paragraph.textBlocks = [block]
            storage.append(NSAttributedString(string: word, attributes: [.paragraphStyle: paragraph, .font: UIFont.systemFont(ofSize: 14)]))
        }
        let container = NSTextContainer(size: CGSize(width: 300, height: 300))
        container.lineFragmentPadding = 0
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        let first = manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil)
        let second = manager.lineFragmentRect(forGlyphAt: 4, effectiveRange: nil)
        #expect(abs(second.minX - first.minX - 76) < 1)
        #expect(second.width > first.width)
        #expect(abs(first.minY - second.minY) < 1)
    }

    @Test func finalLineHitTestingAndWrappedSelectionsRespectDocumentBoundaries() throws {
        useTestFonts()
        let storage = NSTextContentStorage()
        storage.attributedString = NSAttributedString(string: "North\n\nSouth")
        let manager = NSTextLayoutManager()
        manager.textContainer = NSTextContainer(size: CGSize(width: 200, height: 300))
        storage.addTextLayoutManager(manager)
        manager._viewAlignment = .right
        let start = storage.documentRange.location
        let last = try #require(manager.lineFragmentRange(for: CGPoint(x: 12, y: 1000), inContainerAt: start))
        #expect(storage.offset(from: start, to: last.location) == 7)
        #expect(storage.offset(from: start, to: last.endLocation) == 12)
        let afterNorth = try #require(storage.location(start, offsetBy: 6))
        var strings = [String]()
        manager.enumerateSubstrings(from: afterNorth, options: [.byLines]) { text, _, _, _ in
            if let text { strings.append(text) }
        }
        #expect(strings.last == "South")
        #expect(!strings.contains("North"))

        let editor = _TextEditor()
        let text = NSAttributedString(string: "Turn at the large green sign", attributes: [.font: UIFont.systemFont(ofSize: 16)])
        editor.setText(text)
        editor.block = _Text.layout(text, width: 80, maximumLines: 0, defaultFont: .systemFont(ofSize: 16))
        let lines = editor.block.layout.lines
        try #require(lines.count > 1)
        let edge = lines[1].utf16Range.lowerBound
        let bounds = editor.lineBounds(at: 0)
        #expect(bounds.start == 0 && bounds.end < edge)
        let rects = editor.selectionRects(for: NSRange(location: edge, length: 1))
        try #require(rects.count == 1)
        #expect(rects[0].minY == CGFloat(lines[1].origin.y))
    }
}

extension SharedStateTests.TextEditingRenderingPathTests {
    private final class FilteredTable: UITableView {
        var paused = false
        override func indexPathsForRows(in rect: CGRect) -> [IndexPath]? {
            paused ? nil : super.indexPathsForRows(in: rect)
        }
    }

    @MainActor private final class Stops: NSObject, UITableViewDataSource, UITableViewDelegate, UITableViewDataSourcePrefetching {
        var requested = [IndexPath]()
        var cancelled = [IndexPath]()
        let footer = UITableViewHeaderFooterView(reuseIdentifier: "terminal")
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 25 }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = tableView.dequeueReusableCell(withIdentifier: "stop", for: indexPath)
            cell.textLabel?.text = "Stop \(indexPath.row)"
            return cell
        }
        func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat { 34 }
        func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? { footer }
        func tableView(_ tableView: UITableView, prefetchRowsAt indexPaths: [IndexPath]) { requested += indexPaths }
        func tableView(_ tableView: UITableView, cancelPrefetchingForRowsAt indexPaths: [IndexPath]) { cancelled += indexPaths }
    }

    @Test func visibleFooterStaysAboveReusedCellsAsTheVisibleRangeComesAndGoes() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 300))
        window.isHidden = false
        defer { window.isHidden = true }
        let table = FilteredTable(frame: window.bounds, style: .plain)
        let stops = Stops()
        table.register(UITableViewCell.self, forCellReuseIdentifier: "stop")
        table.contentInsetAdjustmentBehavior = .never
        table.rowHeight = 50
        table.delegate = stops
        table.dataSource = stops
        table.prefetchDataSource = stops
        table.isPrefetchingEnabled = true
        window.addSubview(table)
        table.reloadData()
        table.layoutIfNeeded()
        try #require(table.footerView(forSection: 0) === stops.footer)
        let initial = stops.footer.frame.minY
        table.contentOffset = CGPoint(x: 0, y: 150)
        table.layoutIfNeeded()
        #expect(abs(stops.footer.frame.minY - initial - 150) < 1)
        let footerIndex = try #require(table.subviews.firstIndex { $0 === stops.footer })
        let cell = try #require(table.cellForRow(at: IndexPath(row: 8, section: 0)))
        let cellIndex = try #require(table.subviews.firstIndex { $0 === cell })
        #expect(cellIndex < footerIndex)
        #expect(cell.textLabel?.text == "Stop 8")
        let pending = Set(stops.requested).subtracting(stops.cancelled)
        #expect(!pending.isEmpty)
        table.paused = true
        table.contentOffset = CGPoint(x: 0, y: 200)
        table.setNeedsLayout()
        table.layoutIfNeeded()
        #expect(table.visibleCells.isEmpty)
        #expect(!Set(stops.cancelled).isDisjoint(with: pending))
        table.paused = false
        table.setNeedsLayout()
        table.layoutIfNeeded()
        #expect(table.cellForRow(at: IndexPath(row: 5, section: 0))?.textLabel?.text == "Stop 5")
        #expect(table.footerView(forSection: 0) === stops.footer)
    }

    @Test func accessorySizesAndListBackgroundFollowTheReusedCellsCurrentSection() {
        useTestFonts()
        let cell = UICollectionViewListCell(frame: CGRect(x: 0, y: 0, width: 300, height: 72))
        let tag = UILabel()
        tag.text = "Platform 4"
        let custom = UICellAccessory.customView(configuration: .init(customView: tag, placement: .trailing(),
                                                                      maintainsFixedSize: false))
        let view = _UICellAccessoryView(accessory: custom)
        #expect(view.naturalSize.width > 0)
        tag.frame = CGRect(x: 0, y: 0, width: 72, height: 28)
        #expect(view.naturalSize == tag.frame.size)
        let label = _UICellAccessoryView(accessory: .label(text: "Zone A"))
        #expect(label.naturalSize.width > 0 && label.naturalSize.height > 0)
        cell.accessories = [.label(text: "Zone B")]
        let size = cell.sizeThatFits(CGSize(width: 300, height: 200))
        #expect(size.height > 0 && size.width == 300)
        #expect(cell.backgroundConfiguration == nil)
        let configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        let section = _ListSectionStyle(configuration: configuration, style: UITheme.material.controls.list)
        cell._listInfo = section.info(role: .cell, first: true, last: true, indexPath: IndexPath(item: 0, section: 0))
        #expect(cell.defaultBackgroundConfiguration()._style == .listGroupedCell)
        #expect(cell.backgroundConfiguration?._style == .listGroupedCell)
        #expect(cell.backgroundConfiguration?.backgroundColor?.resolvedColor(with: cell.traitCollection)
                == UIColor.secondarySystemGroupedBackground.resolvedColor(with: cell.traitCollection))
        cell.automaticallyUpdatesBackgroundConfiguration = false
        cell.isHighlighted = true
        #expect(cell.configurationState.isHighlighted)
        cell.isHighlighted = false
        var background = UIBackgroundConfiguration.clear()
        background.backgroundColor = nil
        background.backgroundColor = .blue
        cell.backgroundConfiguration = background
        cell._listInfo = nil
        #expect(cell.backgroundConfiguration == background)
        #expect(cell.backgroundConfiguration?.backgroundColor == UIColor.blue)
    }
}

extension SharedStateTests.TextEditingRenderingPathTests {
    private final class DeferredLayout: UICollectionViewCompositionalLayout {
        var pending = true
        override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
            pending ? nil : super.layoutAttributesForElements(in: rect)
        }
    }

    @MainActor private final class NoRows: NSObject, UICollectionViewDataSource {
        var sections = 2
        func numberOfSections(in collectionView: UICollectionView) -> Int { sections }
        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 0 }
        func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            Issue.record("An empty section requested a cell")
            return UICollectionViewCell(frame: .zero)
        }
    }

    @Test func deferredMeasurementsSurviveOnlyForUnchangedSections() {
        useTestFonts()
        let layout = DeferredLayout(sectionProvider: { _, _ in nil })
        let frame = CGRect(x: 0, y: 0, width: 300, height: 320)
        let collection = UICollectionView(frame: frame, collectionViewLayout: layout)
        let source = NoRows()
        collection.dataSource = source
        collection.reloadData()
        collection.layoutIfNeeded()
        let first = IndexPath(item: 0, section: 0)
        let second = IndexPath(item: 0, section: 1)
        let measured = CGSize(width: 300, height: 48)
        layout._unmeasuredItems[first] = (measured, false, true)
        #expect(!collection._measureCompositionalItems(layout))
        #expect(layout._unmeasuredItems[first]?.size == measured)
        layout.pending = false
        layout._unmeasuredItems.removeAll()
        let kind = UICollectionView.elementKindSectionHeader
        collection._supplementarySizes[.init(kind: kind, indexPath: first)] = measured
        collection._supplementarySizes[.init(kind: kind, indexPath: second)] = measured
        collection.reloadSections(IndexSet(integer: 1))
        #expect(collection._measuredSupplementarySize(kind: kind, at: first) == measured)
        #expect(collection._measuredSupplementarySize(kind: kind, at: second) == nil)
        source.sections = 1
        collection.deleteSections(IndexSet(integer: 0))
        #expect(collection._measuredSupplementarySize(kind: kind, at: first) == nil)
        #expect(collection.numberOfSections == 1)
        let strip = _UICollectionViewOrthogonalScrollView(collectionView: collection, section: 0)
        collection.setCollectionViewLayout(UICollectionViewFlowLayout(), animated: false)
        strip.scrollViewWillBeginDragging(strip)
        var target = CGPoint(x: 18, y: 30)
        strip.scrollViewWillEndDragging(strip, withVelocity: .zero, targetContentOffset: &target)
        #expect(target == CGPoint(x: 18, y: 30))
    }

    @Test func removingAGuideThroughUnconstrainedAncestorsKeepsIndependentSizesActive() {
        let outside = UIView(frame: CGRect(x: 0, y: 0, width: 460, height: 500))
        let intermediate = UIView(frame: outside.bounds)
        let owner = UIView(frame: intermediate.bounds)
        outside.addSubview(intermediate)
        intermediate.addSubview(owner)
        let guide = UILayoutGuide()
        owner.addLayoutGuide(guide)
        let width = guide.widthAnchor.constraint(equalToConstant: 180)
        let pin = guide.leadingAnchor.constraint(equalTo: outside.leadingAnchor, constant: 24)
        let height = owner.heightAnchor.constraint(equalToConstant: 500)
        NSLayoutConstraint.activate([width, pin, height])
        #expect(width.isActive && pin.isActive && height.isActive)
        owner.removeLayoutGuide(guide)
        #expect(guide.owningView == nil)
        #expect(!width.isActive && !pin.isActive)
        #expect(height.isActive)
        owner.removeFromSuperview()
        #expect(height.isActive)
        height.isActive = false
    }

    @Test func tabColumnAndCursorDefaultsUseTheCurrentLocaleAndDocumentEnd() {
        useTestFonts()
        let stops = NSTextTab.columnTerminators(for: nil)
        let separator = Locale.current.decimalSeparator ?? "."
        #expect(stops == CharacterSet(charactersIn: separator))
        let german = NSTextTab.columnTerminators(for: Locale(identifier: "de_DE"))
        #expect(german == CharacterSet(charactersIn: ","))
        let field = UnselectedInput()
        field.text = "A🚋Z"
        #expect(field._icSelection == NSRange(location: 4, length: 0))
    }

    private final class UnselectedInput: UITextField {
        override var selectedTextRange: UITextRange? {
            get { nil }
            set {}
        }
    }
}
