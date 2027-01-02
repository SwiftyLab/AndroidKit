import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct RestoredContentStateTests {
        init() { useTestFonts() }

        @Test func losingOnePagingOffsetRestoresOnlyThatSectionsCenteredFirstItem() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 250))
            window.isHidden = false
            defer { window.isHidden = true }
            let model = ListGridModel([8, 8])
            var reported: [Int: CGPoint] = [:]
            let layout = UICollectionViewCompositionalLayout { index, _ in
                let size = NSCollectionLayoutSize(widthDimension: .absolute(120), heightDimension: .absolute(80))
                let item = NSCollectionLayoutItem(layoutSize: size)
                let section = NSCollectionLayoutSection(group: .horizontal(layoutSize: size, subitems: [item]))
                section.orthogonalScrollingBehavior = .groupPagingCentered
                section.visibleItemsInvalidationHandler = { _, offset, _ in reported[index] = offset }
                return section
            }
            let collection = UICollectionView(frame: window.bounds, collectionViewLayout: layout)
            collection.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
            collection.dataSource = model
            window.addSubview(collection)
            collection.reloadData()
            window.layoutIfNeeded()
            let first = try #require(collection._orthogonalScrollers[0])
            let second = try #require(collection._orthogonalScrollers[1])
            first.contentOffset = CGPoint(x: 140, y: 0)
            second.contentOffset = CGPoint(x: 260, y: 0)
            #expect(layout._orthogonalOffsets[0] == 140 && layout._orthogonalOffsets[1] == 260)

            // Restore a partial offset cache without rebuilding the measured group spans.
            layout._orthogonalOffsets.removeValue(forKey: 0)
            reported.removeAll()
            let attributes = try #require(layout.layoutAttributesForElements(in: collection.bounds))
            let leading = try #require(attributes.first { $0.indexPath == IndexPath(item: 0, section: 0) })
            #expect(leading.frame.midX == collection.bounds.midX)
            #expect(reported[0] == CGPoint(x: -100, y: 0))
            #expect(reported[1] == CGPoint(x: 260, y: 0))
            collection._updateOrthogonalScrollers()
            #expect(first.contentOffset.x == -100)
            #expect(second.contentOffset.x == 260)
            #expect(model.counts == [8, 8])
        }

        @Test func internalListOverridesDoNotChangeAConfigurationsCacheKey() {
            struct Key: Hashable {
                var content: UIListContentConfiguration
                @_NotCompared var lastMeasuredWidth: CGFloat
            }
            var row = UIListContentConfiguration.cell()
            row.text = "Trail"
            let original = Key(content: row, lastMeasuredWidth: 240)
            var changed = original
            changed.lastMeasuredWidth = 320
            changed.content.imageToTextPadding = row.imageToTextPadding
            #expect(changed == original)
            let cache = [original: "row"]
            #expect(cache[changed] == "row")
            changed.content.text = "Bridge"
            #expect(cache[changed] == nil)
        }

        @Test func abandonedPDFResourceLeavesAValidNullObjectAndCrossReference() throws {
            let writer = _PDFWriter(bounds: CGRect(x: 0, y: 0, width: 240, height: 100), info: [:])
            let image = writer.reserve()
            let context = writer.beginPage(bounds: nil)
            context.fill(CGRect(x: 8, y: 8, width: 22, height: 12))
            writer.endPage()
            let bytes = writer.finish()
            let marker = Data("\(image) 0 obj\nnull\nendobj\n".utf8)
            let record = try #require(bytes.range(of: marker))
            let xref = try #require(bytes.range(of: Data("\nxref\n".utf8)))
            let entries = String(decoding: bytes[xref.upperBound...], as: UTF8.self).split(separator: "\n")
            try #require(entries.count > image + 1)
            let position = try #require(entries[image + 1].split(separator: " ").first.flatMap { Int($0) })
            #expect(position == record.lowerBound)
            #expect(bytes.range(of: Data("/Count 1".utf8)) != nil)
        }
    }
}

