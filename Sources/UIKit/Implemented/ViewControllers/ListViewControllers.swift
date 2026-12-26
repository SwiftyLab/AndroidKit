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

// MARK: - Keyboard avoidance

/// Keeps a list controller's scroll view clear of the keyboard: its bottom inset grows by the part of it
/// the keyboard covers, and the focused text field scrolls into view.
@MainActor final class _ListKeyboardAvoidance {
    private weak var scrollView: UIScrollView?
    private var observer: (any NSObjectProtocol)?
    private var added: CGFloat = 0

    init(scrollView: UIScrollView) {
        self.scrollView = scrollView
        observer = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: nil) { [weak self] note in
            let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
            MainActor.assumeIsolated { self?.keyboardChanged(end) }
        }
    }

    func invalidate() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    private func keyboardChanged(_ end: CGRect?) {
        guard let sv = scrollView, sv.window != nil else { return }
        var overlap: CGFloat = 0
        if let end, end.height > 0 {
            let frame = sv.convert(end, from: nil)
            overlap = max(0, sv.bounds.maxY - frame.minY - sv.safeAreaInsets.bottom)
        }
        guard overlap != added else { return }
        var inset = sv.contentInset
        inset.bottom += overlap - added
        added = overlap
        sv.contentInset = inset
        var indicators = sv.verticalScrollIndicatorInsets
        indicators.bottom = overlap
        sv.verticalScrollIndicatorInsets = indicators
        if overlap > 0, let responder = UIResponder._firstResponder as? UIView, responder.isDescendant(of: sv) {
            sv.scrollRectToVisible(sv.convert(responder.bounds, from: responder).insetBy(dx: 0, dy: -8), animated: true)
        }
    }
}

// MARK: - UITableViewController

/// A view controller whose view is a table, which it is the data source and delegate of. It clears the
/// selection when it reappears, edits with its `editButtonItem`, and keeps the table clear of the keyboard.
@preconcurrency @MainActor open class UITableViewController: UIViewController, UITableViewDelegate, UIScrollViewDelegate, UITableViewDataSource {
    private let _tableStyle: UITableView.Style
    private var _keyboard: _ListKeyboardAvoidance?

    public init(style: UITableView.Style) {
        _tableStyle = style
        super.init(nibName: nil, bundle: nil)
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        _tableStyle = .plain
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    public required init?(coder: NSCoder) {
        _tableStyle = .plain
        super.init(coder: coder)
    }

    open override func loadView() {
        if _loadInterfaceBuilderView() { return }
        let table = UITableView(frame: UIScreen.main.bounds, style: _tableStyle)
        table.dataSource = self
        table.delegate = self
        view = table
    }

    /// The controller's view, as a table.
    open var tableView: UITableView! {
        get { view as? UITableView }
        set { view = newValue }
    }

    open var clearsSelectionOnViewWillAppear = true

    open var refreshControl: UIRefreshControl? {
        get { tableView.refreshControl }
        set { tableView.refreshControl = newValue }
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if clearsSelectionOnViewWillAppear, let selected = tableView.indexPathsForSelectedRows {
            for ip in selected { tableView.deselectRow(at: ip, animated: animated) }
        }
        if _keyboard == nil { _keyboard = _ListKeyboardAvoidance(scrollView: tableView) }
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        _keyboard?.invalidate()
        _keyboard = nil
    }

    open override func setEditing(_ editing: Bool, animated: Bool) {
        super.setEditing(editing, animated: animated)
        tableView.setEditing(editing, animated: animated)
    }

    open func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 0 }

