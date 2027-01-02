// ImageRenderer: a SwiftUI view drawn into an image, through the same compositor path as a UIKit snapshot.
import UIKit

/// Draws a view into an image (`cgImage`, `uiImage`) or into a Core Graphics context (`render`).
///
/// Each render lays the content out in a hosting view of its own, outside any window, at its size for
/// `proposedSize`, and draws it the way `UIView.drawHierarchy(in:afterScreenUpdates:)` does. The content is shown
/// once for each render, so its `onAppear` and `onDisappear` run, and images still loading (`AsyncImage`) are
/// drawn as their placeholders, as on iOS.
public final class ImageRenderer<Content: View>: ObservableObject {
    public typealias ObjectWillChangePublisher = PassthroughSubject<Void, Never>

    /// Fires before any setting or the content changes.
    public let objectWillChange = PassthroughSubject<Void, Never>()

    /// The view drawn.
    @MainActor public var content: Content {
        willSet { objectWillChange.send() }
    }

    /// The size offered to the content; `.unspecified` (the default) draws it at its ideal size.
    @MainActor public var proposedSize: ProposedViewSize = .unspecified {
        willSet { objectWillChange.send() }
    }

    /// Pixels per point of the images made: 1 by default.
    @MainActor public var scale: CGFloat = 1 {
        willSet { objectWillChange.send() }
    }

    /// Whether the image is opaque: what the content doesn't cover is black instead of clear.
    @MainActor public var isOpaque = false {
        willSet { objectWillChange.send() }
    }

    /// The working color space. AndroidKit always draws in sRGB.
    @MainActor public var colorMode: ColorRenderingMode = .nonLinear {
        willSet { objectWillChange.send() }
    }

    /// Whether `@Observable` state the content reads notifies the renderer. AndroidKit doesn't observe it: render
    /// again after a change.
    @MainActor public var isObservationEnabled = true

    @MainActor public init(content view: Content) { content = view }

    /// The content drawn at `scale`, or nil when its size is empty or too big.
    @MainActor public var cgImage: CGImage? { makeImage(scale: scale) }

    /// The content drawn at `scale`, as a UIKit image with that scale.
    @MainActor public var uiImage: UIImage? {
        makeImage(scale: scale).map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
    }

    /// Calls `renderer` with the content's size in points and a function that draws the content into a Core
    /// Graphics context, upright in its default (bottom-left origin) coordinates, as for a PDF page. AndroidKit
    /// draws a bitmap made at `rasterizationScale`, not vector commands.
    @MainActor public func render(rasterizationScale: CGFloat = 1, renderer: (CGSize, (CGContext) -> Void) -> Void) {
        let hosting = makeHostingView()
        defer { hosting.host.tearDown() }
        let size = hosting.bounds.size
        let image = draw(hosting, scale: rasterizationScale)
        renderer(size) { context in
            guard let image else { return }
            context.draw(image, in: CGRect(origin: .zero, size: size))
        }
    }

    @MainActor private func makeImage(scale: CGFloat) -> CGImage? {
        let hosting = makeHostingView()
        defer { hosting.host.tearDown() }
        return draw(hosting, scale: scale)
    }

    /// A hosting view of the content, sized and laid out.
    @MainActor private func makeHostingView() -> _UIHostingView<Content> {
        let hosting = _UIHostingView(rootView: content)
        hosting.backgroundColor = .clear
        let size = hosting.host.sizeThatFits(proposedSize)
        hosting.frame = CGRect(origin: .zero, size: CGSize(width: size.width.isFinite ? size.width : 0, height: size.height.isFinite ? size.height : 0))
        hosting.setNeedsLayout()
        hosting.layoutIfNeeded()
        return hosting
    }

    @MainActor private func draw(_ hosting: UIView, scale: CGFloat) -> CGImage? {
        let bounds = hosting.bounds
        guard bounds.width > 0, bounds.height > 0, scale > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = isOpaque
        let opaque = isOpaque
        let image = UIGraphicsImageRenderer(size: bounds.size, format: format).image { context in
            if opaque {
                UIColor.black.setFill()
                context.fill(bounds)
            }
            _ = hosting.drawHierarchy(in: bounds, afterScreenUpdates: true)
        }
        return image.cgImage
    }
}

extension ImageRenderer: Observable {}
