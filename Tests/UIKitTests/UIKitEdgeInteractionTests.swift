import Foundation
import QuartzCore
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct UIKitEdgeInteractionTests {
        init() { useTestFonts() }

        private final class TransientSelectionInput: UITextView {
            var invalidateWhenCheckingActions = false
            var selectionAvailable = true

            override var selectedTextRange: UITextRange? {
                get { selectionAvailable ? super.selectedTextRange : nil }
                set { super.selectedTextRange = newValue }
            }

            override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
                if invalidateWhenCheckingActions { selectionAvailable = false }
                return false
            }
        }

        @Test func selectionMayCollapseDuringAHandleGestureAndDisappearDuringMenuValidation() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 440, height: 650))
            window.isHidden = false
            let input = TransientSelectionInput(frame: CGRect(x: 10, y: 120, width: 400, height: 120))
            input.text = "North platform"
            input.font = .systemFont(ofSize: 18)
            let surface = UIView(frame: input.frame)
            window.addSubview(input)
            window.addSubview(surface)
            let interaction = UITextInteraction(for: .editable)
            interaction.textInput = input
            surface.addInteraction(interaction)
            defer {
                surface.removeInteraction(interaction)
                _EditMenuView.dismissAll(animated: false)
                _ = input.resignFirstResponder()
                window.isHidden = true
            }
            window.layoutIfNeeded()
            _ = input.becomeFirstResponder()
            input.selectedRange = NSRange(location: 0, length: 5)
            interaction.updateActivation()
            interaction._display.layoutManagedSubviews()
            let handle = try #require(interaction._display.handleViews.last)
            let pan = try #require(surface.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
            let touch = UITouch(id: 3)
            touch.window = window
            touch.view = surface
            touch._location = handle.convert(CGPoint(x: handle.bounds.midX, y: handle.bounds.midY), to: window)
            pan._lastTouches = [touch]
            try #require(pan._shouldReceive(touch))
            // A programmatic selection change can arrive after touch-down but before recognition.
            input.selectedRange = NSRange(location: 5, length: 0)
            pan.state = .began
            #expect(pan.state == .began)
            pan.state = .cancelled
            #expect(input.selectedRange == NSRange(location: 5, length: 0))

            input.selectedRange = NSRange(location: 0, length: 5)
            input.invalidateWhenCheckingActions = true
            interaction.showMenu()
            #expect(input.selectedTextRange == nil)
            let menu = try #require(_EditMenuView.active.last { !$0.isDismissing })
            #expect(menu.visibleTitles.contains("Select"))
            #expect(menu.visibleTitles.contains("Select All"))
            input.invalidateWhenCheckingActions = false
            input.selectionAvailable = true
            #expect(input.text == "North platform")
        }

        private final class GroupingLayer: CALayer, @unchecked Sendable {
            override func add(_ anim: CAAnimation, forKey key: String?) {
                let group = CAAnimationGroup()
                group.animations = [anim]
                group.duration = anim.duration
                super.add(group, forKey: key)
            }
        }

        private final class GroupingView: UIView {
            override class var layerClass: AnyClass { GroupingLayer.self }
        }

        @Test func drivenAnimationsAcceptGroupsStoredByACustomLayer() throws {
            let view = GroupingView(frame: CGRect(x: 0, y: 0, width: 40, height: 30))
            defer { view.layer.removeAllAnimations() }
            let context = _UIViewAnimationContext(duration: 1, delay: 0, options: .curveLinear)
            var captured: [(String, CAAnimation)] = []
            context.driven = { layer, key, animation, _ in
                if layer === view.layer { captured.append((key, animation)) }
            }
            context.run { view.alpha = 0.25 }
            let event = try #require(captured.first)
            #expect(event.0.isEmpty)
            let group = try #require(event.1 as? CAAnimationGroup)
            #expect((group.animations?.first as? CAPropertyAnimation)?.keyPath == "opacity")
            #expect(view.alpha == 0.25)
        }

        private final class AnonymousHeader: UICollectionViewLayoutAttributes {
            override var representedElementKind: String? { nil }
        }

        private final class PreviewLayout: UICollectionViewCompositionalLayout {
            override class var layoutAttributesClass: AnyClass { AnonymousHeader.self }
            var isDetached = false
            override var collectionView: UICollectionView? { isDetached ? nil : super.collectionView }
        }

        @Test func selfSizingHeaderWithAnUnnamedKindUsesTheSameMeasurementCacheKey() throws {
            let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(40))
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
            let section = NSCollectionLayoutSection(group: group)
            let estimate = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(24))
            section.boundarySupplementaryItems = [
                NSCollectionLayoutBoundarySupplementaryItem(layoutSize: estimate, elementKind: "", alignment: .top)
            ]
            let layout = PreviewLayout(section: section)
            let model = ListGridModel([1])
            defer { withExtendedLifetime(model) {} }
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 200, height: 150), collectionViewLayout: layout)
            grid.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            grid.register(UICollectionReusableView.self, forSupplementaryViewOfKind: "", withReuseIdentifier: "supp")
            grid.dataSource = model
            grid._prepareIfNeeded()
            let header = try #require(layout.layoutAttributesForElements(in: grid.bounds)?.first {
                $0.representedElementCategory == .supplementaryView
            })
            #expect(header.representedElementKind == nil)
            _ = grid._measureCompositionalItems(layout)
            let measured = try #require(grid._measuredSupplementarySize(kind: "", at: header.indexPath))
            #expect(measured.width == 200)
            #expect(grid._measuredSupplementarySize(kind: "other", at: header.indexPath) == nil)
        }

        @Test func detachedCustomGroupFinishesTheCurrentLayoutWithAmbientTraits() throws {
            let size = NSCollectionLayoutSize(widthDimension: .absolute(160), heightDimension: .absolute(52))
            var suppliedTraits: UITraitCollection?
            let frame = CGRect(x: 8, y: 4, width: 130, height: 40)
            let group = NSCollectionLayoutGroup.custom(layoutSize: size) { environment in
                suppliedTraits = environment.traitCollection
                return [NSCollectionLayoutGroupCustomItem(frame: frame)]
            }
            weak var attached: PreviewLayout?
            let layout = PreviewLayout(sectionProvider: { _, _ in
                attached?.isDetached = true
                return NSCollectionLayoutSection(group: group)
            })
            attached = layout
            let grid = UICollectionView(frame: CGRect(x: 0, y: 0, width: 200, height: 140), collectionViewLayout: layout)
            let model = ListGridModel([1])
            defer { withExtendedLifetime((model, grid)) {} }
            grid.dataSource = model
            grid._prepareIfNeeded()
            #expect(layout.collectionView == nil)
            let traits = try #require(suppliedTraits)
            #expect(traits.userInterfaceStyle == UITraitCollection.current.userInterfaceStyle)
            let item = try #require(layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
            #expect(item.frame == frame)
        }
    }
}

