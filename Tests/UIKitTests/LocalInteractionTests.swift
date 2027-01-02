import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct LocalInteractionTests {
        private final class EditProvider: NSObject, UITextFieldDelegate, UITextViewDelegate {
            var requests: [NSRange] = []
            func textField(_ textField: UITextField, editMenuForCharactersIn range: NSRange,
                           suggestedActions: [UIMenuElement]) -> UIMenu? {
                requests.append(range)
                return UIMenu(title: "Field", children: suggestedActions)
            }
            func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                          suggestedActions: [UIMenuElement]) -> UIMenu? {
                requests.append(range)
                return UIMenu(title: "Notes", children: suggestedActions)
            }
        }

        @Test func singleRangeMenuDelegatesReceiveSuggestionsForBothKindsOfEditor() throws {
            useTestFonts()
            let provider = EditProvider()
            let field = UITextField(frame: CGRect(x: 0, y: 0, width: 240, height: 44))
            let notes = UITextView(frame: CGRect(x: 0, y: 60, width: 240, height: 100))
            field.delegate = provider
            notes.delegate = provider
            field.text = "Late arrival"
            notes.text = "Change platform"
            let action = UIAction(title: "Annotate") { _ in }
            let first = NSRange(location: 0, length: 4)
            let second = NSRange(location: 7, length: 8)
            let one = try #require(field._delegateEditMenu(for: first, suggestedActions: [action]))
            let two = try #require(notes._delegateEditMenu(for: second, suggestedActions: [action]))
            #expect(one.title == "Field" && two.title == "Notes")
            #expect(one.children.first?.title == "Annotate" && two.children.first?.title == "Annotate")
            #expect(provider.requests == [first, second])
        }

        @Test func secureCutAndResponderDeletionRespectTheSelectedRange() throws {
            useTestFonts()
            let saved = UIApplication._shared
            UIApplication._shared = nil
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 680))
            window.isHidden = false
            let field = UITextField(frame: CGRect(x: 20, y: 140, width: 300, height: 48))
            window.addSubview(field)
            defer {
                _ = field.resignFirstResponder()
                window.isHidden = true
                UIApplication._shared = saved
            }
            field.text = "123456"
            field.isSecureTextEntry = true
            window.layoutIfNeeded()
            try #require(field.becomeFirstResponder())
            let first = try #require(field.position(from: field.beginningOfDocument, offset: 2))
            field.selectedTextRange = field.textRange(from: first, to: field.endOfDocument)
            #expect(field._handleEditingKey(code: 52, modifiers: KeyCodes.ctrlOn))
            #expect(field.text == "123456" && field.canPerformAction(_StandardEditAction.delete, withSender: nil))
            #expect(UIApplication._sendAction(_StandardEditAction.delete, to: nil, from: nil))
            #expect(field.text == "12")
            #expect(!field.canPerformAction(_StandardEditAction.delete, withSender: nil))
            let caret = try #require(field.selectedTextRange)
            #expect(caret.isEmpty && field.firstRect(for: caret).height > 0)
        }

        private final class EndpointRange: UITextRange {
            private let lower: UITextPosition
            private let upper: UITextPosition
            init(_ start: UITextPosition, _ end: UITextPosition) {
                lower = start
                upper = end
                super.init()
            }
            override var start: UITextPosition { lower }
            override var end: UITextPosition { upper }
        }

        @Test func overlappingSelectionHandlesRemainReachableInAClippingStandaloneField() throws {
            useTestFonts()
            let field = UITextField(frame: CGRect(x: 0, y: 0, width: 210, height: 22))
            field.clipsToBounds = true
            field.font = .systemFont(ofSize: 14)
            field.text = "ii"
            field.traitOverrides.layoutDirection = .rightToLeft
            field.textAlignment = .natural
            field.layoutIfNeeded()
            let next = try #require(field.position(from: field.beginningOfDocument, offset: 1))
            let range = EndpointRange(field.beginningOfDocument, next)
            #expect(!range.isEmpty)
            field.selectedTextRange = range
            let selection = _TextSelectionUI.ui(for: field)
            defer { selection.tearDown() }
            selection.update()
            let end = selection.endHandle
            #expect(end.superview === field)
            let point = end.convert(CGPoint(x: end.bounds.midX, y: end.bounds.midY), to: field)
            #expect(selection.handleTouchView(at: point, in: field) != nil)
            field.background = .checkmark
            field.isEnabled = false
            field.layoutIfNeeded()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let drawing = UIGraphicsImageRenderer(size: field.bounds.size, format: format).image { _ in field.draw(field.bounds) }
            #expect(drawing.size == field.bounds.size)
            #expect(field.disabledBackground == nil && field.background != nil)
        }

        private final class NoTintControl: UIControl {
            override var tintColor: UIColor! {
                get { nil }
                set { super.tintColor = newValue }
            }
        }

        @Test func statelessButtonConfigurationWrapsTheClassicAttributedTitle() {
            useTestFonts()
            let old = UITheme.current
            UITheme.current = .material
            defer { UITheme.current = old }
            let button = UIButton(type: .system)
            button.automaticallyUpdatesConfiguration = false
            var configuration = UIButton.Configuration.filled()
            configuration.titleLineBreakMode = .byWordWrapping
            button.configuration = configuration
            #expect(!button._configurationWraps)
            button.setAttributedTitle(NSAttributedString(string: "Save the remaining changes"), for: .normal)
            #expect(button._configurationWraps)
            let small = button.sizeThatFits(CGSize(width: 88, height: 500))
            let large = button.sizeThatFits(CGSize(width: 360, height: 500))
            #expect(small.height >= large.height && large.height > 0)
            UITheme.current = .iOSCompatible
            button.configuration = .glass()
            button.sizeToFit()
            button.layoutIfNeeded()
            #expect(button.currentAttributedTitle?.string == "Save the remaining changes")
            let plain = NoTintControl()
            #expect(plain._effectiveTint == UIColor.tintColor)
        }
    }
}

