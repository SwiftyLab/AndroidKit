[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Tables, collections and drag and drop

Table and collection views, compositional layouts and lists, and drag and drop inside the app.

On this page:

- [Tables and collection views](#tables-and-collection-views)
- [Drag and drop](#drag-and-drop)

## Tables and collection views

`UITableView` and `UICollectionView` are scroll views that keep views only for the rows and items in sight, reusing
the rest.

<details>
<summary>More about Tables and collection views</summary>

[UITableView](../../Sources/UIKit/Implemented/Lists/UITableView.swift) and
[UICollectionView](../../Sources/UIKit/Implemented/Lists/UICollectionView.swift) are `UIScrollView`s that
tile in `layoutSubviews`, which runs whenever the content offset changes. Only the rows or items that
intersect the visible rect have views; the rest go back to per-identifier reuse queues. Registered
classes are made through a `required` initializer the base classes add, since Swift can't call
`init(style:reuseIdentifier:)` or `init(frame:)` on an `AnyClass` otherwise. The table keeps every
row's height and offset, so self-sizing rows (`automaticDimension`, measured with
`systemLayoutSizeFitting` or the built-in styles' labels) start at their estimate and are measured when
they first show, shifting the content offset when a row above the visible area changes. Plain tables pin
section headers and footers; inset-grouped rows round their outer corners. Batch updates keep the
measured heights, the selection and the on-screen cells of rows that survive, and re-measure the
on-screen self-sizing rows, so an empty `beginUpdates()` / `endUpdates()` resizes a changed cell. A cell
used as a section header or footer view (`automaticDimension`) is as tall as its content view's constraints
need, plus a point for the separator, as iOS measures a cell's `systemLayoutSizeFitting`. Header
and footer views are only kept for visible sections (views made to measure a height go back to their
queue), and touches on a pinned header never select the row or item under it. The row holding the first
responder isn't recycled while it's off screen (behind the keyboard, or after a rotation), so its text field
keeps editing. A content size category change re-measures self-sizing rows and items. A scroll view's content
offset is pulled back into range, without animating, when its range shrinks while it rests (a smaller content
size, a taller view after the keyboard hides or a rotation). Recycling cells holds back the end of a text
field's editing in them until the list's bookkeeping is done, so a delegate that reloads the list then is safe.
As on iOS, a cell (or supplementary view) dequeued with an index path while the list asks its data source for it
is already in the list with that row's or item's frame (the estimate, for a self-sizing one) and a content view of
that size, so code that sizes an image to a subview after `layoutIfNeeded()` gets the right size.

The collection view asks its layout for the elements in the visible rect. `UICollectionViewFlowLayout`
lays out lines in either direction with spacing, section insets, headers and footers (optionally pinned)
and `UICollectionViewDelegateFlowLayout` sizes. With `estimatedItemSize`, items start at the estimate (`itemSize`
for `automaticSize`) and are measured as they come on screen, keeping the first visible item in place; items
that only move in a batch update keep their measured size. Any `UICollectionViewLayout` subclass that implements
`prepare()`, `collectionViewContentSize` and `layoutAttributesForElements(in:)` works too. As on iOS, the layout's
`invalidateLayout()` runs (passing the context on to `invalidateLayout(with:)`) on `reloadData()`, batch updates,
becoming the collection view's layout, and a bounds change `shouldInvalidateLayout(forBoundsChange:)` asks for, so
a layout that caches its elements until it's invalidated sees new data.
[DiffableDataSource.swift](../../Sources/UIKit/Implemented/Lists/DiffableDataSource.swift) holds the
snapshot and both diffable data sources, which apply a snapshot as a batch of deletes, inserts and
reloads. `HelloUIKit`'s `TableViewDemoViewController` (grouped and plain) and
`CollectionViewDemoViewController` show them, with titles that count the cells made.

[UICollectionViewCompositionalLayout](../../Sources/UIKit/Implemented/Lists/CompositionalLayout.swift) builds
sections from [items, groups and supplementaries](../../Sources/UIKit/Implemented/Lists/CompositionalLayoutItems.swift):
absolute, fractional and estimated sizes (estimated items are measured as they show), custom groups,
boundary supplementaries that can pin, item supplementaries, background decorations and a section provider
that gets the layout environment. A section with `orthogonalScrollingBehavior` scrolls sideways in its own
scroll view, with each paging behavior snapping as on iOS (`.groupPagingCentered` starts with the first group
centered), and reports through `visibleItemsInvalidationHandler`.
[List layouts](../../Sources/UIKit/Implemented/Lists/ListConfiguration.swift) (`.list(using:)` and
`NSCollectionLayoutSection.list(using:layoutEnvironment:)`) cover the five appearances, separators, header
and footer modes and swipe-action providers, with
[UICollectionViewListCell](../../Sources/UIKit/Implemented/Lists/UICollectionViewListCell.swift) drawing
[accessories](../../Sources/UIKit/Implemented/Lists/UICellAccessory.swift), indentation, separators and the
[background configuration](../../Sources/UIKit/Implemented/Lists/UIBackgroundConfiguration.swift) for its state.
[Section snapshots](../../Sources/UIKit/Implemented/Lists/DiffableSectionSnapshot.swift) give outlines that expand
from the disclosure accessory (or a header row), with `sectionSnapshotHandlers` and `reorderingHandlers`.
Snapshot changes animate: surviving cells glide to their new places, inserted ones fade in and removed ones
fade out; `applySnapshotUsingReloadData` and `animatingDifferences: false` don't animate.

[Editing](../../Sources/UIKit/Implemented/Lists/UITableView+Editing.swift): a table in editing mode shows delete
or insert controls and reorder handles (from `editingStyleForRowAt`, `canMoveRowAt` and whether the data
source implements `commit` and `moveRowAt`, which UIKit learns by calling them once with no effect: `commit`
with `.none` and `moveRowAt` onto the same row). Rows and list items swipe to show
[contextual actions](../../Sources/UIKit/Implemented/Lists/SwipeActions.swift), with a full swipe performing the
first one; a table whose data source commits gets a Delete action. Collection views move items with
`beginInteractiveMovementForItem(at:)` and friends, the reorder accessory, or (in a
`UICollectionViewController`) a long press. `UITableViewController` and `UICollectionViewController`
([ListViewControllers.swift](../../Sources/UIKit/Implemented/ViewControllers/ListViewControllers.swift)) own their
view, clear the selection on appear, forward `refreshControl` and `setEditing`, and keep the focused field
above the keyboard; like on iOS, subclasses `override` the data source and delegate methods. `editButtonItem`
toggles `setEditing(_:animated:)`. [UIRefreshControl](../../Sources/UIKit/Implemented/Controls/UIRefreshControl.swift)
draws its own spinner and sends `valueChanged` when pulled past its threshold; under a large title, the pull
shows the spinner below the bar rather than stretching the title. Tables show a section index from
`sectionIndexTitles(for:)`, and tables and collection views prefetch the screen ahead in the direction they
scroll (`prefetchDataSource`). `scrollToItem(at:at:animated:)` also scrolls an orthogonal section sideways to
its item, and lands on the item when self-sizing items on the way are still at their estimates.
[Content-unavailable](../../Sources/UIKit/Implemented/Lists/ContentUnavailable.swift) configurations (empty, loading,
search) show in a `UIContentUnavailableView` or over a view controller through
`contentUnavailableConfiguration` and `updateContentUnavailableConfiguration(using:)`.
`HelloUIKit`'s [ListsDemoViewController](../../Examples/HelloUIKit/Sources/HelloUIKit/ListsDemoViewController.swift)
shows a sidebar outline, an inset-grouped list with accessories and swipe actions, an App Store-style layout,
an editing table with pull to refresh and an empty state.

Layouts hear about batch updates (`prepare(forCollectionViewUpdates:)` with `UICollectionViewUpdateItem`s,
then initial and final attributes for appearing and disappearing items), and `setCollectionViewLayout(_:animated:)`
animates. [UICollectionViewTransitionLayout](../../Sources/UIKit/Implemented/Lists/UICollectionViewTransitionLayout.swift)
blends two layouts by `transitionProgress` for `startInteractiveTransition(to:completion:)`. The
`NSDiffableDataSourceSnapshotReference` and `UI…DiffableDataSourceReference` classes
([DiffableDataSourceReference.swift](../../Sources/UIKit/Implemented/Lists/DiffableDataSourceReference.swift)) wrap
the Swift ones.

</details>

## Drag and drop

Drag and drop works inside the app, with lift, previews, drop proposals and spring loading.

<details>
<summary>More about Drag and drop</summary>

[DragDrop](../../Sources/UIKit/Implemented/DragDrop) runs drag and drop inside the app. `UIDragInteraction` lifts
its items after a long press (sooner for a mouse), the previews follow the finger with a count and a "+"
badge for copies, and tapping another draggable view adds its items. `UIDropInteraction` finds the innermost
view that can handle the session and asks it for a `UIDropProposal`, and the drop animates to the delegate's
targeted preview. `NSItemProvider` loads objects and data representations. `UISpringLoadedInteraction`
activates after the drag rests on a view, and buttons, tables and collection views with `isSpringLoaded` get one of their own. Tables and
collection views take `dragDelegate` and `dropDelegate`, with reordering, drop gaps, placeholders and
`dragInteractionEnabled`. Text views and fields drag their selection and take dropped text
([TextDragDrop.swift](../../Sources/UIKit/Implemented/DragDrop/TextDragDrop.swift)): within one view the text moves,
between views it's copied, as on iOS. `UIBandSelectionInteraction` follows a mouse drag.
[DragDropDemoViewController](../../Examples/HelloUIKit/Sources/HelloUIKit/DragDropDemoViewController.swift) shows them
with a page control's timer progress, a slider with ticks and search suggestions.

</details>
