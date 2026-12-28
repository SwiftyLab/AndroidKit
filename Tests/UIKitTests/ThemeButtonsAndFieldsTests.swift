import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform
import UIKitThemes

extension SharedStateTests {
/// Buttons, segmented controls, steppers and text fields in themes: Material's sizes, corners and colors in each state, and
/// what the app sets winning over them.
@MainActor @Suite struct ThemeButtonsAndFieldsTests {
    private static let traits = UITraitCollection { $0.userInterfaceStyle = .light; $0.theme = .material }

    private func color(_ path: KeyPath<UITheme.Colors, UITheme.Color>, _ opacity: CGFloat = 1) -> UIColor {
        UITheme.StyleColor(path, opacity: opacity).resolved(with: Self.traits)
    }

    /// Runs `body` in a visible window, with the app in `theme` and the light appearance.
    private func withWindow(_ theme: UITheme = .material, _ body: @MainActor (UIWindow) throws -> Void) rethrows {
        let app = UIApplication._shared ?? UIApplication(), savedShared = UIApplication._shared, windows = app._windows
        UIApplication._shared = app
        UITheme.current = theme
        defer {
            UITheme.current = .iOSCompatible
            app._windows = windows
            UIApplication._shared = savedShared
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.overrideUserInterfaceStyle = .light
        window.makeKeyAndVisible()
        _TraitChanges.updateAll(fallback: nil)
        try body(window)
    }

    /// Adds the view at its intrinsic size, or in `frame`.
    private func add(_ view: UIView, to window: UIWindow, at frame: CGRect? = nil) {
        window.addSubview(view)
        view.frame = frame ?? CGRect(origin: .zero, size: view.intrinsicContentSize)
        window.layoutIfNeeded()
    }

    private func button(_ configuration: UIButton.Configuration, in window: UIWindow) -> UIButton {
        var configuration = configuration
        configuration.title = "Title"
        let button = UIButton(configuration: configuration)
        add(button, to: window)
        return button
    }

    private func titleColor(_ button: UIButton) -> UIColor? {
        button.titleLabel?.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
    }

    // MARK: Configured buttons

    @Test func configurationsHaveMaterialsColors() {
        withWindow { window in
            typealias Colors = (UIColor?, UIColor)
            let styles: [(UIButton.Configuration, Colors)] = [
                (.filled(), (color(\.primary), color(\.onPrimary))), (.borderedProminent(), (color(\.primary), color(\.onPrimary))),
                (.tinted(), (color(\.secondaryContainer), color(\.onSecondaryContainer))), (.gray(), (color(\.secondaryContainer), color(\.onSecondaryContainer))),
                (.bordered(), (color(\.secondaryContainer), color(\.onSecondaryContainer))), (.plain(), (nil, color(\.primary))),
            ]
            for (configuration, colors) in styles {
                let b = button(configuration, in: window)
                #expect(b._configBackground?.backgroundColor == colors.0 && titleColor(b) == colors.1, "\(configuration._style)")
                b.isEnabled = false
                b.layoutIfNeeded()
                #expect(b._configBackground?.backgroundColor == (colors.0 == nil ? nil : color(\.onSurface, 0.1)), "\(configuration._style)")
                #expect(titleColor(b) == color(\.onSurfaceVariant, 0.38))
            }
            var outlined = UIButton.Configuration.plain()
            outlined.background.strokeWidth = 1
            let b = button(outlined, in: window)
            #expect(b._configBackground?.layer.borderColor == color(\.outlineVariant).cgColor && titleColor(b) == color(\.onSurfaceVariant))
        }
    }

    @Test func buttonSizesAreMaterials() {
        withWindow { window in
            for (size, height, padding, font) in [(.mini, 32, 12, 14), (.small, 32, 12, 14), (.medium, 40, 16, 14), (.large, 56, 24, 16)]
                as [(UIButton.Configuration.Size, CGFloat, CGFloat, CGFloat)] {
                var configuration = UIButton.Configuration.filled()
                configuration.buttonSize = size
                let b = button(configuration, in: window)
                #expect(b.bounds.height == height && b._configBackground?.layer.cornerRadius == height / 2)
                #expect(abs((b.titleLabel?.frame.minX ?? 0) - padding) <= 1)
                let title = b.titleLabel?.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
                #expect(title?.pointSize == font)
            }
        }
    }

    @Test func theTitleAndImageReachTheSubviewsBeforeLayout() {
        // As on iOS, code may measure the title label right after setting the title, before any layout.
        let b = UIButton(type: .custom)
        b.setTitle("Two people", for: .normal)
        #expect(b.titleLabel?.text == "Two people")
        #expect((b.titleLabel?.intrinsicContentSize.width ?? 0) > 0)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 10)).image { _ in }
        b.setImage(image, for: .normal)
        #expect(b.imageView?.image != nil)
        #expect(b.imageView?.intrinsicContentSize.width == image.size.width, "\(String(describing: b.imageView?.intrinsicContentSize)) \(image.size)")
        b.setTitle("Nearby", for: .normal)
        #expect(b.titleLabel?.text == "Nearby")
    }

    @Test func aPressMorphsTheCornersAndShowsAStateLayer() throws {
        try withWindow { window in
            let b = button(.filled(), in: window), background = try #require(b._configBackground), layer = try #require(b._stateLayer)
            #expect(background.layer.cornerRadius == 20 && layer.frame == background.frame)
            b.isHighlighted = true
            b.layoutIfNeeded()
            #expect(background.layer.cornerRadius == 8 && abs(layer._opacities.press - 0.1) < 1e-6)
            #expect(background.backgroundColor == color(\.primary) && titleColor(b) == color(\.onPrimary))
            b.isHighlighted = false
            b.layoutIfNeeded()
            #expect(background.layer.cornerRadius == 20 && layer._opacities.press == 0)
            UITheme.current = .iOSCompatible
            window.layoutIfNeeded()
            #expect(b._stateLayer == nil && background.layer.cornerRadius == 8)
        }
    }

    @Test func whatTheAppSetsInAConfigurationWins() {
        withWindow { window in
            var c = UIButton.Configuration.filled()
            (c.baseBackgroundColor, c.baseForegroundColor) = (.red, .yellow)
            c.cornerStyle = .fixed
            c.background.cornerRadius = 3
            c.contentInsets = .init(top: 1, leading: 2, bottom: 1, trailing: 2)
            let b = button(c, in: window)
            #expect(b._configBackground?.backgroundColor == .red && titleColor(b) == .yellow && b._configBackground?.layer.cornerRadius == 3)
            #expect(b.bounds.height < 30 && b.titleLabel?.frame.minX == 2)
            b.isHighlighted = true
            b.layoutIfNeeded()
            #expect(b._configBackground?.layer.cornerRadius == 3 && b._configBackground?.backgroundColor == .red)

            let tinted = button(.tinted(), in: window)
            tinted.tintColor = .red
            tinted.layoutIfNeeded()
            #expect(titleColor(tinted) == .red && tinted._configBackground?.backgroundColor == UIColor.red.withAlphaComponent(0.15))
            var explicit = UIButton.Configuration.gray()
            explicit.background.backgroundColor = .green
            #expect(button(explicit, in: window)._configBackground?.backgroundColor == .green)
        }
    }

    @Test func destructiveAndSelectedButtons() {
        withWindow { window in
            let filled = button(.filled(), in: window), tonal = button(.tinted(), in: window), plain = button(.plain(), in: window)
            for b in [filled, tonal, plain] { b.role = .destructive; b.layoutIfNeeded() }
            #expect(filled._configBackground?.backgroundColor == color(\.error) && titleColor(filled) == color(\.onError))
            #expect(tonal._configBackground?.backgroundColor == color(\.errorContainer) && titleColor(plain) == color(\.error))
            let selected = button(.tinted(), in: window)
            selected.isSelected = true
            selected.layoutIfNeeded()
            #expect(selected._configBackground?.backgroundColor == color(\.secondary) && titleColor(selected) == color(\.onSecondary))
            #expect(selected._configBackground?.layer.cornerRadius == 12)
            (plain.role, plain.isSelected, plain.isEnabled) = (.normal, true, false)
            plain.layoutIfNeeded()
            #expect(plain._configBackground?.backgroundColor == color(\.onSurface, 0.1))
        }
    }

    @Test func imagesHaveRoomBeforeTheTitle() {
        withWindow { window in
            var c = UIButton.Configuration.filled()
            c.image = _controlImage(size: CGSize(width: 20, height: 20)) { _ in }
            let b = button(c, in: window)
            #expect((b.titleLabel?.frame.minX ?? 0) - (b.imageView?.frame.maxX ?? 0) == 8)
            b.configuration?.imagePadding = 0
            b.layoutIfNeeded()
            #expect(b.titleLabel?.frame.minX == b.imageView?.frame.maxX)
        }
    }

    // MARK: System buttons

    @Test func systemButtonsAreTextButtonsThatKeepTheirLayout() throws {
        try withWindow { window in
            let b = UIButton(type: .system)
            b.setTitle("Title", for: .normal)
            add(b, to: window, at: CGRect(x: 100, y: 100, width: 40, height: 30))
            #expect(b.titleLabel?.font.pointSize == 14 && b.titleLabel?.textColor.resolvedColor(with: Self.traits) == color(\.primary))
            #expect(b.intrinsicContentSize.width == (b.titleLabel?.intrinsicContentSize.width ?? 0).rounded(.up))
            let layer = try #require(b._stateLayer)
            #expect(layer.frame.height == 40 && layer.frame.midX == 20 && layer.frame.width >= 50)
            b.isHighlighted = true
            #expect(b.titleLabel?.alpha == 1 && layer._opacities.press > 0)
            b.isHighlighted = false
            b.isEnabled = false
            #expect(b.titleLabel?.textColor == color(\.onSurfaceVariant, 0.38))
            b.isEnabled = true
            #expect(window.hitTest(CGPoint(x: 120, y: 93), with: nil) === b)

            UITheme.current = .iOSCompatible
            window.layoutIfNeeded()
            b.isHighlighted = true
            #expect(b.titleLabel?.font.pointSize == 15 && b._stateLayer == nil && abs((b.titleLabel?.alpha ?? 0) - 0.2) < 1e-6)
        }
    }

    @Test func aTitleFontOfTheAppsStays() {
        withWindow(.iOS) { window in
            let b = UIButton(type: .system)
            b.setTitle("Title", for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 15)
            add(b, to: window)
            UITheme.current = .material
            window.layoutIfNeeded()
            #expect(b.titleLabel?.font.pointSize == 15)
        }
    }

    @Test func customButtonsStayAsTheyAre() {
        withWindow { window in
            let b = UIButton(type: .custom)
            b.setTitle("Title", for: .normal)
            add(b, to: window)
            #expect(b._stateLayer == nil && b.titleLabel?.textColor == .white && b.titleLabel?.font == .systemFont(ofSize: 15))
            #expect(UIButton(type: .close).intrinsicContentSize.width == 24 && UIButton(type: .infoLight).intrinsicContentSize.width == 20)
        }
    }

    // MARK: Segmented control

    @Test func segmentsAreConnectedButtons() {
        withWindow { window in
            let c = UISegmentedControl(items: ["One", "Two", "Three"])
            c.selectedSegmentIndex = 0
            add(c, to: window, at: CGRect(x: 0, y: 0, width: 300, height: 40))
            #expect(c.intrinsicContentSize.height == 40 && c._buttons.count == 3)
            #expect(c._buttons.map(\.frame) == [CGRect(x: 0, y: 0, width: 99, height: 40), CGRect(x: 101, y: 0, width: 98, height: 40), CGRect(x: 201, y: 0, width: 99, height: 40)])
            #expect(c._buttons.map(\.layer._cornerRadii) == [SIMD4(20, 20, 20, 20), SIMD4(8, 8, 8, 8), SIMD4(8, 20, 20, 8)])
            #expect(c._buttons[0].backgroundColor == color(\.secondary) && c._buttons[1].backgroundColor == color(\.secondaryContainer))

            let touches = ScrollTouchDriver(window: window)
            touches.send(1, .began, CGPoint(x: 150, y: 20))
            c.layoutIfNeeded()
            #expect(c._buttons[1].layer._cornerRadii == SIMD4(4, 4, 4, 4) && c._buttons[1]._stateLayer._opacities.press > 0)
            #expect(c._buttons[2]._stateLayer._opacities.press == 0)
            touches.send(1, .ended, CGPoint(x: 150, y: 20))
            c.layoutIfNeeded()
            #expect(c.selectedSegmentIndex == 1 && c._buttons[1].backgroundColor == color(\.secondary))
            #expect(c._buttons[0].layer._cornerRadii == SIMD4(20, 8, 8, 20) && c._buttons[1]._stateLayer._opacities.press == 0)

            // Dragging the selection takes it along.
            touches.send(2, .began, CGPoint(x: 150, y: 20))
            touches.send(2, .moved, CGPoint(x: 250, y: 20))
            c.layoutIfNeeded()
            #expect(c._buttons[1]._stateLayer._opacities.press == 0 && c._buttons[1].layer._cornerRadii == SIMD4(8, 8, 8, 8))
            #expect(c._buttons[2]._stateLayer._opacities.press > 0 && c._buttons[2].layer._cornerRadii == SIMD4(4, 20, 20, 4))
            touches.send(2, .ended, CGPoint(x: 250, y: 20))
            #expect(c.selectedSegmentIndex == 2)

            c.setEnabled(false, forSegmentAt: 0)
            #expect(c._buttons[0].backgroundColor == color(\.onSurface, 0.1))
            c.selectedSegmentTintColor = .yellow
            c.layoutIfNeeded()
            let title = (c.subviews.compactMap { $0 as? UILabel })[2].attributedText
            #expect(c._buttons[2].backgroundColor == .yellow && title?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .black)
            c.setTitleTextAttributes([.foregroundColor: UIColor.blue], for: .selected)
            #expect((c.subviews.compactMap { $0 as? UILabel })[2].attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .blue)
        }
    }

    @Test func momentarySegmentsWidthsAndDirection() {
        withWindow { window in
            let c = UISegmentedControl(items: ["One", "Two"])
            c.isMomentary = true
            c.setWidth(60, forSegmentAt: 0)
            c.semanticContentAttribute = .forceRightToLeft
            add(c, to: window, at: CGRect(x: 0, y: 0, width: 200, height: 40))
            #expect(c._buttons[0].frame == CGRect(x: 141, y: 0, width: 59, height: 40) && c._buttons[0].layer._cornerRadii == SIMD4(8, 20, 20, 8))
            let touches = ScrollTouchDriver(window: window)
            touches.send(1, .began, CGPoint(x: 170, y: 20))
            #expect(c._buttons[0].backgroundColor == color(\.secondaryContainer) && c._buttons[0]._stateLayer._opacities.press > 0)
            touches.send(1, .ended, CGPoint(x: 170, y: 20))
            #expect(c.selectedSegmentIndex == UISegmentedControl.noSegment)
        }
    }

    // MARK: Stepper

    @Test func stepperIsTwoButtons() {
        withWindow { window in
            let s = UIStepper()
            add(s, to: window)
            #expect(s.bounds.size == CGSize(width: 94, height: 40) && s._buttons.map(\.frame.width) == [46, 46])
            #expect(s._buttons[0].backgroundColor == color(\.onSurface, 0.1) && s._buttons[1].backgroundColor == color(\.secondaryContainer))
            let touches = ScrollTouchDriver(window: window)
            touches.send(1, .began, CGPoint(x: 70, y: 20))
            s.layoutIfNeeded()
            #expect(s.value == 1 && s._buttons[1].layer._cornerRadii == SIMD4(4, 20, 20, 4) && s._buttons[1]._stateLayer._opacities.press > 0)
            touches.send(1, .ended, CGPoint(x: 70, y: 20))
            #expect(s._buttons[0].backgroundColor == color(\.secondaryContainer))
        }
    }

    @Test func switchingThemesResizesSegmentsAndSteppers() {
        withWindow(.iOS) { window in
            let c = UISegmentedControl(items: ["One", "Two"]), s = UIStepper()
            window.addSubview(c)
            window.addSubview(s)
            let width = c.bounds.width
            #expect(c.bounds.height == 32 && s.bounds.height == 32 && c._buttons.isEmpty)
            UITheme.current = .material
            window.layoutIfNeeded()
            #expect(c.bounds.height == 40 && c.bounds.width > width && s.bounds.height == 40 && s._buttons.count == 2)
            UITheme.current = .iOSCompatible
            window.layoutIfNeeded()
            #expect(c.bounds.size == CGSize(width: width, height: 32) && s.bounds.height == 32 && c._buttons.isEmpty && s._buttons.isEmpty)
        }
    }

    // MARK: Text fields

    @Test func roundedFieldsAreOutlined() {
        withWindow { window in
            let field = UITextField()
            field.text = "Text"
            field.borderStyle = .roundedRect
            field.clearButtonMode = .always
            add(field, to: window, at: CGRect(x: 0, y: 0, width: 200, height: 34))
            #expect(field.intrinsicContentSize.height == 56 && field.bounds.height == 34)
            #expect(field.textRect(forBounds: field.bounds).minX == 16)
            #expect(field.clearButtonRect(forBounds: field.bounds) == CGRect(x: 164, y: 5, width: 24, height: 24))
            field.isEnabled = false
            field.layoutIfNeeded()
            #expect(abs(field._canvas.alpha - 0.38) < 1e-6)
            field.isEnabled = true
            #expect(field._editor.caretView.backgroundColor?.resolvedColor(with: Self.traits) == color(\.primary))
            #expect(_TextEditing.selectionColor(.red, traits: Self.traits) == UIColor.red.withAlphaComponent(0.4))
            let plain = UITextField()
            add(plain, to: window)
            #expect(plain.intrinsicContentSize.height < 30 && plain.textRect(forBounds: CGRect(x: 0, y: 0, width: 100, height: 30)).minX == 0)
            UITheme.current = .iOSCompatible
            #expect(field.intrinsicContentSize.height < 40 && field.textRect(forBounds: field.bounds).minX == 7)
        }
    }

    // MARK: Theme files and presets

    @Test func themeFilesChangeNestedStyles() throws {
        let file = """
        {"base": "Material", "controls": {
            "textSelectionOpacity": 2,
            "button": {"medium": {"height": 44, "title": {"size": 15, "weight": 0.4}}, "palette": {"filled": {"container": "tertiary"}}},
            "segmentedControl": {"buttons": {"gap": 4}},
            "switch": {"disabledTrackOpacity": 1.5},
            "textField": {"corner": "full", "height": 48}}}
        """
        let theme = try JSONDecoder().decode(UITheme.self, from: Data(file.utf8))
        var expected = UITheme.material
        expected.controls.button.medium.height = 44
        expected.controls.button.medium.title = .init(size: 15, weight: UIFont.Weight(rawValue: 0.4))
        expected.controls.button.palette?.filled.container?.normal = .init(\.tertiary)
        expected.controls.segmentedControl.buttons?.gap = 4
        expected.controls.textField.corner = .full
        expected.controls.textField.height = 48
        #expect(theme == expected)
        for theme in [theme, .iOS, .material] { #expect(try JSONDecoder().decode(UITheme.self, from: JSONEncoder().encode(theme)) == theme) }
        var invalid = UITheme.material
        invalid.controls.stateLayer.pressed = 2
        let data = try JSONEncoder().encode(invalid)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(UITheme.self, from: data) }
    }

    @Test func presetsHaveTheirSourcesMeasurements() {
        #expect(UITheme.oneUI.controls.button.medium.corner == .radius(18) && UITheme.hyperOS.controls.switch.size == CGSize(width: 49, height: 28))
        #expect(UITheme.colorOS.controls.button.medium.height == 44 && UITheme.originOS.controls == UITheme.material.controls)
    }
}
}
