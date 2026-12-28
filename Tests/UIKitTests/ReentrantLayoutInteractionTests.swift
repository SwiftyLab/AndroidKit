import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct ReentrantLayoutInteractionTests {
        private final class SizingView: UIView {
            var onMeasure: (() -> Void)?
            override var intrinsicContentSize: CGSize {
                let callback = onMeasure
                onMeasure = nil
                callback?()
                return CGSize(width: 72, height: 32)
            }
        }

        @Test func removingAScrollRowAndItsGuideDuringMeasurementRetiresTheOldConstraints() throws {
            let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            let heading = SizingView()
            let row = UIView()
            let guide = UILayoutGuide()
            for child in [heading, row] {
                child.translatesAutoresizingMaskIntoConstraints = false
                scroll.addSubview(child)
            }
            row.addLayoutGuide(guide)
            let anchor = heading.leftAnchor.constraint(equalTo: scroll.leftAnchor, constant: 12)
            let top = heading.topAnchor.constraint(equalTo: scroll.topAnchor, constant: 8)
            let rowEdge = row.leftAnchor.constraint(equalTo: scroll.leftAnchor)
            let guideEdge = guide.topAnchor.constraint(equalTo: scroll.topAnchor)
            let constraints = [anchor, top, rowEdge, guideEdge]
            NSLayoutConstraint.activate(constraints)
            defer { NSLayoutConstraint.deactivate(constraints) }
            // Measurement happens after the solver has collected the row and its guide.
            heading.onMeasure = {
                row.removeLayoutGuide(guide)
                row.removeFromSuperview()
            }
            let engine = _LayoutEngine(root: scroll)
            engine.update()
            #expect(row.superview == nil && guide.owningView == nil)
            #expect(!rowEdge.isActive && !guideEdge.isActive)
            #expect(anchor.isActive && top.isActive)
            engine.update()
            #expect(guide._solvedFrame == nil)
            let frame = try #require(heading._alState.solvedFrame)
            #expect(frame.size == CGSize(width: 72, height: 32))
            #expect(frame.minX == 12 && frame.minY == 8)
        }

        private final class MarginReader: UIView {
            var discarded = false
            override func frame(forAlignmentRect alignmentRect: CGRect) -> CGRect {
                // Simulate a layout invalidation between the margin read and alignment correction.
                if !discarded, _alState.usedMargins != nil {
                    _alState.usedMargins = nil
                    discarded = true
                }
                return super.frame(forAlignmentRect: alignmentRect)
            }
        }

        @Test func preservedMarginsSurviveAnEvictedMeasurementDuringAlignment() throws {
            let root = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
            root.layoutMargins = UIEdgeInsets(top: 0, left: 24, bottom: 0, right: 24)
            let panel = MarginReader()
            panel.translatesAutoresizingMaskIntoConstraints = false
            panel.layoutMargins = .zero
            panel.preservesSuperviewLayoutMargins = true
            root.addSubview(panel)
            let title = UIView()
            title.translatesAutoresizingMaskIntoConstraints = false
            panel.addSubview(title)
            let constraints = [
                panel.leftAnchor.constraint(equalTo: root.leftAnchor, constant: 4),
                panel.rightAnchor.constraint(equalTo: root.rightAnchor, constant: -4),
                panel.topAnchor.constraint(equalTo: root.topAnchor),
                panel.heightAnchor.constraint(equalToConstant: 80),
                title.leftAnchor.constraint(equalTo: panel.layoutMarginsGuide.leftAnchor),
                title.rightAnchor.constraint(equalTo: panel.layoutMarginsGuide.rightAnchor),
                title.topAnchor.constraint(equalTo: panel.topAnchor),
                title.heightAnchor.constraint(equalToConstant: 32)
            ]
            NSLayoutConstraint.activate(constraints)
            defer { NSLayoutConstraint.deactivate(constraints) }
            _LayoutEngine(root: root).update()
            #expect(panel.discarded)
            let frame = try #require(title._alState.solvedFrame)
            #expect(frame.minX == 20 && frame.width == 272)
        }

        private final class RefreshingSection: NSCollectionLayoutSection {
            var onBehaviorRead: (() -> Void)?
            override var orthogonalScrollingBehavior: UICollectionLayoutSectionOrthogonalScrollingBehavior {
                get {
                    let callback = onBehaviorRead
                    onBehaviorRead = nil
                    callback?()
                    return super.orthogonalScrollingBehavior
                }
                set { super.orthogonalScrollingBehavior = newValue }
            }
        }

        @Test func invalidatedGroupMeasurementsLeaveScrollingFreeUntilSectionsAreMeasuredAgain() throws {
            let size = NSCollectionLayoutSize(widthDimension: .absolute(100), heightDimension: .absolute(60))
            let item = NSCollectionLayoutItem(layoutSize: size)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
            let section = RefreshingSection(_group: group)
            section.orthogonalScrollingBehavior = .continuousGroupLeadingBoundary
            let layout = UICollectionViewCompositionalLayout(section: section)
            let view = UICollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 180), collectionViewLayout: layout)
            let model = ListGridModel([10])
            defer {
                section.onBehaviorRead = nil
                withExtendedLifetime((model, view)) {}
            }
            view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            view.dataSource = model
            view._prepareIfNeeded()
            let band = try #require(layout._sections.first)
            try #require(band.groupSpans.count == 10)
            @MainActor func snap() -> CGFloat {
                layout._orthogonalTarget(section: 0, proposed: 224, current: 190, start: 100,
                                         velocity: 0, visibleLength: view.bounds.width)
            }
            #expect(snap() == 200)
            section.onBehaviorRead = { band.groupSpans.removeAll() }
            #expect(snap() == 224)
            #expect(band.groupSpans.isEmpty)
            layout.prepare()
            #expect(snap() == 200)
        }
    }
}