extension SharedStateTests.LocalInteractionTests {
    @MainActor private final class SingleItemMenu: NSObject, UICollectionViewDelegate, UIContextMenuInteractionDelegate {
        var selected: [IndexPath] = []
        let preview = UIViewController()

        func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath,
                            point: CGPoint) -> UIContextMenuConfiguration? {
            selected.append(indexPath)
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
                UIMenu(children: [UIAction(title: "Details") { _ in }])
            }
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
            UIContextMenuConfiguration(identifier: nil, previewProvider: { self.preview }) { _ in
                UIMenu(children: [UIAction(title: "Open") { _ in }])
            }
        }
    }

    @Test func collectionFallsBackToTheSingleItemDelegateAndIgnoresGaps() throws {
        useTestFonts()
        let model = ListGridModel([1])
        let delegate = SingleItemMenu()
        let flow = UICollectionViewFlowLayout()
        flow.itemSize = CGSize(width: 220, height: 70)
        let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 300, height: 440), collectionViewLayout: flow)
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.dataSource = model
        grid.delegate = delegate
        grid.layoutIfNeeded()
        let first = IndexPath(item: 0, section: 0)
        let cell = try #require(grid.cellForItem(at: first))
        let menu = try #require(grid.interactions.compactMap { $0 as? UIContextMenuInteraction }.first)
        let handler = try #require(menu.delegate)
        let configuration = handler.contextMenuInteraction(menu, configurationForMenuAtLocation: cell.center)
        #expect(configuration != nil)
        #expect(handler.contextMenuInteraction(menu, configurationForMenuAtLocation: CGPoint(x: 10, y: 390)) == nil)
        #expect(delegate.selected == [first])
        withExtendedLifetime(model) {}
    }

    @Test func previewWithNoHeightUsesTheWindowProportions() throws {
        useTestFonts()
        let provider = SingleItemMenu()
        provider.preview.preferredContentSize = CGSize(width: 100, height: 0)
        let interaction = UIContextMenuInteraction(delegate: provider)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 700))
        window.isHidden = false
        defer {
            _MenuPresentation.dismissAll(in: window, animated: false)
            window.isHidden = true
        }
        let surface = UIView(frame: CGRect(x: 20, y: 40, width: 300, height: 120))
        window.addSubview(surface)
        surface.addInteraction(interaction)
        try #require(interaction._presentWithoutTouch(asControlMenu: false))
        let presentation = try #require(_MenuPresentation.active.last)
        presentation.layoutMenu()
        #expect(provider.preview.view.bounds.width > 100 && provider.preview.view.bounds.height > 0)
        #expect(!interaction._presentWithoutTouch(asControlMenu: false))
    }

    @Test func menuWithoutActionsCanStillMeasureItsSectionHeading() {
        useTestFonts()
        let savedTheme = UITheme.current
        UITheme.current = .material
        defer { UITheme.current = savedTheme }
        let heading = UIMenu(title: "Nearby stops", options: .displayInline, children: [])
        let panel = _MenuPanelView(menu: UIMenu(children: [heading]))
        let width = panel.fit(in: 250)
        #expect(width > 0 && width <= 250)
        #expect(panel.contentHeight > 0)
        let noKey = UIKeyCommand()
        #expect(_ShortcutsOverlay.shortcutText(noKey).isEmpty)
        let command = UIKeyCommand(input: "b", modifierFlags: [.shift], action: "book:")
        #expect(_ShortcutsOverlay.shortcutText(command).hasSuffix("B"))
    }

    private final class ReadOnlyParagraph: UITextView {
        override func closestPosition(to point: CGPoint) -> UITextPosition? { nil }
    }

    @Test func multilineDragWithoutHitTestingKeepsTheOriginalSelection() throws {
        useTestFonts()
        let text = ReadOnlyParagraph(frame: CGRect(x: 0, y: 0, width: 260, height: 170))
        text.text = "First line\nNext stop"
        text.isEditable = false
        text.selectedRange = NSRange(location: 0, length: text.textStorage.length)
        text.layoutIfNeeded()
        let selection = try #require(text.selectedTextRange)
        try #require(text.selectionRects(for: selection).count >= 2)
        let source = _TextDragSource(view: text)
        let preview = try #require(source.defaultPreview())
        #expect(preview.target.container === text)
        #expect(preview.view.bounds.width > 0 && preview.view.bounds.height > 0)
        #expect(text.text(in: selection) == text.text)
    }

    @Test func aRetainedDragDelegateRejectsGesturesAfterItsViewIsRemoved() throws {
        func bind() throws -> (_DragGestureDelegate, UIGestureRecognizer) {
            let input = UITextView()
            let drag = try #require(input.textDragInteraction)
            let delegate = try #require(drag._lift.delegate as? _DragGestureDelegate)
            input.removeInteraction(drag)
            return (delegate, drag._lift)
        }
        let (delegate, gesture) = try bind()
        #expect(!delegate.gestureRecognizerShouldBegin(gesture))
    }
}