    open func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        preconditionFailure("UIKit: \(type(of: self)) must override tableView(_:cellForRowAt:)")
    }

    // MARK: Data source and delegate methods
    // As on iOS, every optional data source, delegate and scroll view delegate method is a method of the
    // class, so subclasses `override` them. Each does what the protocol's default does: nothing, or tells
    // the table it isn't implemented.

    open func scrollViewDidChangeAdjustedContentInset(_ scrollView: UIScrollView) {  }
    open func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {  }
    open func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {  }
    open func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {  }
    open func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {  }
    open func scrollViewDidScroll(_ scrollView: UIScrollView) {  }
    open func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {  }
    open func scrollViewDidZoom(_ scrollView: UIScrollView) {  }
    open func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool { _optionalRequirementDefault("UIScrollViewDelegate.scrollViewShouldScrollToTop(_:)") }
    open func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {  }
    open func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {  }
    open func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {  }
    open func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {  }
    open func viewForZooming(in scrollView: UIScrollView) -> UIView? { nil }
    open func indexPathForPreferredFocusedView(in tableView: UITableView) -> IndexPath? { nil }
    open func tableView(_ tableView: UITableView, accessoryButtonTappedForRowWith indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, canFocusRowAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:canFocusRowAt:)") }
    open func tableView(_ tableView: UITableView, canPerformAction action: Selector, forRowAt indexPath: IndexPath, withSender sender: Any?) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:canPerformAction:forRowAt:withSender:)") }
    open func tableView(_ tableView: UITableView, canPerformPrimaryActionForRowAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:canPerformPrimaryActionForRowAt:)") }
    open func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? { nil }
    open func tableView(_ tableView: UITableView, didBeginMultipleSelectionInteractionAt indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, didDeselectRowAt indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, didEndDisplaying cell: UITableViewCell, forRowAt indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, didEndDisplayingFooterView view: UIView, forSection section: Int) {  }
    open func tableView(_ tableView: UITableView, didEndDisplayingHeaderView view: UIView, forSection section: Int) {  }
    open func tableView(_ tableView: UITableView, didEndEditingRowAt indexPath: IndexPath?) {  }
    open func tableView(_ tableView: UITableView, didHighlightRowAt indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, didUnhighlightRowAt indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, didUpdateFocusIn context: UITableViewFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {  }
    open func tableView(_ tableView: UITableView, editActionsForRowAt indexPath: IndexPath) -> [UITableViewRowAction]? { nil }
    open func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle { _optionalRequirementDefault("UITableViewDelegate.tableView(_:editingStyleForRowAt:)") }
    open func tableView(_ tableView: UITableView, estimatedHeightForFooterInSection section: Int) -> CGFloat { _optionalRequirementDefault("UITableViewDelegate.tableView(_:estimatedHeightForFooterInSection:)") }
    open func tableView(_ tableView: UITableView, estimatedHeightForHeaderInSection section: Int) -> CGFloat { _optionalRequirementDefault("UITableViewDelegate.tableView(_:estimatedHeightForHeaderInSection:)") }
    open func tableView(_ tableView: UITableView, estimatedHeightForRowAt indexPath: IndexPath) -> CGFloat { _optionalRequirementDefault("UITableViewDelegate.tableView(_:estimatedHeightForRowAt:)") }
    open func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat { _optionalRequirementDefault("UITableViewDelegate.tableView(_:heightForFooterInSection:)") }
    open func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat { _optionalRequirementDefault("UITableViewDelegate.tableView(_:heightForHeaderInSection:)") }
    open func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat { _optionalRequirementDefault("UITableViewDelegate.tableView(_:heightForRowAt:)") }
    open func tableView(_ tableView: UITableView, indentationLevelForRowAt indexPath: IndexPath) -> Int { _optionalRequirementDefault("UITableViewDelegate.tableView(_:indentationLevelForRowAt:)") }
    open func tableView(_ tableView: UITableView, leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? { nil }
    open func tableView(_ tableView: UITableView, performAction action: Selector, forRowAt indexPath: IndexPath, withSender sender: Any?) {  }
    open func tableView(_ tableView: UITableView, performPrimaryActionForRowAt indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, previewForDismissingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { nil }
    open func tableView(_ tableView: UITableView, previewForHighlightingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { nil }
    open func tableView(_ tableView: UITableView, selectionFollowsFocusForRowAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:selectionFollowsFocusForRowAt:)") }
    open func tableView(_ tableView: UITableView, shouldBeginMultipleSelectionInteractionAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:shouldBeginMultipleSelectionInteractionAt:)") }
    open func tableView(_ tableView: UITableView, shouldHighlightRowAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:shouldHighlightRowAt:)") }
    open func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:shouldIndentWhileEditingRowAt:)") }
    open func tableView(_ tableView: UITableView, shouldShowMenuForRowAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:shouldShowMenuForRowAt:)") }
    open func tableView(_ tableView: UITableView, shouldSpringLoadRowAt indexPath: IndexPath, with context: any UISpringLoadedInteractionContext) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:shouldSpringLoadRowAt:with:)") }
    open func tableView(_ tableView: UITableView, shouldUpdateFocusIn context: UITableViewFocusUpdateContext) -> Bool { _optionalRequirementDefault("UITableViewDelegate.tableView(_:shouldUpdateFocusIn:)") }
    open func tableView(_ tableView: UITableView, titleForDeleteConfirmationButtonForRowAt indexPath: IndexPath) -> String? { nil }
    open func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? { nil }
    open func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? { nil }
    open func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? { nil }
    open func tableView(_ tableView: UITableView, willBeginEditingRowAt indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {  }
    open func tableView(_ tableView: UITableView, willDisplayContextMenu configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {  }
    open func tableView(_ tableView: UITableView, willDisplayFooterView view: UIView, forSection section: Int) {  }
    open func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {  }
    open func tableView(_ tableView: UITableView, willEndContextMenuInteraction configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {  }
    open func tableView(_ tableView: UITableView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: any UIContextMenuInteractionCommitAnimating) {  }
    open func tableViewDidEndMultipleSelectionInteraction(_ tableView: UITableView) {  }
    open func tableView(_ tableView: UITableView, targetIndexPathForMoveFromRowAt sourceIndexPath: IndexPath,
                          toProposedIndexPath proposedDestinationIndexPath: IndexPath) -> IndexPath {
        _optionalRequirementProposal(proposedDestinationIndexPath)
    }
    open func tableView(_ tableView: UITableView, willSelectRowAt indexPath: IndexPath) -> IndexPath? { _optionalRequirementNil() }
    open func tableView(_ tableView: UITableView, willDeselectRowAt indexPath: IndexPath) -> IndexPath? { _optionalRequirementNil() }
    open func numberOfSections(in tableView: UITableView) -> Int { _optionalRequirementDefault("UITableViewDataSource.numberOfSections(in:)") }
    open func sectionIndexTitles(for tableView: UITableView) -> [String]? { nil }
    open func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UITableViewDataSource.tableView(_:canEditRowAt:)") }
    open func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UITableViewDataSource.tableView(_:canMoveRowAt:)") }
    open func tableView(_ tableView: UITableView, sectionForSectionIndexTitle title: String, at index: Int) -> Int { _optionalRequirementDefault("UITableViewDataSource.tableView(_:sectionForSectionIndexTitle:at:)") }
    open func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { nil }
    open func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { nil }
    open func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        _optionalRequirementVoid()
    }
    open func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        _optionalRequirementVoid()
    }

    // MARK: @generated stubs begin UITableViewController
    // MARK: @generated stubs end
}

// MARK: - UICollectionViewController

/// A view controller whose view is a collection view, which it is the data source and delegate of.
@preconcurrency @MainActor open class UICollectionViewController: UIViewController, UICollectionViewDelegate, UIScrollViewDelegate, UICollectionViewDataSource {
    private var _layout: UICollectionViewLayout
    private var _keyboard: _ListKeyboardAvoidance?

    public init(collectionViewLayout layout: UICollectionViewLayout) {
        _layout = layout
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) {
        _layout = UICollectionViewFlowLayout()
        super.init(coder: coder)
    }

    open override func loadView() {
        if _loadInterfaceBuilderView() { return }
        let cv = UICollectionView(frame: UIScreen.main.bounds, collectionViewLayout: _layout)
        cv.dataSource = self
        cv.delegate = self
        view = cv
        if installsStandardGestureForInteractiveMovement { cv._installReorderGesture(true) }
    }

    /// The controller's view, as a collection view.
    open var collectionView: UICollectionView! {
        get { view as? UICollectionView }
        set {
            view = newValue
            if let newValue { _layout = newValue.collectionViewLayout }
        }
    }

    open var collectionViewLayout: UICollectionViewLayout { (viewIfLoaded as? UICollectionView)?.collectionViewLayout ?? _layout }

    open var clearsSelectionOnViewWillAppear = true

    /// A long press on an item moves it (the data source's `moveItemAt` gets the move).
    open var installsStandardGestureForInteractiveMovement = true {
        didSet { (viewIfLoaded as? UICollectionView)?._installReorderGesture(installsStandardGestureForInteractiveMovement) }
    }

    /// Stored only: layout-to-layout navigation transitions aren't animated.
    open var useLayoutToLayoutNavigationTransitions = false

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if clearsSelectionOnViewWillAppear, let selected = collectionView.indexPathsForSelectedItems {
            for ip in selected { collectionView.deselectItem(at: ip, animated: animated) }
        }
        if _keyboard == nil { _keyboard = _ListKeyboardAvoidance(scrollView: collectionView) }
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        _keyboard?.invalidate()
        _keyboard = nil
    }

    open override func setEditing(_ editing: Bool, animated: Bool) {
        super.setEditing(editing, animated: animated)
        collectionView.isEditing = editing
    }

    open func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 0 }

    open func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        preconditionFailure("UIKit: \(type(of: self)) must override collectionView(_:cellForItemAt:)")
    }

    // MARK: Data source and delegate methods
    // As on iOS, every optional data source, delegate and scroll view delegate method is a method of the
    // class, so subclasses `override` them. Each does what the protocol's default does: nothing, or tells
    // the table it isn't implemented.

    open func scrollViewDidChangeAdjustedContentInset(_ scrollView: UIScrollView) {  }
    open func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {  }
    open func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {  }
    open func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {  }
    open func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {  }
    open func scrollViewDidScroll(_ scrollView: UIScrollView) {  }
    open func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {  }
    open func scrollViewDidZoom(_ scrollView: UIScrollView) {  }
    open func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool { _optionalRequirementDefault("UIScrollViewDelegate.scrollViewShouldScrollToTop(_:)") }
    open func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {  }
    open func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {  }
    open func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {  }
    open func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {  }
    open func viewForZooming(in scrollView: UIScrollView) -> UIView? { nil }
    open func collectionView(_ collectionView: UICollectionView, canEditItemAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:canEditItemAt:)") }
    open func collectionView(_ collectionView: UICollectionView, canFocusItemAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:canFocusItemAt:)") }
    open func collectionView(_ collectionView: UICollectionView, canPerformAction action: Selector, forItemAt indexPath: IndexPath, withSender sender: Any?) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:canPerformAction:forItemAt:withSender:)") }
    open func collectionView(_ collectionView: UICollectionView, canPerformPrimaryActionForItemAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:canPerformPrimaryActionForItemAt:)") }
    open func collectionView(_ collectionView: UICollectionView, contextMenuConfiguration configuration: UIContextMenuConfiguration, dismissalPreviewForItemAt indexPath: IndexPath) -> UITargetedPreview? { nil }
    open func collectionView(_ collectionView: UICollectionView, contextMenuConfiguration configuration: UIContextMenuConfiguration, highlightPreviewForItemAt indexPath: IndexPath) -> UITargetedPreview? { nil }
    open func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? { nil }
    open func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath], point: CGPoint) -> UIContextMenuConfiguration? { nil }
    open func collectionView(_ collectionView: UICollectionView, didBeginMultipleSelectionInteractionAt indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, didDeselectItemAt indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, didEndDisplayingSupplementaryView view: UICollectionReusableView, forElementOfKind elementKind: String, at indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, didHighlightItemAt indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, didUnhighlightItemAt indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, didUpdateFocusIn context: UICollectionViewFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {  }
    open func collectionView(_ collectionView: UICollectionView, performAction action: Selector, forItemAt indexPath: IndexPath, withSender sender: Any?) {  }
    open func collectionView(_ collectionView: UICollectionView, performPrimaryActionForItemAt indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, previewForDismissingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { nil }
    open func collectionView(_ collectionView: UICollectionView, previewForHighlightingContextMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? { nil }
    open func collectionView(_ collectionView: UICollectionView, sceneActivationConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIWindowScene.ActivationConfiguration? { nil }
    open func collectionView(_ collectionView: UICollectionView, selectionFollowsFocusForItemAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:selectionFollowsFocusForItemAt:)") }
    open func collectionView(_ collectionView: UICollectionView, shouldBeginMultipleSelectionInteractionAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:shouldBeginMultipleSelectionInteractionAt:)") }
    open func collectionView(_ collectionView: UICollectionView, shouldDeselectItemAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:shouldDeselectItemAt:)") }
    open func collectionView(_ collectionView: UICollectionView, shouldHighlightItemAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:shouldHighlightItemAt:)") }
    open func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:shouldSelectItemAt:)") }
    open func collectionView(_ collectionView: UICollectionView, shouldShowMenuForItemAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:shouldShowMenuForItemAt:)") }
    open func collectionView(_ collectionView: UICollectionView, shouldSpringLoadItemAt indexPath: IndexPath, with context: any UISpringLoadedInteractionContext) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:shouldSpringLoadItemAt:with:)") }
    open func collectionView(_ collectionView: UICollectionView, shouldUpdateFocusIn context: UICollectionViewFocusUpdateContext) -> Bool { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:shouldUpdateFocusIn:)") }
    open func collectionView(_ collectionView: UICollectionView, targetContentOffsetForProposedContentOffset proposedContentOffset: CGPoint) -> CGPoint { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:targetContentOffsetForProposedContentOffset:)") }
    open func collectionView(_ collectionView: UICollectionView, transitionLayoutForOldLayout fromLayout: UICollectionViewLayout, newLayout toLayout: UICollectionViewLayout) -> UICollectionViewTransitionLayout { _optionalRequirementDefault("UICollectionViewDelegate.collectionView(_:transitionLayoutForOldLayout:newLayout:)") }
    open func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, willDisplayContextMenu configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {  }
    open func collectionView(_ collectionView: UICollectionView, willDisplaySupplementaryView view: UICollectionReusableView, forElementKind elementKind: String, at indexPath: IndexPath) {  }
    open func collectionView(_ collectionView: UICollectionView, willEndContextMenuInteraction configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {  }
    open func collectionView(_ collectionView: UICollectionView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: any UIContextMenuInteractionCommitAnimating) {  }
    open func collectionViewDidEndMultipleSelectionInteraction(_ collectionView: UICollectionView) {  }
    open func indexPathForPreferredFocusedView(in collectionView: UICollectionView) -> IndexPath? { nil }
    open func collectionView(_ collectionView: UICollectionView, targetIndexPathForMoveFromItemAt currentIndexPath: IndexPath,
                               toProposedIndexPath proposedIndexPath: IndexPath) -> IndexPath {
        _optionalRequirementProposal(proposedIndexPath)
    }
    open func collectionView(_ collectionView: UICollectionView, targetIndexPathForMoveOfItemFromOriginalIndexPath originalIndexPath: IndexPath,
                               atCurrentIndexPath currentIndexPath: IndexPath, toProposedIndexPath proposedIndexPath: IndexPath) -> IndexPath {
        _optionalRequirementProposal(proposedIndexPath)
    }
    open func collectionView(_ collectionView: UICollectionView, canMoveItemAt indexPath: IndexPath) -> Bool { _optionalRequirementDefault("UICollectionViewDataSource.collectionView(_:canMoveItemAt:)") }
    open func collectionView(_ collectionView: UICollectionView, indexPathForIndexTitle title: String, at index: Int) -> IndexPath { _optionalRequirementDefault("UICollectionViewDataSource.collectionView(_:indexPathForIndexTitle:at:)") }
    open func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView { _optionalRequirementDefault("UICollectionViewDataSource.collectionView(_:viewForSupplementaryElementOfKind:at:)") }
    open func indexTitles(for collectionView: UICollectionView) -> [String]? { nil }
    open func numberOfSections(in collectionView: UICollectionView) -> Int { _optionalRequirementDefault("UICollectionViewDataSource.numberOfSections(in:)") }
    open func collectionView(_ collectionView: UICollectionView, moveItemAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        _optionalRequirementVoid()
    }

    // MARK: @generated stubs begin UICollectionViewController
    // MARK: @generated stubs end
}
