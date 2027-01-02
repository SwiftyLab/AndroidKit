import Compositor
import Foundation
import Rasterizer
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
/// What visual effect views, glass buttons and segmented controls draw, rendered by the software compositor.
@MainActor @Suite struct GlassAndSegmentRenderingTests {
    private typealias Pixel = (r: Int, g: Int, b: Int, a: Int)

    /// Runs `body` in a visible light window of `theme`.
    private func withWindow(_ theme: UITheme = .iOS, _ body: @MainActor (UIWindow) throws -> Void) rethrows {
        let app = UIApplication._shared ?? UIApplication(), savedShared = UIApplication._shared, windows = app._windows
        UIApplication._shared = app
        let savedTheme = UITheme.current
        UITheme.current = theme
        defer {
            UITheme.current = savedTheme
            app._windows = windows
            UIApplication._shared = savedShared
            _Appearance._reset()
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        window.overrideUserInterfaceStyle = .light
        window.backgroundColor = .white
        window.makeKeyAndVisible()
        _TraitChanges.updateAll(fallback: nil)
        try body(window)
    }

    /// Renders `view`'s layer tree at scale 1 over white.
    private func render(_ view: UIView) throws -> Bitmap {
        view.layoutIfNeeded()
        // Draws what draws itself (labels' text) before the compositor takes the tree.
        func display(_ layer: CALayer) {
            layer.displayIfNeeded()
            for sublayer in layer.sublayers ?? [] { display(sublayer) }
        }
        display(view.layer)
        let node = try #require(view.layer._renderNode(at: CACurrentMediaTime() + 5))
        var root = RenderNode()
        root.bounds = SIMD4(0, 0, Float(view.bounds.width), Float(view.bounds.height))
        var child = node
        child.transform = .identity
        root.children = [child]
        let items = DrawList.make(root, scale: 1, viewport: SIMD2(Float(view.bounds.width), Float(view.bounds.height)))
        var bitmap = Bitmap(width: Int(view.bounds.width), height: Int(view.bounds.height))
        SoftwareRenderer().render(items, into: &bitmap, clear: Color(r: 1, g: 1, b: 1, a: 1))
        return bitmap
    }

    private func pixel(_ b: Bitmap, _ x: Int, _ y: Int) -> Pixel {
        let i = (y * b.width + x) * 4
        return (Int(b.pixels[i]), Int(b.pixels[i + 1]), Int(b.pixels[i + 2]), Int(b.pixels[i + 3]))
    }

    // MARK: Segmented controls in cells

    /// Title attributes with only a font, as an app sets them on the appearance proxy.
    private func setFontOnlyTitleAttributes() {
        UISegmentedControl.appearance().setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 12)], for: .normal)
        UISegmentedControl.appearance().setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 12)], for: .disabled)
        UISegmentedControl.appearance().setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 12, weight: .medium)], for: .highlighted)
    }

    /// The track (tertiarySystemFill over white is 239) in the control's unselected segments, and its titles.
    private func expectTrackAndTitles(_ bitmap: Bitmap, _ control: UISegmentedControl, in cell: UIView) throws {
        let frame = control.convert(control.bounds, to: cell)
        let segment = frame.width / CGFloat(control.numberOfSegments)
        // Between the second segment's title and its end, on the track.
        let track = pixel(bitmap, Int(frame.minX + segment * 2 - 6), Int(frame.midY))
        #expect(abs(track.r - 239) <= 2 && abs(track.b - 240) <= 3, "\(track)")
        // Each segment's title is in the label color and the appearance's font, over the track (Linux has no
        // fonts to draw the glyphs with, so the labels' text is checked instead of their pixels).
        let label = UIColor.label.resolvedColor(with: control.traitCollection)
        let titles = control.subviews.compactMap { $0 as? UILabel }
        #expect(titles.count == control.numberOfSegments)
        for title in titles {
            let attributes = title.attributedText.map { $0.attributes(at: 0, effectiveRange: nil) } ?? [:]
            #expect((attributes[.foregroundColor] as? UIColor) == label)
            #expect((attributes[.font] as? UIFont)?.pointSize == 12)
            #expect(!title.isHidden && title.alpha == 1 && title.frame.width > 0)
        }
        // The cell's background is drawn below the control: its layer comes before the one holding the control.
        func holds(_ layer: CALayer) -> Bool {
            var l: CALayer? = control.layer
            while let current = l { if current === layer { return true }; l = current.superlayer }
            return false
        }
        let order = cell.layer.sublayers ?? []
        let content = try #require(order.firstIndex(where: holds))
        for view in cell.subviews where String(describing: type(of: view)).contains("Background") {
            #expect(try #require(order.firstIndex { $0 === view.layer }) < content)
        }
    }

    /// In a list cell whose background configuration is white, the iOS theme's control draws its track and titles.
    @Test func segmentedControlDrawsInAListCell() throws {
        try withWindow { window in
            setFontOnlyTitleAttributes()
            let cell = UICollectionViewListCell(frame: CGRect(x: 0, y: 0, width: 360, height: 60))
            var background = UIBackgroundConfiguration.listCell()
            background.backgroundColor = .white
            cell.backgroundConfiguration = background
            let control = UISegmentedControl(items: ["One", "Two", "Three", "Four"])
            control.selectedSegmentIndex = 0
            control.frame = CGRect(x: 10, y: 14, width: 340, height: 32)
            cell.contentView.addSubview(control)
            window.addSubview(cell)
            window.layoutIfNeeded()
            try expectTrackAndTitles(try render(cell), control, in: cell)
        }
    }

    /// iOS 26's segmented control is a capsule with a capsule selection and no dividers (measured on an iOS 27
    /// simulator); `iOSCompatible` keeps the rounded rectangle and the dividers.
    @Test(arguments: [true, false]) func segmentedControlShape(glass: Bool) throws {
        try withWindow(glass ? .iOS : .iOSCompatible) { window in
            let host = UIView(frame: CGRect(x: 0, y: 0, width: 360, height: 60))
            host.backgroundColor = .white
            let control = UISegmentedControl(items: ["One", "Two", "Three", "Four"])
            control.selectedSegmentIndex = 0
            control.frame = CGRect(x: 10, y: 14, width: 340, height: 32)
            host.addSubview(control)
            window.addSubview(host)
            window.layoutIfNeeded()
            let bitmap = try render(host)
            // 3 points in from the top left corner: outside a capsule (radius 16), on a radius-9 track.
            let corner = pixel(bitmap, 13, 17)
            #expect((corner.r == 255) == glass, "\(corner)")
            // Where the second and third segments meet (neither selected), a divider or the track.
            let between = pixel(bitmap, 180, 30), track = pixel(bitmap, 180, 18)
            #expect((between == track) == glass, "\(between) \(track)")
        }
    }

    /// The same in a table view cell, with segments inserted and titled afterwards and Auto Layout: the background
    /// configuration's view goes behind the content in the layer tree too.
    @Test func segmentedControlDrawsInATableCell() throws {
        try withWindow { window in
            setFontOnlyTitleAttributes()
            let cell = UITableViewCell(style: .default, reuseIdentifier: "cell")
            var background = UIBackgroundConfiguration.clear()
            background.backgroundColor = .white
            cell.backgroundConfiguration = background
            let control = UISegmentedControl(frame: .zero)
            cell.contentView.addSubview(control)
            control.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                control.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16),
                control.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16),
                control.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
                control.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor),
                control.heightAnchor.constraint(equalToConstant: 30),
            ])
            for _ in 0..<4 { control.insertSegment(withTitle: nil, at: 0, animated: false) }
            for (i, title) in ["One", "Two", "Three", "Four"].enumerated() { control.setTitle(title, forSegmentAt: i) }
            control.selectedSegmentIndex = 0
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: 360, height: 200))
            window.addSubview(table)
            cell.frame = CGRect(x: 0, y: 0, width: 360, height: 30)
            table.addSubview(cell)
            window.layoutIfNeeded()
            let layers = cell.layer.sublayers ?? []
            #expect(cell.subviews.map(\.layer).allSatisfy { v in layers.contains { $0 === v } })
            #expect(cell.subviews.compactMap { v in layers.firstIndex { $0 === v.layer } } == Array(0..<cell.subviews.count))
            try expectTrackAndTitles(try render(cell), control, in: cell)
        }
    }

    /// Moving a subview forward to the middle puts its layer there too, before its new next sibling.
    @Test func reorderedSubviewsKeepTheirLayersInOrder() {
        let parent = UIView()
        let views = (0..<4).map { _ in UIView() }
        for v in views { parent.addSubview(v) }
        func layerOrder() -> [Int] { (parent.layer.sublayers ?? []).compactMap { l in views.firstIndex { $0.layer === l } } }
        parent.insertSubview(views[0], at: 2)
        #expect(parent.subviews.map { v in views.firstIndex { $0 === v }! } == [1, 2, 0, 3])
        #expect(layerOrder() == [1, 2, 0, 3])
        parent.insertSubview(views[3], at: 0)
        #expect(layerOrder() == [3, 1, 2, 0])
        parent.exchangeSubview(at: 0, withSubviewAt: 3)
        #expect(layerOrder() == parent.subviews.map { v in views.firstIndex { $0 === v }! })
        parent.bringSubviewToFront(views[1])
        parent.sendSubviewToBack(views[2])
        #expect(layerOrder() == parent.subviews.map { v in views.firstIndex { $0 === v }! })
    }

    // MARK: Visual effect views

    /// A 200 × 40 effect view with a corner radius of 20 (not masking to bounds) in a container of `background`.
    private func capsule(_ effect: UIVisualEffect, over background: UIColor) -> (container: UIView, effectView: UIVisualEffectView) {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 220, height: 60))
        container.backgroundColor = background
        let effectView = UIVisualEffectView(effect: effect)
        effectView.frame = CGRect(x: 10, y: 10, width: 200, height: 40)
        effectView.layer.cornerRadius = 20
        container.addSubview(effectView)
        return (container, effectView)
    }

    /// As on iOS, the effect takes the view's corner radius whether or not it masks to bounds: outside the
    /// capsule the background shows as it is, inside it the material's tint.
    @Test(arguments: [0, 1]) func effectTakesTheViewsCorners(kind: Int) throws {
        try withWindow { window in
            func effect() -> UIVisualEffect { kind == 0 ? UIGlassEffect() : UIBlurEffect(style: .systemMaterial) }
            let white = capsule(effect(), over: .white)
            window.addSubview(white.container)
            #expect(!white.effectView.layer.masksToBounds)
            var bitmap = try render(white.container)
            // The effect view's (1, 1), outside the capsule: white.
            let corner = pixel(bitmap, 11, 11)
            #expect(corner.r >= 252 && corner.g >= 252 && corner.b >= 252, "\(corner)")

            let gray = capsule(effect(), over: UIColor(white: 0.5, alpha: 1))
            window.addSubview(gray.container)
            bitmap = try render(gray.container)
            let outside = pixel(bitmap, 11, 11), inside = pixel(bitmap, 110, 30)
            #expect(abs(outside.r - 128) <= 3, "\(outside)")
            #expect(inside.r > 140, "\(inside)")
            // The middle of the left end is inside the capsule too, the top-left corner's square isn't.
            #expect(pixel(bitmap, 14, 30).r > 140)
        }
    }

    /// The tint follows the corners as they animate, and `maskedCorners` square the corners left out.
    @Test func effectTakesMaskedCornersAndAnimatedRadius() throws {
        try withWindow { window in
            let (container, effectView) = capsule(UIBlurEffect(style: .systemMaterial), over: UIColor(white: 0.5, alpha: 1))
            effectView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            window.addSubview(container)
            let bitmap = try render(container)
            #expect(abs(pixel(bitmap, 11, 11).r - 128) <= 3)
            // The bottom corners are square: tinted.
            #expect(pixel(bitmap, 11, 48).r > 140)

            let node = try #require(effectView.layer._renderNode(at: CACurrentMediaTime()))
            let tint = try #require(node.children.first)
            #expect(tint.radii == SIMD4(20, 20, 0, 0))
            #expect(node.radii == tint.radii)
        }
    }

    /// Glass draws a hairline rim, dark in the light appearance as iOS 26's (about 85% white over white), and a soft
    /// shadow, so that it shows over a background of its color.
    @Test func glassHasARimAndAShadow() throws {
        try withWindow { window in
            let (container, effectView) = capsule(UIGlassEffect(), over: .white)
            window.addSubview(container)
            let node = try #require(effectView.layer._renderNode(at: CACurrentMediaTime()))
            let tint = try #require(node.children.first)
            #expect(tint.borderWidth > 0 && tint.borderWidth <= 1)
            #expect(tint.borderColor.a > 0.1 && tint.borderColor.r == 0)
            #expect(tint.shadow != nil && tint.shadow?.cornerRadius == 20)
            let bitmap = try render(container)
            // Just under the capsule, the shadow.
            #expect(pixel(bitmap, 110, 52).r < 253)
            // A blur has neither.
            effectView.effect = UIBlurEffect(style: .systemMaterial)
            let blurred = try #require(effectView.layer._renderNode(at: CACurrentMediaTime() + 5)?.children.first)
            #expect(blurred.borderWidth == 0 && blurred.shadow == nil)
        }
    }

    /// The shadow is only outside the glass: over white, the middle of a regular glass capsule stays as light as
    /// iOS 26 draws it (253 there) instead of showing the shadow through the translucent material.
    @Test(arguments: [UIGlassEffect.Style.regular, .clear]) func glassShadowDoesNotDarkenItsMiddle(style: UIGlassEffect.Style) throws {
        try withWindow { window in
            let (container, effectView) = capsule(UIGlassEffect(style: style), over: .white)
            window.addSubview(container)
            let tint = try #require(effectView.layer._renderNode(at: CACurrentMediaTime())?.children.first)
            #expect(tint.shadow?.excludesShape == true)
            let bitmap = try render(container)
            for (x, y) in [(110, 30), (40, 30), (180, 30), (110, 20), (110, 40)] {
                let p = pixel(bitmap, x, y)
                #expect(p.r >= 248 && p.g >= 248 && p.b >= 248, "(\(x), \(y)): \(p)")
            }
            // Outside, the shadow is still there.
            #expect(pixel(bitmap, 110, 52).r < 253)
            // Taking the glass away takes the knockout too.
            effectView.effect = nil
            #expect(!effectView.subviews.contains { $0.layer._shadowExcludesShape })
        }
    }

    // MARK: Glass buttons

    /// A glass button's content is the label color whatever its tint, over glass rather than a gray fill.
    @Test func glassButtonsUseTheLabelColorOverGlass() throws {
        try withWindow(.iOS) { window in
            var c = UIButton.Configuration.glass()
            c.image = UIImage(systemName: "xmark")
            c.title = "Clear"
            let button = UIButton(configuration: c)
            button.tintColor = .systemRed
            button.frame = CGRect(x: 20, y: 20, width: 120, height: 44)
            window.addSubview(button)
            window.layoutIfNeeded()
            let traits = button.traitCollection
            let label = UIColor.label.resolvedColor(with: traits)
            #expect(button.imageView?.tintColor?.resolvedColor(with: traits) == label)
            let title = try #require(button.titleLabel?.attributedText)
            #expect((title.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor)?.resolvedColor(with: traits) == label)
            let background = try #require(button._configBackground)
            #expect(background.layer._backdropBlurRadius > 0)
            #expect((background.backgroundColor?.resolvedColor(with: traits)._a ?? 1) < 0.5)
            #expect(background.layer.borderWidth > 0 && background.layer.shadowOpacity > 0)

            // Prominent glass is filled with the tint, and its content contrasts with it.
            button.configuration = .prominentGlass()
            button.layoutIfNeeded()
            #expect(background.backgroundColor?.resolvedColor(with: traits) == UIColor.systemRed.resolvedColor(with: traits))
            #expect(background.layer._backdropBlurRadius == 0)
            // A fill of the app's replaces the glass.
            var filled = UIButton.Configuration.glass()
            filled.background.backgroundColor = .systemBlue
            button.configuration = filled
            button.layoutIfNeeded()
            #expect(background.layer._backdropBlurRadius == 0 && background.layer.shadowOpacity == 0 && background.layer.borderWidth == 0)
        }
    }

    /// In a theme without glass, a glass button is the theme's tonal button whatever the tint, as glass doesn't take it:
    /// a fill with no blur, rim or shadow. Prominent glass is still filled with the tint.
    @Test func glassButtonsAreTonalButtonsInAThemeWithoutGlass() throws {
        try withWindow(.material) { window in
            var c = UIButton.Configuration.glass()
            c.image = UIImage(systemName: "xmark")
            c.title = "Clear"
            let button = UIButton(configuration: c)
            button.tintColor = .systemRed
            button.frame = CGRect(x: 20, y: 20, width: 120, height: 44)
            window.addSubview(button)
            window.layoutIfNeeded()
            let traits = button.traitCollection
            let background = try #require(button._configBackground)
            let container = UITheme.StyleColor(\.secondaryContainer).resolved(with: traits)
            let content = UITheme.StyleColor(\.onSecondaryContainer).resolved(with: traits)
            #expect(background.backgroundColor?.resolvedColor(with: traits) == container)
            #expect(button.imageView?.tintColor?.resolvedColor(with: traits) == content)
            #expect(background.layer._backdropBlurRadius == 0)
            #expect(background.layer.borderWidth == 0 && background.layer.shadowOpacity == 0)
            #expect(background.layer.cornerRadius == 22)

            button.configuration = .prominentGlass()
            button.layoutIfNeeded()
            #expect(background.backgroundColor?.resolvedColor(with: traits) == UIColor.systemRed.resolvedColor(with: traits))
            #expect(background.layer._backdropBlurRadius == 0 && background.layer.shadowOpacity == 0)
        }
    }

    /// In a theme without glass, a glass effect view is the theme's surface in the view's corners, with a shadow outside
    /// it and no blur or rim, so it reads over a map or a photo as a search bar or a chip does. A tinted one is its tint.
    @Test func glassEffectIsTheThemesSurfaceInAThemeWithoutGlass() throws {
        try withWindow(.material) { window in
            let (container, effectView) = capsule(UIGlassEffect(), over: UIColor(white: 0.3, alpha: 1))
            window.addSubview(container)
            container.layoutIfNeeded()
            let traits = effectView.traitCollection
            let surface = UITheme.StyleColor(\.surfaceContainerHigh).resolved(with: traits)
            #expect(effectView.layer._backdropBlurRadius == 0)
            let node = try #require(effectView.layer._renderNode(at: CACurrentMediaTime() + 5))
            let tint = try #require(node.children.first)
            #expect(tint.borderWidth == 0)
            #expect(tint.shadow != nil && tint.shadow?.excludesShape == true)
            let bitmap = try render(container)
            // The middle is the surface itself, not the gray behind it.
            let middle = pixel(bitmap, 110, 30), expected = surface._resolved
            #expect(abs(middle.r - Int(expected._r * 255)) <= 2 && abs(middle.b - Int(expected._b * 255)) <= 2, "\(middle)")
            // Outside the corners, the background as it is.
            #expect(abs(pixel(bitmap, 11, 11).r - 77) <= 3)

            let tinted = UIGlassEffect()
            tinted.tintColor = .systemGreen
            effectView.effect = tinted
            #expect(effectView.subviews.first?.backgroundColor?.resolvedColor(with: traits) == UIColor.systemGreen.resolvedColor(with: traits))

            // The iOS theme keeps the glass.
            effectView.traitOverrides.theme = .iOS
            _TraitChanges.updateAll(fallback: nil)
            effectView.effect = UIGlassEffect()
            #expect(effectView.layer._backdropBlurRadius > 0)
        }
    }
}
}