extension SharedStateTests.UIKitEdgeInteractionTests {
    private final class Source: NSObject, UIDragInteractionDelegate {
        var operation: UIDropOperation?
        var target: TemporaryTarget?
        func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
            [UIDragItem(itemProvider: NSItemProvider(object: "Seat" as NSString))]
        }
        func dragInteraction(_ interaction: UIDragInteraction, session: any UIDragSession, willEndWith operation: UIDropOperation) {
            self.operation = operation
        }
    }

    private final class TemporaryTarget: NSObject, UIDropInteractionDelegate {
        weak var owner: Source?
        func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: any UIDropSession) {
            owner?.target = nil
        }
        func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
            UIDropProposal(operation: .copy)
        }
    }

    @Test func dragCancelsWhenTheDestinationDelegateGoesAwayOnEntry() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 350, height: 600))
        window.isHidden = false
        defer { window.isHidden = true }
        let start = UIView(frame: CGRect(x: 10, y: 50, width: 90, height: 90))
        let end = UIView(frame: CGRect(x: 180, y: 200, width: 100, height: 100))
        window.addSubview(start)
        window.addSubview(end)
        let source = Source()
        let drag = UIDragInteraction(delegate: source)
        start.addInteraction(drag)
        func installTarget() throws -> UIDropInteraction {
            source.target = TemporaryTarget()
            source.target?.owner = source
            let target = try #require(source.target)
            let drop = UIDropInteraction(delegate: target)
            end.addInteraction(drop)
            return drop
        }
        let drop = try installTarget()
        let session = _DragSession(interaction: drag, window: window, location: start.center)
        session.add(source.dragInteraction(drag, itemsForBeginning: session), from: start)
        session.didBegin = true
        _DragController.end(session, at: end.center)
        #expect(drop.delegate == nil)
        #expect(source.target == nil)
        #expect(source.operation == .cancel)
        #expect(session.isEnded && session.proposal == nil)
    }

    private final class ClearingDelegate: NSObject, UIDocumentInteractionControllerDelegate {
        var dismissed = false
        func documentInteractionControllerWillPresentOptionsMenu(_ controller: UIDocumentInteractionController) {
            MainActor.assumeIsolated { controller.url = nil }
        }
        func documentInteractionControllerDidDismissOptionsMenu(_ controller: UIDocumentInteractionController) {
            dismissed = true
        }
    }

    @Test func optionsMenuKeepsTheValidatedPathWhenTheDelegateClearsTheCurrentDocument() throws {
        let previous = DocumentServicesOverride.documents
        let service = FakeDocuments()
        DocumentServicesOverride.documents = service
        defer { DocumentServicesOverride.documents = previous }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data("Notes".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let document = UIDocumentInteractionController(url: file)
        let observer = ClearingDelegate()
        document.delegate = observer
        try #require(document.presentOptionsMenu(from: .zero, in: UIView(), animated: false))
        #expect(document.url == nil && document.uti == nil)
        #expect(service.sharedFiles.first?.paths == [file.path])
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(observer.dismissed)
        #expect(!document.presentOptionsMenu(from: .zero, in: UIView(), animated: false))
        #expect(service.sharedFiles.count == 1)
    }

    @Test func accessoryReuseAcrossThemeChangesRestylesTheRetainedLabel() throws {
        let accessory = _UICellAccessoryView(accessory: .label(text: "Platform 1"))
        let label = try #require(accessory.subviews.compactMap { $0 as? UILabel }.first)
        accessory.update(.checkmark())
        for theme in [UITheme.material, .iOS] {
            accessory.traitOverrides.theme = theme
            _TraitChanges.updateAll(fallback: nil)
            accessory.lookDidChange()
            let expected = theme.controls.list.content?.valueText.font ?? UIFont.preferredFont(forTextStyle: .body)
            #expect(label.font?.pointSize == expected.pointSize)
            #expect(accessory.naturalSize.width > 0)
        }
        accessory.update(.label(text: "Platform 2"))
        #expect(label.text == "Platform 2")
        #expect(accessory.subviews.compactMap { $0 as? UILabel }.count == 1)
    }

    private final class TransitionCell: UICollectionViewCell {
        override func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {
            super.apply(layoutAttributes)
            if let grid = superview as? UICollectionView, grid._pendingUpdateAnimation != nil {
                removeFromSuperview()
            }
        }
    }

    private final class TransitionLayout: UICollectionViewFlowLayout {
        weak var leaving: UICollectionViewCell?
        var appeared: [IndexPath] = []
        var disappeared: [IndexPath] = []
        override func initialLayoutAttributesForAppearingItem(at path: IndexPath) -> UICollectionViewLayoutAttributes? {
            appeared.append(path)
            let attributes = UICollectionViewLayoutAttributes(forCellWith: path)
            attributes.frame = CGRect(x: 25, y: 140, width: 70, height: 32)
            attributes.alpha = 0.1
            return attributes
        }
        override func finalLayoutAttributesForDisappearingItem(at path: IndexPath) -> UICollectionViewLayoutAttributes? {
            disappeared.append(path)
            leaving?.removeFromSuperview()
            let attributes = UICollectionViewLayoutAttributes(forCellWith: path)
            attributes.frame = CGRect(x: 15, y: 160, width: 70, height: 32)
            return attributes
        }
    }

    @Test func batchTransitionUsesLayoutCoordinatesWhenTheCellsDetachDuringLayout() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        window.isHidden = false
        defer { window.isHidden = true }
        let layout = TransitionLayout()
        layout.itemSize = CGSize(width: 90, height: 52)
        let grid = UICollectionView(frame: window.bounds, collectionViewLayout: layout)
        let model = ListGridModel([2])
        defer { withExtendedLifetime(model) {} }
        grid.register(TransitionCell.self, forCellWithReuseIdentifier: "cell")
        grid.dataSource = model
        window.addSubview(grid)
        window.layoutIfNeeded()
        let first = IndexPath(item: 0, section: 0)
        let next = IndexPath(item: 1, section: 0)
        let leaving = try #require(grid.cellForItem(at: first))
        let surviving = try #require(grid.cellForItem(at: next))
        layout.leaving = leaving
        UIView.performWithoutAnimation {
            grid.performBatchUpdates {
                grid.deleteItems(at: [first])
                grid.insertItems(at: [next])
            }
            grid.layoutIfNeeded()
        }
        #expect(layout.appeared == [next])
        #expect(layout.disappeared == [first])
        #expect(leaving.superview == nil)
        #expect(leaving.frame == CGRect(x: 15, y: 160, width: 70, height: 32))
        #expect(grid.cellForItem(at: first) === surviving)
        #expect(surviving.frame == layout.layoutAttributesForItem(at: first)?.frame)
        let arriving = try #require(grid.cellForItem(at: next))
        #expect(arriving !== leaving && arriving.alpha == 1)
        #expect(arriving.frame == layout.layoutAttributesForItem(at: next)?.frame)
        grid.setNeedsLayout()
        grid.layoutIfNeeded()
        #expect(arriving.superview === grid && surviving.superview === grid)
    }
}