extension SharedStateTests.RestoredContentStateTests {
    private final class Transfer: NSObject, UIDragInteractionDelegate, UIDropInteractionDelegate {
        var received: [UIDragItem] = []
        var proposedView: UIView?
        var center: CGPoint?
        func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
            [UIDragItem(itemProvider: NSItemProvider(object: "Trail" as NSString))]
        }
        func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
            UIDropProposal(operation: .copy)
        }
        func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
            received = session.items
        }
        func dropInteraction(_ interaction: UIDropInteraction, previewForDropping item: UIDragItem,
                             withDefault preview: UITargetedDragPreview) -> UITargetedDragPreview? {
            proposedView = preview.view
            center = preview.target.center
            return nil
        }
    }

    @Test func restoredDragCanDropUsingOnlyTheOverlaySnapshot() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 570))
        window.isHidden = false
        defer { window.isHidden = true }
        let card = UIView(frame: CGRect(x: 20, y: 40, width: 80, height: 50))
        let tray = UIView(frame: CGRect(x: 100, y: 240, width: 160, height: 130))
        window.addSubview(card)
        window.addSubview(tray)
        let transfer = Transfer()
        let drag = UIDragInteraction(delegate: transfer)
        card.addInteraction(drag)
        tray.addInteraction(UIDropInteraction(delegate: transfer))
        let session = _DragSession(interaction: drag, window: window, location: card.center)
        let item = try #require(transfer.dragInteraction(drag, itemsForBeginning: session).first)
        session.add([item], from: card)
        session.overlay.install(in: window)
        session.overlay.addLifted(item, preview: UITargetedDragPreview(view: card), window: window)
        session.didBegin = true
        session.overlay.follow(tray.center)
        let snapshot = try #require(session.overlay.view(for: item))
        let center = snapshot.center
        #expect(item._liftedPreview == nil)
        UIView.performWithoutAnimation { _DragController.end(session, at: tray.center) }
        #expect(session.isEnded && transfer.received.first === item)
        #expect(transfer.proposedView === snapshot && transfer.center == center)
    }
}

extension SharedStateTests.RestoredContentStateTests {
    private final class WithdrawingCellStyle: NSParagraphStyle {
        var pending: NSTextTableBlock?
        override var textBlocks: [NSTextBlock] {
            guard let pending else { return [] }
            self.pending = nil
            return [pending]
        }
    }

    @Test func disappearingTableCellStyleFallsBackToFirstColumnWithoutLosingTheParagraph() throws {
        let style = WithdrawingCellStyle()
        let table = NSTextTable()
        table.numberOfColumns = 2
        let cell = NSTextTableBlock(table: table, startingRow: 0, rowSpan: 1, startingColumn: 1, columnSpan: 1)
        let text = NSAttributedString(string: "Gate", attributes: [.paragraphStyle: style])
        let container = NSTextContainer(size: CGSize(width: 320, height: 120))
        style.pending = cell
        let layout = _Typesetter(text: text, containers: [container], settings: _TKSettings(), layoutManager: nil).run()
        #expect(style.pending == nil)
        #expect(layout.firstUnlaid == text.length)
        #expect(layout.decorations.count == 2)
        let region = try #require(layout.decorations.last)
        #expect(region.frame.minX == 0 && region.frame.width == 160)
        let line = try #require(layout.lines.first)
        #expect(line.range == NSRange(location: 0, length: text.length))
        #expect(line.usedRect.maxX <= region.frame.maxX)
    }

    @Test func copyingPlainLinesBetweenContainersDropsNeitherTheTextNorTheTruncationFlag() throws {
        let text = NSAttributedString(string: "Heading\nDetails")
        let container = NSTextContainer(size: CGSize(width: 240, height: 180))
        var layout = _Typesetter(text: text, containers: [container], settings: _TKSettings(), layoutManager: nil).run()
        try #require(layout.lines.count == 2)
        let heading = layout.lines[0]
        let details = layout.lines[1]
        layout.lines[1] = _TKLine(range: details.range, rect: details.rect, usedRect: details.usedRect, container: 1,
                                  line: details.line, runChars: details.runChars)
        let title = _Text.block(from: layout, container: 0, textLength: text.length)
        let body = _Text.block(from: layout, container: 1, textLength: text.length)
        #expect(title.layout.lines.map(\.utf16Range) == [heading.line.utf16Range])
        #expect(body.layout.lines.map(\.utf16Range) == [details.line.utf16Range])
        #expect(body.attachments.isEmpty && !body.isTruncated)
        #expect(body.layout.lines.first?.runs.count == details.line.runs.count)
        layout.firstUnlaid = details.range.location
        #expect(_Text.block(from: layout, container: 0, textLength: text.length).isTruncated)
    }

    @Test func emptyAnimationTrackHoldsItsInitialOpacityUntilUpdatesArrive() {
        let recorder = _UIKeyframeRecorder()
        let layer = UIView().layer
        let track = _UIKeyframeRecorder.Track(layer: layer, key: "opacity", initial: 0.75)
        let unchanged = _UIKeyframeRecorder.keyframes(track)
        #expect(unchanged.times.map(\.doubleValue) == [0, 1])
        #expect(unchanged.values.compactMap { $0 as? Double } == [0.75, 0.75])
        recorder.tracks = [track]
        recorder.current = (0.25, 0.5)
        recorder.record(layer, "opacity", 0.75, 0.25)
        #expect(recorder.tracks.count == 1)
        let faded = _UIKeyframeRecorder.keyframes(recorder.tracks[0])
        #expect(faded.times.map(\.doubleValue) == [0, 0.25, 0.75, 1])
        #expect(faded.values.compactMap { $0 as? Double } == [0.75, 0.75, 0.25, 0.25])
    }
}
