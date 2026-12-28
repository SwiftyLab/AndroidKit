import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Rasterizer
import Testing
import UIKitPlatform
import UniformTypeIdentifiers
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct ShareLinkAndImageLoadingTests {
    @Test func bothImageInitializersLoadFromTheSameLocalFile() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let bytes = Data([7])
        try bytes.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let platform = HeadlessPlatform()
        platform.imageDecoder = { Bitmap(width: Int($0[0]), height: 1) }
        let hosted = Hosted(HStack {
            AsyncImage(url: file)
            AsyncImage(request: URLRequest(url: file))
        }, platform: platform)
        await hosted.settle(until: { hosted.all(UIImageView.self).compactMap(\.image).count == 2 })
        let images = hosted.all(UIImageView.self).compactMap(\.image)
        try #require(images.count == 2)
        #expect(images.allSatisfy { $0.size.width == 7 })
        #expect(Image(uiImage: images[0]) == Image(uiImage: images[0]))
        #expect(Image(uiImage: images[0]) != Image(uiImage: images[1]))
        let preview = _ImageView(image: images[0])
        #expect(!preview.isUserInteractionEnabled && preview.image === images[0])
        let font = UIFont.systemFont(ofSize: 17)
        #expect(Set([Font(font), Font(font)]).count == 1)
    }

    @Test func exportAndImportAPreviewLinkThroughBothTransferFormats() async throws {
        let address = try #require(URL(string: "https://example.org/preview?id=17"))
        let bytes = try await address.exported(as: .url)
        let plain = try await address.exported(as: .utf8PlainText)
        #expect(bytes == plain)
        let restored = try await URL(importing: bytes, contentType: .url)
        #expect(restored == address)
        let data = try await bytes.exported(as: .data)
        let raw = try await Data(importing: data, contentType: .data)
        #expect(raw == bytes)
        #expect(URL.exportedContentTypes(visibility: .ownProcess).isEmpty)
        let source = _SubjectActivityItem(item: restored, subject: "Preview")
        let controller = UIActivityViewController(activityItems: [source], applicationActivities: nil)
        let preview = source.activityViewControllerPlaceholderItem(controller)
        let selected = source.activityViewController(controller, itemForActivityType: nil)
        #expect(preview as? URL == address)
        #expect(selected as? URL == address)
        #expect(source.activityViewController(controller, subjectForActivityType: nil) == "Preview")
    }

    @Test func styleOpacityAffectsEveryStopWithoutChangingTheOriginalGradient() throws {
        let gradient = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
        let style = _OpacityStyle(base: AnyShapeStyle(gradient), opacity: 0.5)
        // SameValue only coalesces writes when it can establish equality.
        // Color is Equatable, while LinearGradient holds nontrivial stop storage.
        let solid = _OpacityStyle(base: AnyShapeStyle(Color.red), opacity: 0.5)
        #expect(solid._isSame(as: solid))
        #expect(!solid._isSame(as: _OpacityStyle(base: solid.base, opacity: 1)))
        #expect(!style._isSame(as: gradient))
        let environment = EnvironmentValues()
        guard case let .gradient(colors, _, _, _, _) = style.resolveStyle(in: environment) else {
            Issue.record("Expected a gradient")
            return
        }
        #expect(colors.map { $0.cgColor.alpha } == [0.5, 0.5])
        #expect(gradient._resolve(in: environment).color.cgColor.alpha == 1)
        let empty = LinearGradient(colors: [], startPoint: .leading, endPoint: .trailing)
        #expect(empty._resolve(in: environment).color.cgColor.alpha == 0)
        let host = Hosted(HStack {
            AngularGradient(colors: [.red, .blue], center: .center)
            EllipticalGradient(colors: [.red, .blue])
        })
        host.controller._layoutNow()
        #expect(host.shapeFrames().count == 2)
    }

    @Test func primitiveButtonStylePreservesLabelAndTriggerAfterReplacingTheEnvironment() async throws {
        var taps = 0
        let config = PrimitiveButtonStyleConfiguration(role: nil, label: .init(view: Text("Share")), action: { taps += 1 })
        let style = AnyPrimitiveButtonStyle(PlainButtonStyle())
        #expect(style._isSame(as: AnyPrimitiveButtonStyle(PlainButtonStyle())))
        #expect(!style._isSame(as: AnyPrimitiveButtonStyle(DefaultButtonStyle())))
        let content = AnyView(any: style.makeBody(config))
        let env = EnvironmentValues()
        #expect(env._refresh == nil)
        let host = Hosted(content._replacingEnvironment(env))
        #expect(host.texts == ["Share"])
        await host.tap(text: "Share")
        #expect(taps == 1)
    }
}
}

extension SwiftUISharedStateTests.ShareLinkAndImageLoadingTests {
    @Test func collapsedTemplateLeavesTheCanvasReadyForTheNextDraw() {
        let canvas = CGContext(bitmap: Bitmap(width: 6, height: 6))
        let context = GraphicsContext(cgContext: canvas, environment: EnvironmentValues())
        let bounds = CGRect(x: 0, y: 0, width: 6, height: 6)
        let placeholder = CGImage(bitmap: Bitmap(width: 0, height: 1))
        let image = UIImage(cgImage: placeholder).withRenderingMode(.alwaysTemplate)
        var resolved = context.resolve(Image(uiImage: image))
        resolved.shading = .color(.red)
        #expect(resolved.isTemplate && resolved.cgImage?.width == 0)
        context.draw(resolved, in: bounds)
        #expect(canvas.bitmap.pixels.allSatisfy { $0 == 0 })
        context.fill(SwiftUI.Path(bounds), with: .color(.blue))
        #expect(canvas.bitmap.pixels.contains(255))
    }
}