extension SharedStateTests.UIKitEdgeInteractionTests {
    private final class OverlayWindow: UIWindow {
        weak var hiddenFromEnumeration: UIView?
        override var subviews: [UIView] {
            super.subviews.filter { $0 !== hiddenFromEnumeration }
        }
    }

    @Test func fullScreenDismissalRestoresThePresenterBehindTheWindowsOverlay() async throws {
        let window = OverlayWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 530))
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        let content = try #require(root.viewIfLoaded)
        let overlay = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 18))
        window.addSubview(overlay)
        window.hiddenFromEnumeration = content
        try #require(content.superview === window && !window.subviews.contains(content))
        let detail = UIViewController()
        detail.modalPresentationStyle = .fullScreen
        root.present(detail, animated: false)
        for _ in 0..<200 where root._presentation.transition != nil { try await Task.sleep(for: .milliseconds(10)) }
        try #require(root._presentation.removedViewSuperview === window)
        #expect(content.superview == nil)
        window.hiddenFromEnumeration = nil
        detail.dismiss(animated: false)
        for _ in 0..<200 where root._presentation.transition != nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(content.superview === window)
        #expect(window.subviews.first === content)
        #expect(window.subviews.contains(overlay))
        #expect(root.presentedViewController == nil)
    }
}

extension SharedStateTests.UIKitEdgeInteractionTests {
    private final class UpdatingField: UITextField {
        var onFitting: (() -> Void)?
        override var minimumFontSize: CGFloat {
            get {
                let update = onFitting
                onFitting = nil
                update?()
                return super.minimumFontSize
            }
            set { super.minimumFontSize = newValue }
        }
    }

