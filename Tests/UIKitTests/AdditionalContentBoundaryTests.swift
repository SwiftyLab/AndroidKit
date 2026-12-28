import CoreText
import Foundation
import Symbols
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct AdditionalContentBoundaryTests {
        @Test func memoryBackedFacesSortByNameWithoutFamilyMetadata() throws {
            useTestFonts()
            var descriptors = [CTFontDescriptor]()
            var names = Set<String>()
            for source in _Fonts.collection.sources.prefix(12) {
                let data = try Data(contentsOf: URL(fileURLWithPath: source.path))
                guard let face = CTFontManagerCreateFontDescriptorFromData(data as NSData),
                      let name = CTFontDescriptorCopyAttribute(face, kCTFontNameAttribute) as? String,
                      names.insert(name).inserted else { continue }
                descriptors.append(face)
                if names.count == 2 { break }
            }
            try #require(descriptors.count == 2)
            let query = CTFontCollectionCreateWithFontDescriptors(descriptors, nil)
            let matches = try #require(CTFontCollectionCreateMatchingFontDescriptorsSortedWithCallback(
                query, nil, nil) as? [CTFontDescriptor])
            let sorted = matches.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String }
            #expect(sorted == names.sorted())
        }

        @Test func movingTheTextOutOfATableLeavesItsBorderInTheOriginalContainer() {
            useTestFonts()
            let table = NSTextTable()
            table.numberOfColumns = 1
            let cell = NSTextTableBlock(table: table, startingRow: 0, rowSpan: 1, startingColumn: 0, columnSpan: 1)
            cell.setWidth(2, type: .absolute, for: .border)
            let style = NSMutableParagraphStyle()
            style.textBlocks = [cell]
            let text = NSTextStorage(string: "A", attributes: [.font: UIFont.systemFont(ofSize: 16), .paragraphStyle: style])
            let manager = NSLayoutManager()
            let original = NSTextContainer(size: CGSize(width: 200, height: 0))
            let destination = NSTextContainer(size: CGSize(width: 200, height: 0))
            manager.addTextContainer(original)
            manager.addTextContainer(destination)
            text.addLayoutManager(manager)
            let initial = manager.usedRect(for: original)
            manager.setTextContainer(destination, forGlyphRange: NSRange(location: 0, length: text.length))
            #expect(manager.textContainer(forGlyphAt: 0, effectiveRange: nil) === destination)
            let border = manager.usedRect(for: original)
            #expect(!border.isEmpty && initial.contains(border))
            #expect(!manager.usedRect(for: destination).isEmpty)
        }

        private final class PendingGlyphManager: NSLayoutManager {
            override var numberOfGlyphs: Int { 1 }
        }

        @Test func pendingGlyphUsesAnEmptyRecordBeforeStorageIsInstalled() {
            let manager = PendingGlyphManager()
            var glyph: CGGlyph = 12
            var property: NSLayoutManager.GlyphProperty = .null
            var character = -1
            let count = manager.getGlyphs(in: NSRange(location: 0, length: 2), glyphs: &glyph,
                                          properties: &property, characterIndexes: &character, bidiLevels: nil)
            #expect(count == 1 && character == 0)
            #expect(glyph == 0 && property.isEmpty)
        }

        private final class ImageProbe: NSTextAttachment {
            var requests = [Int]()
            override func image(forBounds imageBounds: CGRect, textContainer: NSTextContainer?,
                                characterIndex charIndex: Int) -> UIImage? {
                requests.append(charIndex)
                return nil
            }
        }

        @Test func aClippedParagraphDefersRequestsForItsInlineImage() {
            useTestFonts()
            let probe = ImageProbe()
            probe.bounds = CGRect(x: 0, y: 0, width: 14, height: 10)
            let text = NSMutableAttributedString(string: "Summary\nDetails\n", attributes: [.font: UIFont.systemFont(ofSize: 15)])
            let index = text.length
            text.append(NSAttributedString(attachment: probe))
            let canvas = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 120))
            _ = canvas.image { _ in text.draw(in: CGRect(x: 0, y: 0, width: 200, height: 8)) }
            #expect(probe.requests.isEmpty)
            _ = canvas.image { _ in text.draw(in: CGRect(x: 0, y: 0, width: 200, height: 120)) }
            #expect(probe.requests == [index])
        }

        private final class PlaceholderContent: NSTextContentManager {
            let placeholder = NSTextParagraph(attributedString: NSAttributedString(string: "Pending"))
            override func enumerateTextElements(from textLocation: (any NSTextLocation)?,
                                                options: NSTextContentManager.EnumerationOptions,
                                                using block: (NSTextElement) -> Bool) -> (any NSTextLocation)? {
                _ = block(placeholder)
                return documentRange.endLocation
            }
        }

        @Test func placeholderWithoutARangeIsAnchoredToTheDocumentStart() throws {
            let source = PlaceholderContent()
            let manager = NSTextLayoutManager()
            source.addTextLayoutManager(manager)
            manager._prepare()
            let fragment = try #require(manager._fragments.first)
            #expect(source.placeholder.elementRange == nil)
            #expect(fragment.textElement === source.placeholder)
            #expect(fragment.rangeInElement.isEmpty)
            #expect(fragment.rangeInElement.location.compare(source.documentRange.location) == .orderedSame)
        }

        @Test func backwardDeletionFromAMidScalarCaretStaysInsideTheDocument() throws {
            useTestFonts()
            let source = NSTextContentStorage()
            source.attributedString = NSAttributedString(string: "🐟 river")
            let manager = NSTextLayoutManager()
            source.addTextLayoutManager(manager)
            let start = source.documentRange.location
            let inside = try #require(source.location(start, offsetBy: 1))
            let ranges = manager.textSelectionNavigation.deletionRanges(
                for: NSTextSelection(inside, affinity: .downstream), direction: .backward,
                destination: .character, allowsDecomposition: true)
            let result = try #require(ranges.first)
            #expect(result.location.compare(start) == .orderedSame)
            #expect(result.endLocation.compare(inside) == .orderedSame)
        }

        private final class OverscrollViewport: NSObject, NSTextViewportLayoutControllerDelegate {
            var configured = [NSTextLayoutFragment]()
            func viewportBounds(for controller: NSTextViewportLayoutController) -> CGRect {
                CGRect(x: 0, y: 1000, width: 200, height: 80)
            }
            func textViewportLayoutController(_ controller: NSTextViewportLayoutController,
                                              configureRenderingSurfaceFor fragment: NSTextLayoutFragment) {
                configured.append(fragment)
            }
        }

        @Test func scrollingPastTheDocumentEndProvidesAFinalAnchorFragment() throws {
            useTestFonts()
            let source = NSTextContentStorage()
            source.attributedString = NSAttributedString(string: "Intro\nFinal")
            let manager = NSTextLayoutManager()
            manager.textContainer = NSTextContainer(size: CGSize(width: 200, height: 0))
            source.addTextLayoutManager(manager)
            let delegate = OverscrollViewport()
            let viewport = manager.textViewportLayoutController
            viewport.delegate = delegate
            viewport.layoutViewport()
            let range = try #require(viewport.viewportRange)
            #expect(delegate.configured.count == 1)
            #expect(source.offset(from: source.documentRange.location, to: range.location) == 6)
            #expect(range.endLocation.compare(source.documentRange.endLocation) == .orderedSame)
        }

        private final class FixedFace: UIFontDescriptor, @unchecked Sendable {
            override func withSymbolicTraits(_ symbolicTraits: UIFontDescriptor.SymbolicTraits) -> UIFontDescriptor? { nil }
        }

        private final class PickerFont: UIFont, @unchecked Sendable {
            override var fontDescriptor: UIFontDescriptor { FixedFace(fontAttributes: [:]) }
        }

        @Test func aFixedFaceRejectsTraitsButKeepsTheSelectionPointSize() throws {
            useTestFonts()
            let view = UITextView()
            let initial = UIFont.boldSystemFont(ofSize: 21)
            view.attributedText = NSAttributedString(string: "Title", attributes: [.font: initial])
            view.selectedRange = NSRange(location: 0, length: 5)
            let picked = PickerFont(descriptor: initial.fontDescriptor, size: 12)
            _TextFormatting.apply(.font(picked), to: view, styles: [])
            let result = try #require(view.attributedText.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
            #expect(result.pointSize == 21)
            #expect(!result.fontDescriptor.symbolicTraits.contains(.traitBold))
        }

        @Test func emptyListEntryKeepsItsOwnLineAndHangingWhitespace() {
            useTestFonts()
            let style = NSMutableParagraphStyle()
            style.textLists = [NSTextList(markerFormat: .decimal, options: 0)]
            let text = NSTextStorage(string: "\nW     W", attributes: [
                .paragraphStyle: style, .font: UIFont.systemFont(ofSize: 16)
            ])
            let manager = NSLayoutManager()
            let container = NSTextContainer(size: CGSize(width: 32, height: 0))
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            text.addLayoutManager(manager)
            manager.ensureLayout(for: container)
            let empty = manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil)
            let first = manager.lineFragmentRect(forGlyphAt: 1, effectiveRange: nil)
            let last = manager.lineFragmentRect(forGlyphAt: text.length - 1, effectiveRange: nil)
            #expect(empty.height > 0 && first.minY > empty.minY)
            #expect(last.minY > first.minY)
            #expect(manager.glyphRange(for: container).length == text.length)
        }

        private func withWindow(_ root: UIViewController, _ body: (UIWindow) throws -> Void) rethrows {
            useTestFonts()
            let app = UIApplication._shared
            let animations = UIView.areAnimationsEnabled
            UIApplication._shared = UIApplication()
            UIView.setAnimationsEnabled(false)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
            window.rootViewController = root
            window.makeKeyAndVisible()
            _TraitChanges.updateAll(fallback: nil)
            window.layoutIfNeeded()
            defer {
                root.dismiss(animated: false)
                window.isHidden = true
                window.rootViewController = nil
                UIApplication._shared = app
                UIView.setAnimationsEnabled(animations)
            }
            try body(window)
        }

        private final class CopyTarget: UIView {
            override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { action == "copy:" }
        }

        @Test func editMenuFallsBackToTheTargetEvenWithoutKeyboardFocus() throws {
            try withWindow(UIViewController()) { window in
                let target = CopyTarget(frame: CGRect(x: 40, y: 200, width: 130, height: 50))
                window.addSubview(target)
                let menu = UIMenuController.shared
                defer { menu.setMenuVisible(false, animated: false) }
                try #require(UIResponder._firstResponder == nil)
                menu.showMenu(from: target, rect: target.bounds)
                #expect(menu.isMenuVisible && !menu.menuFrame.isEmpty)
                #expect(!target.isFirstResponder)
                menu.setMenuVisible(false, animated: false)
                #expect(menu.menuFrame == .zero)
            }
        }

        private func actionButton(in view: UIView) -> _AlertActionButton? {
            if let button = view as? _AlertActionButton { return button }
            for child in view.subviews {
                if let button = actionButton(in: child) { return button }
            }
            return nil
        }

        @Test func compactDialogUsesSharedTypographyAndTheDisabledLabelColor() throws {
            let original = UITheme.current
            var theme = UITheme.material
            theme.controls.button.palette = nil
            theme.controls.button.medium.title = nil
            UITheme.current = theme
            defer { UITheme.current = original }
            let root = UIViewController()
            try withWindow(root) { window in
                let alert = UIAlertController(title: "Waiting", message: nil, preferredStyle: .alert)
                root.present(alert, animated: false)
                window.layoutIfNeeded()
                let content = try #require(alert._alertView)
                #expect(content.sizeThatFits(CGSize(width: 20, height: 300)).width == 20)
                let action = UIAlertAction(title: "Continue", style: .default)
                action.isEnabled = false
                alert.addAction(action)
                window.layoutIfNeeded()
                let button = try #require(actionButton(in: content))
                let traits = button.traitCollection
                #expect(button.label.textColor.resolvedColor(with: traits) == UIColor.tertiaryLabel.resolvedColor(with: traits))
                #expect(button.label.font.pointSize == theme.controls.button.title._scaledFont.pointSize)
            }
        }

        @Test func aCancelledInteractivePopRestoresTheTopPageAfterGeometryInvalidation() throws {
            let root = UIViewController(), page = UIViewController()
            let navigation = UINavigationController(rootViewController: root)
            navigation.pushViewController(page, animated: false)
            try withWindow(navigation) { window in
                let edge = try #require(navigation.interactivePopGestureRecognizer)
                try #require(navigation._canBeginInteractivePop)
                navigation.navigationBar._geometry = nil
                edge.state = .began
                #expect(navigation._transitioning)
                edge.state = .cancelled
                #expect(navigation.topViewController === page && page.view.window === window)
                #expect(navigation.viewControllers == [root, page])
            }
        }

        @Test func detachedBadgeMirrorsWithTheIconAfterItsTabBarHasGoneAway() {
            useTestFonts()
            let original = UITheme.current
            var theme = UITheme.material
            theme.controls.tabBar.badge.overlap = CGSize(width: 3, height: 4)
            UITheme.current = theme
            defer { UITheme.current = original }
            let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { _ in }
            let item = UITabBarItem(title: "Inbox", image: image, tag: 0)
            item.badgeValue = "2"
            var bar: UITabBar? = UITabBar()
            let button = _TabBarButton(item: item, bar: bar!)
            button.refresh(appearance: bar!.standardAppearance.stackedLayoutAppearance, style: .stacked)
            button.frame = CGRect(x: 0, y: 0, width: 100, height: 72)
            bar = nil
            button.semanticContentAttribute = .forceRightToLeft
            button.layoutSubviews()
            #expect(!button.badgeView.isHidden)
            #expect(button.badgeView.frame.maxX == button.imageView.frame.minX + 3)
            button.semanticContentAttribute = .forceLeftToRight
            button.layoutSubviews()
            #expect(button.badgeView.frame.minX == button.imageView.frame.maxX - 3)
        }
    }
}