extension SharedStateTests.LocalInteractionTests {
    @Test func anActionFromAReplacedSwipeConfigurationFallsBackToTheCurrentTray() throws {
        useTestFonts()
        let model = EditableTableModel(["Upcoming", "Past"])
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 360), style: .plain)
        table.rowHeight = 48
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.dataSource = model
        table.delegate = model
        table.layoutIfNeeded()
        let path = IndexPath(row: 0, section: 0)
        let cell = try #require(table.cellForRow(at: path))
        let resting = cell.frame
        let swipe = table._swipeController
        defer { swipe.close(animated: false) }
        var sourceIsTray = false
        let delayed = UIContextualAction(style: .normal, title: "Later") { _, source, finish in
            sourceIsTray = source is _UISwipeActionsView
            finish(false)
        }
        UIView.performWithoutAnimation { swipe.reveal(at: path, leading: false) }
        try #require(swipe.isOpen)
        #expect(swipe.displacement(for: cell) < 0)
        UIView.performWithoutAnimation { swipe._perform(delayed) }
        #expect(sourceIsTray && !swipe.isOpen)
        #expect(abs(cell.frame.minX - resting.minX) < 1 && model.items.count == 2)
        withExtendedLifetime(model) {}
    }

    @Test func cellWithoutTextReservesTheIconColumnAndFitsItsDetailControl() throws {
        useTestFonts()
        let previous = UITheme.current
        defer { UITheme.current = previous }
        UITheme.current = .material
        let cell = UITableViewCell(style: .default, reuseIdentifier: "Icon")
        cell._showsSeparator = true
        cell.frame = CGRect(x: 0, y: 0, width: 340, height: 64)
        let image = try #require(cell.imageView)
        image.image = .checkmark
        cell.accessoryType = .detailButton
        cell.setNeedsLayout()
        cell.layoutIfNeeded()
        #expect(image.frame.width > 0 && cell.contentView.frame.width < cell.bounds.width)
        #expect(!cell._separatorView.isHidden && cell._separatorView.frame.minX >= image.frame.maxX)
        let glyph = try #require(cell.subviews.compactMap { $0 as? _UITableViewCellAccessoryGlyph }.first)
        #expect(glyph.type == .detailButton && !glyph.bounds.isEmpty)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let render = UIGraphicsImageRenderer(size: cell.bounds.size, format: format).image { _ in
            cell.drawHierarchy(in: cell.bounds, afterScreenUpdates: true)
        }
        #expect(render.size == cell.bounds.size)
        cell._isReordering = true
        #expect(!cell.isSelected && !cell.isHighlighted)
        #expect(cell.selectedBackgroundView?.superview === cell)
        cell._isReordering = false
        #expect(!cell.isSelected)
    }

    private final class FocusSegments: UISegmentedControl {
        override var canBecomeFocused: Bool { true }
    }

    @Test func materialSegmentsRemainSelectableWithAnInvalidForegroundAttribute() throws {
        useTestFonts()
        let saved = UITheme.current
        UITheme.current = .material
        _FocusEngine.reset()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 700))
        window.isHidden = false
        defer {
            window.isHidden = true
            UITheme.current = saved
            _FocusEngine.reset()
        }
        let segments = FocusSegments(items: ["Depart", "Arrive"])
        segments.frame = CGRect(x: 25, y: 120, width: 320, height: 50)
        window.addSubview(segments)
        segments.selectedSegmentIndex = 0
        window.layoutIfNeeded()
        _ = _FocusEngine.update(to: segments, heading: .next)
        segments.setTitleTextAttributes([.foregroundColor: NSNull()], for: .normal)
        segments.selectedSegmentIndex = 1
        segments.layoutIfNeeded()
        #expect(segments.selectedSegmentIndex == 1 && segments.titleForSegment(at: 1) == "Arrive")
        #expect(segments._buttons.count == 2)
    }

    @Test func fontDescriptorTraitMatchingRejectsTheOtherSlantAtTheSameWeight() {
        useTestFonts()
        let normal = UIFont.systemFont(ofSize: 15).fontDescriptor
        let matches = normal.matchingFontDescriptors(withMandatoryKeys: [.traits])
        #expect(matches.allSatisfy { $0.symbolicTraits.contains(.traitItalic) == normal.symbolicTraits.contains(.traitItalic) })
        #expect(matches.allSatisfy { $0.pointSize == 15 })
    }
}

extension SharedStateTests.LocalInteractionTests {
    @Test func toolbarIgnoresAnItemChangeWhileItsLastButtonIsFadingOut() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 700))
        window.isHidden = false
        defer { window.isHidden = true }
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 30, width: 390, height: 50))
        window.addSubview(toolbar)
        let fading = UIBarButtonItem(title: "Previous", style: .plain, target: nil, action: nil)
        toolbar.items = [fading]
        window.layoutIfNeeded()
        toolbar.setItems(nil, animated: true)
        fading.title = "Expired"
        #expect(toolbar.items == nil)
        let new = UIBarButtonItem(title: "Today", style: .plain, target: nil, action: nil)
        toolbar.items = [new]
        toolbar.layoutIfNeeded()
        #expect(toolbar.items?.first === new && new._host === toolbar)
    }

    private final class ExternallyTitledButton: UIButton {
        let caption = UILabel()
        override var titleLabel: UILabel? { caption }
    }

    @Test func customLabelSuppliesTheTitleSizeWhenThereIsNoInternalLabel() {
        useTestFonts()
        let button = ExternallyTitledButton(frame: CGRect(x: 0, y: 0, width: 250, height: 54))
        button.setTitle("Details", for: .normal)
        button.layoutIfNeeded()
        #expect(button.caption.text == "Details")
        #expect(button.titleRect(forContentRect: button.bounds).width > 0)
        #expect(button.intrinsicContentSize.height >= button.caption.intrinsicContentSize.height)
    }
}

extension SharedStateTests.LocalInteractionTests {
    @Test func animatingBarsStillShieldTheContentBehindTheirControls() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 380, height: 700))
        window.isHidden = false
        defer { window.isHidden = true }
        let page = UIButton(frame: window.bounds)
        window.addSubview(page)
        let bars: [UIView] = [UINavigationBar(frame: CGRect(x: 0, y: 30, width: 350, height: 60)),
                              UIToolbar(frame: CGRect(x: 0, y: 550, width: 350, height: 55))]
        for bar in bars {
            window.addSubview(bar)
            window.layoutIfNeeded()
            UIView.animate(withDuration: 1) { bar.center.x += 10 }
            let point = CGPoint(x: 80, y: 24)
            #expect(bar.hitTest(point, with: nil) === bar)
            #expect(window.hitTest(bar.convert(point, to: window), with: nil) === bar)
            bar.layer.removeAllAnimations()
            bar.isHidden = true
            #expect(window.hitTest(bar.convert(point, to: window), with: nil) === page)
        }
    }

    @Test func aTextDragCannotMoveOnceTheOriginalEditorHasGoneAway() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 550))
        window.isHidden = false
        defer { window.isHidden = true }
        func originalSource() throws -> (_TextDragSource, UIDragInteraction) {
            let input = UITextView(frame: window.bounds)
            window.addSubview(input)
            let interaction = try #require(input.textDragInteraction)
            let source = try #require(interaction.delegate as? _TextDragSource)
            input.removeInteraction(interaction)
            input.removeFromSuperview()
            return (source, interaction)
        }
        let (source, interaction) = try originalSource()
        let session = _DragSession(interaction: interaction, window: window, location: .zero)
        #expect(!source.dragInteraction(interaction, sessionAllowsMoveOperation: session))
        #expect(source.defaultPreview() == nil)
        session.markEnded()
    }
}

