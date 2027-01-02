import Foundation
import Testing
import UniformTypeIdentifiers
@testable import SwiftUI
@testable import UIKit

private struct Draft: Transferable, Equatable {
    let name: String
    static var transferRepresentation: some TransferRepresentation {
        DraftRepresentation(type: .utf8PlainText).suggestedFileName { $0.name + ".txt" }.visibility(.ownProcess)
        DraftRepresentation(type: .plainText)
        DraftRepresentation(type: .data)
    }
}

private struct DraftRepresentation: TransferRepresentation, _TransferEntryProviding {
    typealias Item = Draft
    typealias Body = Never
    let type: UTType

    func _transferEntries() -> [Any] {
        [_TransferEntry<Draft>(contentType: type, export: { Data($0.name.utf8) },
                               importData: { Draft(name: String(decoding: $0, as: UTF8.self)) })]
    }
}

private struct WordDrop: DropDelegate {
    func performDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [UTType.text.identifier])
    }
}

@Suite struct TransferBatchJourneyTests {
    @Test func exportingDraftUsesNamedTemporaryFileAndReimportsItsContents() async throws {
        let draft = Draft(name: "April")
        #expect(draft.exportedContentTypes(.ownProcess) == [.utf8PlainText])
        #expect(draft.importedContentTypes() == [.utf8PlainText, .plainText, .data])
        let file = try await draft.withExportedFile(contentType: .utf8PlainText) { url in
            let sent = SentTransferredFile(url, allowAccessingOriginalFile: true)
            #expect(sent.allowAccessingOriginalFile && sent.file.lastPathComponent == "April.txt")
            let restored = try await Draft(importing: sent.file, contentType: .utf8PlainText)
            #expect(restored == draft)
            return sent.file
        }
        #expect(!FileManager.default.fileExists(atPath: file.path))
        let title = AttributedString("Café")
        let data = try await title.exported(as: .utf8PlainText)
        let copy = try await AttributedString(importing: data, contentType: .utf8PlainText)
        #expect(copy == title)
    }

    @Test func builderPreservesOrderedRepresentationsWithOverlappingTypes() {
        typealias Builder = TransferRepresentationBuilder<Draft>
        let a = DraftRepresentation(type: .utf8PlainText)
        let b = DraftRepresentation(type: .plainText)
        let c = DraftRepresentation(type: .data)
        let groups = [
            _TransferEntries.of(Builder.buildBlock(a,b,c,a)),
            _TransferEntries.of(Builder.buildBlock(a,b,c,a,b)),
            _TransferEntries.of(Builder.buildBlock(a,b,c,a,b,c)),
            _TransferEntries.of(Builder.buildBlock(a,b,c,a,b,c,a)),
            _TransferEntries.of(Builder.buildBlock(a,b,c,a,b,c,a,b)),
            _TransferEntries.of(Builder.buildBlock(a,b,c,a,b,c,a,b,c)),
            _TransferEntries.of(Builder.buildBlock(a,b,c,a,b,c,a,b,c,a))
        ]
        for (offset, entries) in groups.enumerated() {
            let expected = (0..<(offset + 4)).map { [a.type, b.type, c.type][$0 % 3] }
            #expect(entries.map(\.contentType) == expected)
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ShareAndDropJourneyTests {
    @Test func shareLinksUseLocalizedLabelsAndTheirFirstPreview() {
        let title = LocalizedStringResource("Document")
        let key = LocalizedStringKey("Document")
        let text = Text("Document")
        let image = Data([1, 2]), icon = Data([3])
        let both = [SharePreview(title, image: image, icon: icon), SharePreview(text, image: image, icon: icon),
                    SharePreview(key, image: image, icon: icon)]
        let icons = [SharePreview(title, icon: icon), SharePreview(text, icon: icon), SharePreview(key, icon: icon)]
        let images = [SharePreview(title, image: image), SharePreview(text, image: image)]
        let plain = [SharePreview(title), SharePreview(text)]
        #expect(both.allSatisfy { $0.icon == icon && $0.image == image })
        #expect(icons.allSatisfy { $0.icon == icon && $0.image == nil })
        #expect(images.allSatisfy { $0.image == image && $0.icon == nil })
        #expect(plain.allSatisfy { $0.title.plainString(in: EnvironmentValues()) == "Document" })
        let files = ["First", "Second"]
        var previews: [String] = []
        let hosted = Hosted(VStack {
            ShareLink(LocalizedStringResource("Print"), items: files, preview: { _ in both[0] })
            ShareLink(Text("Forward"), items: files, preview: { _ in images[0] })
            ShareLink(LocalizedStringKey("Export"), items: files, preview: { _ in icons[0] })
            ShareLink(items: files, preview: { _ in plain[0] })
            ShareLink(items: files, preview: { name in
                previews.append(name)
                return SharePreview(Text(name))
            }) { Text("Send") }
        })
        for label in ["Print", "Forward", "Export", "Share", "Send"] {
            #expect(hosted.texts.contains(label))
        }
        #expect(Set(previews) == ["First"])
    }

    @Test func stringTypeIdentifiersSelectOnlyTextProviders() {
        let provider = NSItemProvider(object: "Draft" as NSString)
        let info = DropInfo(location: CGPoint(x: 2, y: 5), providers: [provider])
        let delegate = WordDrop()
        delegate.dropEntered(info: info)
        #expect(delegate.performDrop(info: info))
        #expect(info.itemProviders(for: [UTType.text.identifier]).first === provider)
        #expect(!info.hasItemsConforming(to: [UTType.image.identifier]))
        delegate.dropExited(info: info)
        let proposal = DropProposal(withinApplication: .move, outsideApplication: .copy)
        #expect(proposal.operationOutsideApplication == .copy && proposal.operation == .move)
    }

    @Test func mountedSourcesAndDestinationsInstallUIKitInteractions() async {
        let types = [UTType.plainText.identifier]
        let hosted = Hosted(VStack {
            Text("File").onDrag({ NSItemProvider(object: "File" as NSString) }) { Text("Preview") }
            Text("Folder").draggable("Folder")
            Text("Note").draggable("Note") { Text("Preview") }
            Text("Inbox").onDrop(of: types, delegate: WordDrop())
            Text("Outbox").onDrop(of: types, isTargeted: nil) { !$0.isEmpty }
            Text("Files").onDrop(of: types, isTargeted: nil) { items, point in !items.isEmpty && point.x >= 0 }
            Text("Documents").dropDestination(for: String.self, action: { values, _ in !values.isEmpty })
        })
        await hosted.settle()
        let interactions = hosted.all(UIView.self).flatMap(\.interactions)
        #expect(interactions.compactMap { $0 as? UIDragInteraction }.count == 3)
        #expect(interactions.compactMap { $0 as? UIDropInteraction }.count == 4)
    }
}
}