extension SharedStateTests.AdditionalContentBoundaryTests {
    @Test func changingCalendarsWithoutAPreferredLocaleKeepsMonthAndDayLabelsInSync() throws {
        useTestFonts()
        let grid = _CalendarGridView(frame: CGRect(x: 0, y: 0, width: 350, height: 410))
        for identifier in [Calendar.Identifier.gregorian, .iso8601, .buddhist] {
            var calendar = Calendar(identifier: identifier)
            calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
            calendar.locale = nil
            grid.calendar = calendar
            grid.setMonth(year: identifier == .buddhist ? 2567 : 2024, month: 2, notify: false)
            grid.layoutIfNeeded()
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.locale = calendar.locale ?? .current
            formatter.timeZone = calendar.timeZone
            formatter.setLocalizedDateFormatFromTemplate("MMMMy")
            #expect(grid.titleControl.accessibilityLabel == formatter.string(from: grid.firstOfMonth))
            let entries = try #require(grid.daysView.accessibilityElements as? [UIAccessibilityElement])
            #expect(entries.count == 29)
            let day = DateFormatter()
            day.calendar = calendar
            day.locale = calendar.locale ?? .current
            day.timeZone = calendar.timeZone
            day.dateStyle = .full
            #expect(entries.first?.accessibilityLabel == day.string(from: grid.firstOfMonth))
            let leapDay = try #require(calendar.date(byAdding: .day, value: 28, to: grid.firstOfMonth))
            #expect(entries.last?.accessibilityLabel == day.string(from: leapDay))
        }
    }

