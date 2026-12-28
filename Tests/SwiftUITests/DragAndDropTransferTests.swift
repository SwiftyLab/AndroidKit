import Foundation
import Testing
import UniformTypeIdentifiers
@testable import SwiftUI
@testable import UIKit

private struct DocumentOperation: DropDelegate {
    var operation: DropOperation
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: operation) }
    func performDrop(info: DropInfo) -> Bool { operation == .move || operation == .copy }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct DragAndDropTransferTests {
    @Test func mountedSourcesDeliverTextInOrderAndBuildPreviewsOnlyWhenRequested() async throws {
        let delivery = AsyncStream<([String], CGPoint)>.makeStream()
        defer { delivery.continuation.finish() }
        let hosted = Hosted(VStack {
            Text("First").draggable("Note A")
            Text("Second").draggable("Note B") { Text("Preview").frame(width: 80, height: 30) }
            Text("Inbox").dropDestination(for: String.self) { values, location in
                delivery.continuation.yield((values, location))
                return true
            }
        })
        await hosted.settle()
        let interactions = hosted.all(UIView.self).flatMap(\.interactions)
        let sources = interactions.compactMap { $0 as? UIDragInteraction }
        try #require(sources.count == 2)
        let target = try #require(interactions.compactMap { $0 as? UIDropInteraction }.first)
        let delegate = try #require(target.delegate)
        let wrapper = try #require(target.view)
        let point = CGPoint(x: 12, y: 5)
        let session = UIKit._DragSession(interaction: sources[0], window: hosted.window,
                                         location: wrapper.convert(point, to: hosted.window))
        defer { session.markEnded() }
        #expect(!delegate.dropInteraction(target, canHandle: session.dropSession))
        for source in sources {
            let items = try #require(source.delegate?.dragInteraction(source, itemsForBeginning: session))
            try #require(items.count == 1)
            session.add(items, from: source.view)
        }
        #expect(session.items.first?.previewProvider == nil)
        let preview = try #require(session.items.last?.previewProvider?())
        #expect(preview.view.bounds.size == CGSize(width: 80, height: 30))
        try #require(delegate.dropInteraction(target, canHandle: session.dropSession))
        delegate.dropInteraction(target, sessionDidEnter: session.dropSession)
        delegate.dropInteraction(target, performDrop: session.dropSession)
        var iterator = delivery.stream.makeAsyncIterator()
        let result = await iterator.next()
        #expect(result?.0 == ["Note A", "Note B"])
        #expect(result?.1 == point)
    }

    @Test func leavingAnAcceptedTargetClearsTheBindingAndDroppingUsesLocalCoordinates() throws {
        let targeted = State(initialValue: false)
        var received: [NSItemProvider] = []
        var landing = CGPoint.zero
        let provider = NSItemProvider(object: "Message" as NSString)
        let hosted = Hosted(VStack {
            Text("Outbox").onDrag { provider }
            Text("Inbox").onDrop(of: [UTType.text], isTargeted: targeted.projectedValue) { providers, point in
                received = providers
                landing = point
                return true
            }
        })
        let interactions = hosted.all(UIView.self).flatMap(\.interactions)
        let drag = try #require(interactions.compactMap { $0 as? UIDragInteraction }.first)
        let target = try #require(interactions.compactMap { $0 as? UIDropInteraction }.first)
        let wrapper = try #require(target.view)
        let point = CGPoint(x: 5, y: 8)
        let session = UIKit._DragSession(interaction: drag, window: hosted.window, location: wrapper.convert(point, to: hosted.window))
        defer { session.markEnded() }
        session.add([UIDragItem(itemProvider: provider), UIDragItem(itemProvider: NSItemProvider())], from: drag.view)
        let delegate = try #require(target.delegate)
        delegate.dropInteraction(target, sessionDidEnter: session.dropSession)
        #expect(targeted.wrappedValue)
        delegate.dropInteraction(target, sessionDidExit: session.dropSession)
        #expect(!targeted.wrappedValue && received.isEmpty)
        delegate.dropInteraction(target, sessionDidEnter: session.dropSession)
        delegate.dropInteraction(target, performDrop: session.dropSession)
        #expect(!targeted.wrappedValue && received.count == 1 && received.first === provider)
        #expect(landing == point)
        let operations: [(DropOperation, UIDropOperation)] = [(.copy, .copy), (.move, .move), (.forbidden, .forbidden), (.cancel, .cancel)]
        for (operation, expected) in operations {
            let destination = Hosted(Text("Target").onDrop(of: [UTType.text], delegate: DocumentOperation(operation: operation)))
            let interaction = try #require(destination.all(UIView.self).flatMap(\.interactions).compactMap { $0 as? UIDropInteraction }.first)
            let proposal = interaction.delegate?.dropInteraction(interaction, sessionDidUpdate: session.dropSession)
            #expect(proposal?.operation == expected)
        }
    }

    @Test func textCanBeImportedUsingEitherAContentTypeOrTheFileExtension() async throws {
        let message = "Weather • 21°C"
        let bytes = try await message.exported(as: .text)
        #expect(String.exportedContentTypes().contains(.utf8PlainText))
        #expect(try await String(importing: bytes, contentType: nil) == message)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: file) }
        try bytes.write(to: file)
        let received = ReceivedTransferredFile(file: file, isOriginalFile: false)
        #expect(!received.isOriginalFile)
        #expect(try await String(importing: received.file, contentType: nil) == message)
        await #expect(throws: (any Error).self) {
            _ = try await String(importing: bytes, contentType: .png)
        }
    }
}
}