extension SharedStateTests.LocalInteractionTests {
    private final class UntintedImage: UIImageView {
        var applied: UIColor?
        override var tintColor: UIColor! {
            get { applied }
            set { applied = newValue }
        }
    }

    private final class UncoloredTitle: UILabel {
        var applied: UIColor?
        override var textColor: UIColor! {
            get { applied }
            set { applied = newValue }
        }
    }

    private final class ThemeableButton: UIButton {
        let icon = UntintedImage()
        let caption = UncoloredTitle()
        override var imageView: UIImageView? { icon }
        override var titleLabel: UILabel? { caption }
    }

    @Test func initiallyColorlessTitleAndIconAdoptButtonColors() {
        useTestFonts()
        let button = ThemeableButton(frame: CGRect(x: 0, y: 0, width: 200, height: 48))
        button.tintColor = .systemBlue
        let red = UIColor.systemRed
        button.setTitleColor(red, for: .normal)
        button.setTitle("Confirmed", for: .normal)
        button.setImage(UIImage.checkmark.withRenderingMode(.alwaysOriginal), for: .normal)
        button.layoutIfNeeded()
        #expect(button.caption.text == "Confirmed")
        #expect(button.caption.applied === red)
        #expect(button.icon.image != nil && button.icon.applied != nil)
        #expect(button.icon.superview === button && button.caption.superview === button)
    }

    private final class UntintedField: UITextField {
        var suppressTint = false
        override var tintColor: UIColor! {
            get { suppressTint ? nil : super.tintColor }
            set { super.tintColor = newValue }
        }
    }

    @Test func fittingAnUnstyledRunRetainsTheOriginalFontAndAccessibleSelectionHandles() throws {
        useTestFonts()
        let field = UntintedField(frame: CGRect(x: 0, y: 0, width: 96, height: 42))
        field.font = .systemFont(ofSize: 24)
        field.attributedText = NSAttributedString(string: "Express service")
        field.layoutIfNeeded()
        let natural = field._editor.block.size.width
        field.adjustsFontSizeToFitWidth = true
        field.minimumFontSize = 9
        field.layoutIfNeeded()
        #expect(field._editor.block.size.width < natural)
        #expect(field.font?.pointSize == 24 && field.attributedText?.string == "Express service")
        field.suppressTint = true
        let second = try #require(field.position(from: field.beginningOfDocument, offset: 2))
        field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: second)
        let selection = _TextSelectionUI.ui(for: field)
        defer { selection.tearDown() }
        selection.update()
        #expect(selection.startHandle.color == UIColor.tintColor)
        #expect(selection.endHandle.color == UIColor.tintColor)
        #expect(selection.startHandle.superview === field)
    }

    @Test func wrappingRootAndDecorativeSiblingHaveIndependentLayoutConstraints() {
        useTestFonts()
        let label = UILabel()
        label.numberOfLines = 0
        label.text = "Trains to the coast will stop at the next station."
        func fit(_ width: CGFloat) -> CGSize {
            label.systemLayoutSizeFitting(CGSize(width: width, height: 0),
                withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        }
        #expect(fit(100).height > fit(400).height)
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        root.addSubview(UIView())
        root.addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        let width = label.widthAnchor.constraint(equalToConstant: 140)
        NSLayoutConstraint.activate([width, label.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                                     label.topAnchor.constraint(equalTo: root.topAnchor)])
        root.layoutIfNeeded()
        root._alFrameDidChange()
        #expect(label.constraintsAffectingLayout(for: .horizontal).contains { $0 === width })
        #expect(!label.constraintsAffectingLayout(for: .vertical).contains { $0 === width })
        #expect(label.bounds.width == 140)
    }
}

extension SharedStateTests.LocalInteractionTests {
    @Test func updatesAfterTheLastDataSourceReferenceIsReleasedDiscardOldCells() {
        useTestFonts()
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 300, height: 320), style: .plain)
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        func load() {
            let source = EditableTableModel(["Arrived", "Departed"])
            table.dataSource = source
            table.layoutIfNeeded()
            #expect(table.numberOfSections == 1 && table.numberOfRows(inSection: 0) == 2)
            withExtendedLifetime(source) {}
        }
        load()
        #expect(table.dataSource == nil)
        UIView.performWithoutAnimation {
            table.beginUpdates()
            table.deleteSections(IndexSet(integer: 0), with: .none)
            table.endUpdates()
            table.layoutIfNeeded()
        }
        #expect(table.numberOfSections == 0 && table.visibleCells.isEmpty)
    }
}