    private final class RemovingItem: UITabBarItem {
        var onRefresh: (() -> Void)?
        override var isEnabled: Bool {
            get {
                let action = onRefresh
                onRefresh = nil
                action?()
                return super.isEnabled
            }
            set { super.isEnabled = newValue }
        }
    }

    @Test func clearingTheBarWhileRefreshingStopsTheDetachedButtonsResponding() throws {
        useTestFonts()
        let bar = UITabBar()
        let trigger = RemovingItem()
        bar.items = [trigger, UITabBarItem(title: "Removed", image: nil, tag: 1)]
        let stale = try #require(bar.items?.last?._button)
        try #require(stale.isEnabled)
        trigger.onRefresh = { [weak bar] in bar?.items = [] }
        bar.selectedImageTintColor = .blue
        #expect(bar.items?.isEmpty == true)
        #expect(stale.item == nil && stale.superview == nil)
        #expect(!stale.isEnabled)
        stale.sendActions(for: .touchUpInside)
        #expect(bar.selectedItem == nil)
    }

    @Test func removingBadgeTextWhileItsButtonIsVisibleLaysOutADot() throws {
        useTestFonts()
        let bar = UITabBar()
        let item = UITabBarItem(title: "Updates", image: nil, tag: 1)
        item.badgeValue = "102"
        bar.items = [item]
        let button = try #require(item._button)
        button.frame = CGRect(x: 0, y: 0, width: 110, height: 62)
        button.layoutSubviews()
        let width = button.badgeView.frame.width
        button.badgeLabel.text = nil
        button.layoutSubviews()
        #expect(!button.badgeView.isHidden)
        #expect(button.badgeView.frame.width < width)
        #expect(button.badgeView.frame.width == bar._style.badge.dotSize)
        #expect(button.badgeView.frame.height == button.badgeView.frame.width)
    }

