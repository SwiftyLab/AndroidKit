import Foundation
import Testing
import UniformTypeIdentifiers
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct LocalTransferWindowEdgeTests {
        @Test func transferringRawDataTogetherWithTextPreservesBothRepresentations() throws {
            let origin = UIPasteboard.withUniqueName()
            let destination = UIPasteboard.withUniqueName()
            defer {
                UIPasteboard.remove(withName: origin.name)
                UIPasteboard.remove(withName: destination.name)
            }
            let payload = Data([0, 7, 255, 2])
            let type = "example.local.payload"
            origin.items = [[type: payload, UTType.utf8PlainText.identifier: "Fields"]]
            let provider = try #require(origin.itemProviders.first)
            #expect(provider.registeredTypeIdentifiers.contains(type))
            destination.setItemProviders([provider], localOnly: true, expirationDate: nil)
            #expect(destination.string == "Fields")
            #expect(destination.data(forPasteboardType: type) == payload)
            let formatted = NSAttributedString(string: "Line")
            destination.itemProviders = [NSItemProvider(object: formatted)]
            #expect(destination.string == "Line")
        }

        @Test func clearingImagesOrColorsDoesNotLeaveAReadableClip() throws {
            let board = UIPasteboard.withUniqueName()
            defer { UIPasteboard.remove(withName: board.name) }
            #expect(board.colors == nil)
            board.colors = [UIColor.red, UIColor.blue]
            #expect(board.colors?.count == 2)
            board.colors = nil
            #expect(board.items.isEmpty && board.colors == nil)
            let image = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 15)).image { _ in }
            board.image = image
            #expect(board.image?.size == image.size)
            board.images = nil
            #expect(board.image == nil && board.items.isEmpty)
        }

        @Test func aNonURLSearchAndAnAddressExposeOnlyTheirOwnDetectionPatterns() async throws {
            let board = UIPasteboard.withUniqueName()
            defer { UIPasteboard.remove(withName: board.name) }
            board.strings = ["example.org", "blue chairs"]
            let keys: Set<PartialKeyPath<UIPasteboard.DetectedValues>> = [\.probableWebURL, \.probableWebSearch]
            let values = try await board.detectedValues(for: keys, inItemSet: nil)
            try #require(values.count == 2)
            #expect(values[0].probableWebURL == "example.org")
            #expect(values[0].probableWebSearch.isEmpty)
            #expect(values[1].probableWebURL.isEmpty)
            #expect(values[1].probableWebSearch == "blue chairs")
        }

        @Test func exponentLiteralsInVisualFormatBecomeConcreteSizesAndGaps() throws {
            let outer = UIView(frame: CGRect(x: 0, y: 0, width: 240, height: 180))
            let badge = UIView()
            badge.translatesAutoresizingMaskIntoConstraints = false
            outer.addSubview(badge)
            let views = ["badge": badge]
            let x = NSLayoutConstraint.constraints(withVisualFormat: "H:|-1e+1-[badge(4e+1)]", options: [], metrics: nil, views: views)
            let y = NSLayoutConstraint.constraints(withVisualFormat: "V:|-5-[badge(25e-1)]", options: [], metrics: nil, views: views)
            let height = try #require(y.first { $0.firstAttribute == .height })
            #expect(height.constant == 2.5)
            NSLayoutConstraint.activate(x + y)
            outer.layoutIfNeeded()
            #expect(badge.frame.minX == 10 && badge.frame.minY == 5 && badge.frame.width == 40)
            NSLayoutConstraint.deactivate(x + y)
            #expect(outer.constraints.isEmpty)
        }
    }
}