extension SharedStateTests.LocalInteractionTests {
    private final class DropShelf: NSObject, UITableViewDataSource, UICollectionViewDataSource,
        UITableViewDropDelegate, UICollectionViewDropDelegate, UICollectionViewDragDelegate {
        var titles = ["Bay", "Port", "Quay"]
        var destination: IndexPath?
        var pending: (any UICollectionViewDropPlaceholderContext)?
        let mode: String
        let first = IndexPath(item: 0, section: 0)
        let slot = CGRect(x: 4, y: 8, width: 40, height: 20)

        init(_ mode: String) { self.mode = mode }

        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { titles.count }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.textLabel?.text = titles[indexPath.row]
            return cell
        }
        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { titles.count }
        func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "tile", for: indexPath)
            cell.accessibilityLabel = titles[indexPath.item]
            return cell
        }
        func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: any UIDragSession,
                            at indexPath: IndexPath) -> [UIDragItem] {
            [UIDragItem(itemProvider: NSItemProvider(object: titles[indexPath.item] as NSString))]
        }
        func collectionView(_ collectionView: UICollectionView, canMoveItemAt indexPath: IndexPath) -> Bool { true }
        func collectionView(_ collectionView: UICollectionView, moveItemAt source: IndexPath, to target: IndexPath) {
            let title = titles.remove(at: source.item)
            titles.insert(title, at: target.item)
        }
        func tableView(_ tableView: UITableView, dropSessionDidUpdate session: any UIDropSession,
                       withDestinationIndexPath destinationIndexPath: IndexPath?) -> UITableViewDropProposal {
            UITableViewDropProposal(operation: .copy, intent: .insertIntoDestinationIndexPath)
        }
        func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: any UIDropSession,
                            withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
            if mode == "move" { return UICollectionViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath) }
            return UICollectionViewDropProposal(operation: .copy, intent: .insertIntoDestinationIndexPath)
        }
        func tableView(_ tableView: UITableView, performDropWith coordinator: any UITableViewDropCoordinator) {
            destination = coordinator.destinationIndexPath
            if let item = coordinator.items.first {
                _ = coordinator.drop(item.dragItem, intoRowAt: first, rect: slot)
            }
        }
        func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: any UICollectionViewDropCoordinator) {
            destination = coordinator.destinationIndexPath
            guard let item = coordinator.items.first else { return }
            if mode == "pending" {
                let placeholder = UICollectionViewDropPlaceholder(insertionIndexPath: first, reuseIdentifier: "tile")
                placeholder.cellUpdateHandler = { $0.accessibilityLabel = "Loading" }
                pending = coordinator.drop(item.dragItem, to: placeholder)
            } else {
                _ = coordinator.drop(item.dragItem, intoItemAt: first, rect: slot)
            }
        }
    }

    @Test(arguments: ["row", "tile", "pending", "move"])
    func draggingIntoEmptySpaceRetargetsThePreviewOrReordersTheLastSlot(mode: String) throws {
        useTestFonts()
        let model = DropShelf(mode)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 360))
        let table = UITableView(frame: window.bounds, style: .plain)
        let flow = UICollectionViewFlowLayout()
        flow.itemSize = CGSize(width: 88, height: 54)
        let grid = UICollectionView(frame: window.bounds, collectionViewLayout: flow)
        let list: UIView = mode == "row" ? table : grid
        let state: _ListDragDropState
        if mode == "row" {
            table.rowHeight = 54
            table.dataSource = model
            table.dropDelegate = model
            table.dragInteractionEnabled = true
            state = table._dragDrop
        } else {
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "tile")
            grid.dataSource = model
            grid.dragDelegate = model
            grid.dropDelegate = model
            grid.dragInteractionEnabled = true
            state = grid._dragDrop
        }
        window.addSubview(list)
        list.layoutIfNeeded()
        let first: UIView
        if mode == "row" { first = try #require(table.cellForRow(at: model.first)) }
        else { first = try #require(grid.cellForItem(at: model.first)) }
        let drag = state.dragInteraction ?? UIDragInteraction()
        let session = _DragSession(interaction: drag, window: window, location: list.convert(first.center, to: window))
        defer { session.markEnded() }
        let item: UIDragItem
        if mode == "move" {
            let source = try #require(drag.delegate)
            let items = source.dragInteraction(drag, itemsForBeginning: session)
            item = try #require(items.first)
        } else {
            item = UIDragItem(itemProvider: NSItemProvider(object: "Pier" as NSString))
        }
        session.add([item], from: list)
        let drop = _DropSession(drag: session)
        let interaction = try #require(state.dropInteraction)
        let receiver = try #require(interaction.delegate)
        session.windowLocation = CGPoint(x: 350, y: 315)
        receiver.dropInteraction(interaction, sessionDidEnter: drop)
        defer { receiver.dropInteraction(interaction, sessionDidEnd: drop) }
        let proposal = receiver.dropInteraction(interaction, sessionDidUpdate: drop)
        #expect(proposal.operation == (mode == "move" ? .move : .copy))
        receiver.dropInteraction(interaction, performDrop: drop)
        if mode == "move" {
            #expect(model.titles == ["Port", "Quay", "Bay"])
            #expect(model.destination == nil)
            return
        }
        #expect(model.destination == IndexPath(item: 3, section: 0))
        let card = UIView(frame: CGRect(x: 0, y: 0, width: 80, height: 40))
        window.addSubview(card)
        let fallback = UITargetedDragPreview(view: card)
        let result = try #require(receiver.dropInteraction(interaction, previewForDropping: item, withDefault: fallback))
        if mode == "pending" {
            #expect(result.view.accessibilityLabel == "Loading")
            #expect(model.pending?.deletePlaceholder() == true)
            #expect(grid.numberOfItems(inSection: 0) == 3)
        } else {
            #expect(result.target.container === first)
            #expect(result.target.center == CGPoint(x: 24, y: 18))
            #expect(result.target.transform == CGAffineTransform(scaleX: 0.5, y: 0.5))
        }
    }
}