    private final class CancellingEffect: NSObject, DiscreteSymbolEffect, @unchecked Sendable {
        weak var target: UIImageView?
        var configuration: SymbolEffectConfiguration {
            MainActor.assumeIsolated { target?.removeAllSymbolEffects(animated: false) }
            return BounceSymbolEffect.bounce.configuration
        }
    }

    @Test func cancellingAnEffectDuringConfigurationKeepsTheOriginalOpacity() {
        let view = UIImageView()
        view.alpha = 0.625
        let effect = CancellingEffect()
        effect.target = view
        var outcomes = [Bool]()
        view.addSymbolEffect(effect, animated: false) { outcomes.append($0.isFinished) }
        #expect(outcomes == [false])
        #expect(view.alpha == 0.625 && view.transform == .identity)
        view.removeAllSymbolEffects(animated: false)
        #expect(outcomes == [false])
    }

    private final class FormSheet: UIAlertController {
        let query = UITextField()
        override var textFields: [UITextField]? { [query] }
    }

    @Test func aListStyleSheetAccountsForAProvidedFieldWithoutDialogSpacing() throws {
        let original = UITheme.current
        UITheme.current = .material
        defer { UITheme.current = original }
        let root = UIViewController()
        try withWindow(root) { window in
            let sheet = FormSheet(title: "Filter", message: nil, preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: "Apply", style: .default))
            root.present(sheet, animated: false)
            window.layoutIfNeeded()
            let content = try #require(sheet._alertView)
            content.layoutIfNeeded()
            #expect(sheet.query.isDescendant(of: content))
            #expect(sheet.query.frame.width > 0 && sheet.query.frame.height == sheet.query.intrinsicContentSize.height)
        }
    }
}