    @Test func clearingTextDuringShrinkToFitDiscardsTheOriginalGlyphs() throws {
        let field = UpdatingField(frame: CGRect(x: 0, y: 0, width: 100, height: 46))
        field.font = .systemFont(ofSize: 20)
        field.minimumFontSize = 10
        field.text = "Waiting for the next connecting train"
        field.layoutIfNeeded()
        try #require(field._canvas.bounds.width > 0 && field._editor.block.size.width > field._canvas.bounds.width)
        field.onFitting = { [weak field] in field?.text = nil }
        field.adjustsFontSizeToFitWidth = true
        #expect(field.text == "")
        #expect(field._editor.block.layout.lines.isEmpty)
        #expect(field._editor.block.size.width == 0)
        field.text = "Ready"
        field.layoutIfNeeded()
        #expect(field.text == "Ready")
        #expect(field._editor.block.size.width > 0 && field._editor.block.size.width <= field._canvas.bounds.width)
    }

    private final class MovingGuide: UILayoutGuide {
        var betweenOwners = false
        override var owningView: UIView? {
            get { betweenOwners ? nil : super.owningView }
            set { super.owningView = newValue }
        }
    }

    @Test func removingASiblingWhileAGuideHasNoOwnerPreservesItsIndependentConstraint() {
        let parent = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        let guide = MovingGuide()
        let sibling = UIView()
        sibling.translatesAutoresizingMaskIntoConstraints = false
        parent.addLayoutGuide(guide)
        parent.addSubview(sibling)
        let guideWidth = guide.widthAnchor.constraint(equalToConstant: 48)
        let aligned = sibling.leadingAnchor.constraint(equalTo: parent.leadingAnchor)
        NSLayoutConstraint.activate([guideWidth, aligned])
        guide.betweenOwners = true
        sibling.removeFromSuperview()
        #expect(!aligned.isActive)
        #expect(guideWidth.isActive)
        guide.betweenOwners = false
        #expect(guide.owningView === parent)
        #expect(parent.constraints.contains(guideWidth))
        parent.removeLayoutGuide(guide)
        #expect(!guideWidth.isActive && guide.owningView == nil)
    }
}