extension SharedStateTests.LocalInteractionTests {
    @Test func orthogonalScrollerStaysBehindPinnedContentAndCachedRowsSurviveDetachment() throws {
        let model = ListGridModel([5, 4])
        var offsets: [CGPoint] = []
        let layout = UICollectionViewCompositionalLayout { index, _ in
            let size = NSCollectionLayoutSize(widthDimension: .absolute(88), heightDimension: .absolute(40))
            let item = NSCollectionLayoutItem(layoutSize: size)
            let section = NSCollectionLayoutSection(group: .horizontal(layoutSize: size, subitems: [item]))
            if index == 0 {
                section.orthogonalScrollingBehavior = .continuous
            } else {
                section.visibleItemsInvalidationHandler = { _, offset, _ in offsets.append(offset) }
            }
            return section
        }
        let bounds = CGRect(x: 0, y: 0, width: 310, height: 156)
        func mount() throws {
            let grid = UICollectionView(frame: bounds, collectionViewLayout: layout)
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.dataSource = model
            let badge = UICollectionReusableView(frame: CGRect(x: 10, y: 5, width: 100, height: 20))
            grid.insertSubview(badge, at: 0)
            grid.layoutIfNeeded()
            let scroller = try #require(grid._orthogonalScrollers[0])
            let front = try #require(grid.subviews.firstIndex { $0 === badge })
            let back = try #require(grid.subviews.firstIndex { $0 === scroller })
            #expect(back < front)
            grid.contentOffset.y = 20
            _ = layout.layoutAttributesForElements(in: grid.bounds)
            #expect(offsets.last == grid.contentOffset)
            grid.setCollectionViewLayout(UICollectionViewFlowLayout(), animated: false)
        }
        try mount()
        offsets.removeAll()
        let cached = try #require(layout.layoutAttributesForElements(in: bounds))
        #expect(!cached.isEmpty && offsets.last == CGPoint.zero)
    }

    @Test func slowPartialSwipeReturnsTheRowToRestWithoutCommitting() throws {
        useTestFonts()
        let model = EditableTableModel(["Local", "Express"])
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 380, height: 680))
        window.isHidden = false
        defer { window.isHidden = true }
        let table = UITableView(frame: window.bounds, style: .plain)
        table.rowHeight = 54
        table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        table.dataSource = model
        table.delegate = model
        window.addSubview(table)
        window.layoutIfNeeded()
        let cell = try #require(table.cellForRow(at: IndexPath(row: 0, section: 0)))
        let y = cell.frame.midY
        let driver = ScrollTouchDriver(window: window)
        _ = driver.drag(from: CGPoint(x: 250, y: y), to: CGPoint(x: 230, y: y), steps: 8, duration: 0.36)
        driver.run(table, for: 0.8)
        #expect(!table._swipeController.isOpen)
        #expect(cell.frame.minX == 0 && model.items == ["Local", "Express"])
    }

    @Test func firstDragMovementDismissesTheMenuOnlyAfterLeavingTheLiftPoint() throws {
        useTestFonts()
        let provider = SingleItemMenu()
        let menu = UIContextMenuInteraction(delegate: provider)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 700))
        window.isHidden = false
        defer {
            _MenuPresentation.dismissAll(in: window, animated: false)
            window.isHidden = true
        }
        let surface = UIView(frame: CGRect(x: 20, y: 40, width: 300, height: 120))
        window.addSubview(surface)
        surface.addInteraction(menu)
        let drag = UIDragInteraction()
        surface.addInteraction(drag)
        try #require(menu._presentWithoutTouch(asControlMenu: false))
        let active = try #require(_MenuPresentation.active.last)
        let point = surface.center
        let session = _DragSession(interaction: drag, window: window, location: point)
        session.add([UIDragItem(itemProvider: NSItemProvider(object: "Route" as NSString))], from: surface)
        defer { session.markEnded() }
        UIView.performWithoutAnimation {
            _DragController.lift(session, at: point)
            _DragController.move(session, to: CGPoint(x: point.x + 3, y: point.y))
            #expect(!session.didBegin && !active.isDismissing)
            _DragController.move(session, to: CGPoint(x: point.x + 45, y: point.y))
            #expect(session.didBegin && active.isDismissing)
            _DragController.cancel(session)
        }
    }
}

extension SharedStateTests.LocalInteractionTests {
    @Test func aGridWithOnlyAnEmptyStateActionReportsZeroRowsAndOneColumn() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 500))
        window.isHidden = false
        defer { window.isHidden = true }
        let grid = UICollectionView(frame: window.bounds, collectionViewLayout: UICollectionViewFlowLayout())
        let model = ListGridModel([0])
        grid.dataSource = model
        window.addSubview(grid)
        let action = UIButton(frame: CGRect(x: 0, y: 0, width: 120, height: 50))
        action.accessibilityLabel = "Retry"
        action.isAccessibilityElement = true
        grid.addSubview(action)
        grid.accessibilityElements = [action]
        window.layoutIfNeeded()
        let tree = _AccessibilityTree.shared.build(windows: [window], scale: 1)
        let node = try #require(tree.ordered.first { $0.role == .grid })
        #expect(grid.visibleCells.isEmpty)
        #expect(node.collectionInfo == .init(rowCount: 0, columnCount: 1))
        #expect(tree.ordered.contains { $0.label == "Retry" })
        withExtendedLifetime(model) {}
    }

    @Test func anInitialTapOnTheCaretOpensTheMenuWithoutSelectingText() throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 540))
        window.isHidden = false
        let editor = UITextView(frame: CGRect(x: 8, y: 100, width: 280, height: 80))
        editor.text = "Platform"
        window.addSubview(editor)
        let interaction = UITextInteraction(for: .editable)
        editor.addInteraction(interaction)
        let previous = _EditMenuHost.lastTouchClosedMenu
        _EditMenuHost.lastTouchClosedMenu = false
        defer {
            _EditMenuHost.lastTouchClosedMenu = previous
            editor.removeInteraction(interaction)
            _EditMenuView.dismissAll(animated: false)
            _ = editor.resignFirstResponder()
            window.isHidden = true
        }
        window.layoutIfNeeded()
        try #require(editor.becomeFirstResponder())
        editor.selectedRange = NSRange(location: 0, length: 0)
        let gestures = interaction.gesturesForFailureRequirements.compactMap { $0 as? UITapGestureRecognizer }
        let tap = try #require(gestures.first { $0.numberOfTapsRequired == 1 })
        let box = editor.caretRect(for: editor.beginningOfDocument)
        let touch = UITouch(id: 1)
        touch.window = window
        touch.view = editor
        touch._location = editor.convert(CGPoint(x: box.midX, y: box.midY), to: window)
        tap._lastTouches = [touch]
        tap.state = .ended
        #expect(_EditMenuView.active.contains { !$0.isDismissing && $0.window === window })
        #expect(editor.selectedRange == NSRange(location: 0, length: 0))
    }
}

extension SharedStateTests.LocalInteractionTests {
    @Test func collapsedGuttersCanExpandAgainAfterRemovingTheirJointLimit() throws {
        typealias Expression = _Cassowary.Expression
        typealias Constraint = _Cassowary.Constraint
        let solver = _Cassowary.Solver()
        let left = _Cassowary.Variable("left")
        let right = _Cassowary.Variable("right")
        for edge in [left, right] {
            try solver.addConstraint(Constraint(Expression(edge), .greaterThanOrEqual))
        }
        let combined = Expression(left) + Expression(right)
        let collapsed = Constraint(combined, .lessThanOrEqual)
        try solver.addConstraint(collapsed)
        solver.updateVariables()
        #expect(left.value == 0 && right.value == 0)
        try solver.removeConstraint(collapsed)
        try solver.addConstraint(Constraint(combined + -36, .equal))
        try solver.addConstraint(Constraint(Expression(left) - Expression(right), .equal))
        solver.updateVariables()
        #expect(left.value == 18 && right.value == 18)
        #expect(solver.constraintCount == 4)
    }

    @Test func conflictingDirectionalContentEdgesPreserveTheScrollSizeAndReportBothAxes() {
        let messages = _AutoLayout.messages
        let broken = _AutoLayout.reportedBroken
        _AutoLayout.messages = []
        _AutoLayout.reportedBroken = []
        defer {
            _AutoLayout.messages = messages
            _AutoLayout.reportedBroken = broken
        }
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 180, height: 120))
        scroll.semanticContentAttribute = .forceRightToLeft
        let root = autoLayoutRoot(320, 420)
        root.addSubview(scroll)
        scroll.contentSize = CGSize(width: 240, height: 360)
        let guide = scroll.contentLayoutGuide
        let origin = guide.leftAnchor.constraint(equalTo: scroll.frameLayoutGuide.leftAnchor)
        let top = guide.topAnchor.constraint(equalTo: scroll.frameLayoutGuide.topAnchor)
        NSLayoutConstraint.activate([origin, top])
        root.layoutIfNeeded()
        let original = scroll.contentSize
        // In RTL the leading edge is the right edge. A guide without text uses its bottom as baseline.
        let horizontal = NSLayoutConstraint(item: guide, attribute: .leading, relatedBy: .equal,
            toItem: guide, attribute: .left, multiplier: 1, constant: 40)
        horizontal.identifier = "ReversedContent"
        let vertical = NSLayoutConstraint(item: guide, attribute: .firstBaseline, relatedBy: .equal,
            toItem: guide, attribute: .top, multiplier: 1, constant: -30)
        vertical.identifier = "InvertedContent"
        NSLayoutConstraint.activate([horizontal, vertical])
        root.layoutIfNeeded()
        #expect(guide.layoutFrame.width >= 0 && guide.layoutFrame.height >= 0)
        #expect(_AutoLayout.messages.contains { $0.contains("ReversedContent") })
        #expect(_AutoLayout.messages.contains { $0.contains("InvertedContent") })
        NSLayoutConstraint.deactivate([horizontal, vertical])
        root.layoutIfNeeded()
        #expect(scroll.contentSize == original)
    }
}

extension SharedStateTests.LocalInteractionTests {
    private final class FiniteSource: NSObject, UITableViewDataSource {
        var releaseAfterCounting: (() -> Void)?
        func numberOfSections(in tableView: UITableView) -> Int {
            releaseAfterCounting?()
            return 1
        }
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            UITableViewCell(style: .default, reuseIdentifier: "entry")
        }
    }

    @Test(arguments: [false, true])
    func aSourceReleasedAfterCountingSectionsCannotLeavePhantomRows(duringUpdate: Bool) {
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 240, height: 340), style: .plain)
        var source: FiniteSource? = FiniteSource()
        table.dataSource = source
        if duringUpdate {
            table.layoutIfNeeded()
            #expect(table.numberOfRows(inSection: 0) == 1)
            table.beginUpdates()
        }
        source?.releaseAfterCounting = { source = nil }
        if duringUpdate { table.endUpdates() }
        table.layoutIfNeeded()
        #expect(table.dataSource == nil && source == nil)
        #expect(table.visibleCells.isEmpty)
        if table.numberOfSections > 0 { #expect(table.numberOfRows(inSection: 0) == 0) }
    }

    @Test func measuringAShiftedItemDuringReorderingUsesTheOriginalDataSourceIndex() throws {
        let flow = UICollectionViewFlowLayout()
        flow.itemSize = CGSize(width: 92, height: 44)
        let model = DropShelf("move")
        let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 340, height: 280), collectionViewLayout: flow)
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "tile")
        grid.dataSource = model
        grid.layoutIfNeeded()
        let first = IndexPath(item: 0, section: 0)
        let last = IndexPath(item: 2, section: 0)
        let target = try #require(grid.layoutAttributesForItem(at: last))
        try #require(grid.beginInteractiveMovementForItem(at: first))
        grid.updateInteractiveMovementTargetPosition(target.center)
        let attributes = try #require(grid.layoutAttributesForItem(at: first))
        let fitting = grid._cellFromDataSource(model, for: attributes, measuring: true)
        #expect(fitting.accessibilityLabel == "Port")
        #expect(fitting.bounds.size == attributes.size && fitting.superview == nil)
        grid.cancelInteractiveMovement()
        #expect(model.titles == ["Bay", "Port", "Quay"])
    }

    @Test func aCellRemovedBeforeASizeTransitionRejoinsTheLayoutWithoutAPreviousContainer() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 330, height: 260))
        let grid = UICollectionView(frame: window.bounds, collectionViewLayout: UICollectionViewFlowLayout())
        let model = ListGridModel([3])
        grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        grid.dataSource = model
        window.addSubview(grid)
        grid.layoutIfNeeded()
        let first = IndexPath(item: 0, section: 0)
        let cell = try #require(grid.cellForItem(at: first))
        cell.removeFromSuperview()
        let replacement = UICollectionViewFlowLayout()
        replacement.itemSize = CGSize(width: 80, height: 44)
        UIView.performWithoutAnimation {
            grid.setCollectionViewLayout(replacement, animated: true)
            grid.layoutIfNeeded()
        }
        #expect(grid.cellForItem(at: first)?.bounds.size == replacement.itemSize)
        #expect(grid.numberOfItems(inSection: 0) == 3)
        withExtendedLifetime(model) {}
    }

    private final class SelectionlessField: UITextField {
        override var selectedTextRange: UITextRange? {
            get { nil }
            set { super.selectedTextRange = newValue }
        }
        override func closestPosition(to point: CGPoint) -> UITextPosition? { beginningOfDocument }
    }

    private final class InsertWhenEmpty: NSObject, UITextDropDelegate {
        func textDroppableView(_ textDroppableView: any UIView & UITextDroppable,
                               proposalForDrop request: any UITextDropRequest) -> UITextDropProposal {
            let proposal = UITextDropProposal(operation: .copy)
            proposal.dropAction = .replaceSelection
            return proposal
        }
    }

    @Test func aReplacementDropWithoutASelectionInsertsAtTheProposedPosition() async throws {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 430))
        let field = SelectionlessField(frame: CGRect(x: 8, y: 30, width: 240, height: 52))
        let delegate = InsertWhenEmpty()
        field.text = "Park"
        field.textDropDelegate = delegate
        window.addSubview(field)
        field.layoutIfNeeded()
        let drag = UIDragInteraction()
        let session = _DragSession(interaction: drag, window: window, location: field.center)
        session.add([UIDragItem(itemProvider: NSItemProvider(object: "North " as NSString))], from: window)
        let drop = _DropSession(drag: session)
        let interaction = try #require(field.textDropInteraction)
        let handler = try #require(interaction.delegate)
        handler.dropInteraction(interaction, sessionDidEnter: drop)
        defer {
            handler.dropInteraction(interaction, sessionDidEnd: drop)
            session.markEnded()
            withExtendedLifetime(delegate) {}
        }
        let proposal = handler.dropInteraction(interaction, sessionDidUpdate: drop)
        #expect((proposal as? UITextDropProposal)?.dropAction == .replaceSelection)
        handler.dropInteraction(interaction, performDrop: drop)
        for _ in 0..<100 {
            if field.text != "Park" { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(field.text == "North Park")
    }
}

extension SharedStateTests.LocalInteractionTests {
    private final class FocusEvents: AccessibilityService {
        var exposesElements = true
        weak var treeClient: (any AccessibilityTreeClient)?
        var events: [AccessibilityEvent] = []
        func currentSettings() -> AccessibilitySettings { AccessibilitySettings() }
        func announce(_ text: String) {}
        func update(_ tree: AccessibilityTree) {}
        func send(_ event: AccessibilityEvent) { events.append(event) }
    }

    @Test func screenChangeKeepsTheOnlyControlReachableUnderAnOverlappingBar() throws {
        useTestFonts()
        let saved = Platforms.current
        let app = UIApplication._shared
        let service = FocusEvents()
        let platform = HeadlessPlatform()
        platform.accessibility = service
        Platforms.current = platform
        UIApplication._shared = UIApplication()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 720))
        window.isHidden = false
        defer {
            window.isHidden = true
            UIApplication._shared = app
            Platforms.current = saved
        }
        let label = UILabel(frame: CGRect(x: 20, y: 100, width: 140, height: 32))
        label.text = "Schedule"
        window.addSubview(label)
        window.addSubview(UINavigationBar(frame: CGRect(x: 0, y: 90, width: 375, height: 56)))
        let tree = _AccessibilityTree.shared
        tree.update()
        let id = try #require(tree.id(of: label))
        service.events.removeAll()
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        tree.update()
        #expect(service.events.contains(.focus(id)))
    }

    @Test func movingAfterTheDragWindowIsReleasedScalesThePreviewWithinFallbackBounds() throws {
        useTestFonts()
        let interaction = UIDragInteraction()
        func lift() -> _DragSession {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 600))
            let source = UIView(frame: CGRect(x: 20, y: 20, width: 480, height: 72))
            window.addSubview(source)
            source.addInteraction(interaction)
            let session = _DragSession(interaction: interaction, window: window, location: source.center)
            session.add([UIDragItem(itemProvider: NSItemProvider(object: "Banner" as NSString))], from: source)
            UIView.performWithoutAnimation { _DragController.lift(session, at: source.center) }
            source.removeFromSuperview()
            return session
        }
        let session = lift()
        defer { session.markEnded() }
        let preview = try #require(session.overlay.itemViews.first?.view)
        try #require(session.window == nil)
        UIView.performWithoutAnimation { _DragController.move(session, to: CGPoint(x: 330, y: 200)) }
        #expect(session.didBegin && session.target == nil)
        #expect(abs(preview.bounds.width * preview.transform.a - 320) < 0.1)
    }
}

extension SharedStateTests.LocalInteractionTests {
    private final class WrapBeforeBlanks: NSObject, NSLayoutManagerDelegate {
        var proposals: [Int] = []

        func layoutManager(_ manager: NSLayoutManager, shouldBreakLineByWordBeforeCharacterAt index: Int) -> Bool {
            proposals.append(index)
            return index != 4
        }
    }

    @Test func vetoedBreakKeepsConsecutiveSpacesOnThePreviousLine() throws {
        useTestFonts()
        let text = NSAttributedString(string: "Hi  longerword", attributes: [.font: UIFont.systemFont(ofSize: 14)])
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        let delegate = WrapBeforeBlanks()
        manager.delegate = delegate
        let container = NSTextContainer(size: CGSize(width: 52, height: 200))
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        manager.ensureLayout(for: container)
        var range = NSRange()
        _ = manager.lineFragmentRect(forGlyphAt: 0, effectiveRange: &range)
        #expect(delegate.proposals.prefix(2).elementsEqual([4, 3]))
        #expect(range == NSRange(location: 0, length: 4))
        #expect(manager.glyphRange(for: container).length == text.length)
    }
}
