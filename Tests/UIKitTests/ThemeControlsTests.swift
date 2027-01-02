import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform

extension SharedStateTests {
/// The controls' own styles in themes: Material's sizes and colors in each state, and changes of the theme at runtime.
@MainActor @Suite struct ThemeControlsTests {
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

    private func add(_ view: UIView, to window: UIWindow, at frame: CGRect? = nil) {
        if let frame { view.frame = frame }
        window.addSubview(view)
        window.layoutIfNeeded()
    }

    // MARK: Switch

    @Test func switchHasMaterialsSizesAndColorsInEachState() throws {
        try withWindow { window in
            let s = UISwitch()
            add(s, to: window)
            let track = s.subviews[0], thumb = s.subviews[2]
            #expect(s.bounds.size == CGSize(width: 52, height: 32) && s.intrinsicContentSize == s.bounds.size)
            #expect(thumb.frame == CGRect(x: 8, y: 8, width: 16, height: 16))
            #expect(track.layer.borderWidth == 2 && track.layer.borderColor == color(\.outline).cgColor)
            #expect(track.backgroundColor == color(\.surfaceContainerHighest) && thumb.backgroundColor == color(\.outline))

            s.isOn = true
            #expect(thumb.frame == CGRect(x: 24, y: 4, width: 24, height: 24) && thumb.layer.cornerRadius == 12)
            #expect(track.layer.borderWidth == 0 && thumb.layer.shadowOpacity == 0)
            #expect(track.backgroundColor == color(\.primary) && thumb.backgroundColor == color(\.onPrimary))

            let touches = ScrollTouchDriver(window: window)
            touches.send(1, .began, CGPoint(x: 30, y: 16))
            #expect(thumb.frame == CGRect(x: 22, y: 2, width: 28, height: 28))
            #expect(thumb.backgroundColor == color(\.primaryContainer))
            let layer = try #require(s._stateLayer)
            #expect(layer.frame == CGRect(x: 16, y: -4, width: 40, height: 40) && abs(layer._opacities.press - 0.1) < 1e-6)
            touches.send(1, .ended, CGPoint(x: 30, y: 16))
            #expect(!s.isOn && layer._opacities.press == 0 && thumb.frame.width == 16)

            s.isEnabled = false
            #expect(track.backgroundColor == color(\.surfaceContainerHighest, 0.12) && thumb.backgroundColor == color(\.onSurface, 0.38))
            #expect(track.layer.borderColor == color(\.onSurface, 0.12).cgColor && track.alpha == 1)
            s.isOn = true
            #expect(track.backgroundColor == color(\.onSurface, 0.12) && thumb.backgroundColor == color(\.surface))
        }
    }

    @Test func controlsStayPressedUntilTheFingerLifts() throws {
        try withWindow { window in
            let s = UISwitch(), slider = UISlider()
            add(s, to: window, at: CGRect(x: 0, y: 100, width: 52, height: 32))
            add(slider, to: window, at: CGRect(x: 0, y: 200, width: 204, height: 44))
            let touches = ScrollTouchDriver(window: window), layer = try #require(s._stateLayer), thumb = parts(of: slider).thumb
            touches.send(1, .began, CGPoint(x: 16, y: 116))
            touches.send(1, .moved, CGPoint(x: 16, y: 400))
            #expect(!s.isHighlighted && s.subviews[2].frame.width == 28 && layer._opacities.press > 0)
            #expect(s.subviews[2].backgroundColor == color(\.onSurfaceVariant))
            touches.send(1, .ended, CGPoint(x: 16, y: 400))
            #expect(!s.isOn && layer._opacities.press == 0 && s.subviews[2].backgroundColor == color(\.outline))

            touches.send(2, .began, CGPoint(x: 2, y: 222))
            touches.send(2, .moved, CGPoint(x: 102, y: 500))
            slider.layoutIfNeeded()
            #expect(thumb.frame.width == 2 && abs(slider.value - 0.5) < 0.01)
            touches.send(2, .ended, CGPoint(x: 102, y: 500))
            slider.layoutIfNeeded()
            #expect(thumb.frame.width == 4)
        }
    }

    @Test func aPointerShowsTheStateLayer() throws {
        try withWindow { window in
            let s = UISwitch()
            add(s, to: window)
            _HoverRouter.shared.update(views: [s, window], window: window, point: CGPoint(x: 10, y: 10))
            let layer = try #require(s._stateLayer)
            #expect(abs(layer._opacities.rest - 0.08) < 1e-6 && s.subviews[2].backgroundColor == color(\.onSurfaceVariant))
            _HoverRouter.shared.update(views: [], window: nil, point: .zero)
            #expect(layer._opacities.rest == 0)
        }
    }

    @Test func smallControlsTakeTouchesAroundThem() {
        withWindow { window in
            let s = UISwitch(), other = UISwitch()
            add(s, to: window, at: CGRect(x: 100, y: 100, width: 52, height: 32))
            #expect(window.hitTest(CGPoint(x: 120, y: 93), with: nil) === s)
            #expect(window.hitTest(CGPoint(x: 120, y: 91), with: nil) !== s)
            // A control beside it keeps its own touches.
            window.insertSubview(other, belowSubview: s)
            other.frame = CGRect(x: 100, y: 134, width: 52, height: 32)
            #expect(window.hitTest(CGPoint(x: 120, y: 136), with: nil) === other)
            UITheme.current = .iOSCompatible
            #expect(window.hitTest(CGPoint(x: 120, y: 98), with: nil) !== s)
        }
    }

    // MARK: Changes at runtime

    @Test func switchingThemesChangesSizesAndLooks() {
        withWindow(.iOS) { window in
            let s = UISwitch(), slider = UISlider(), spinner = UIActivityIndicatorView(style: .large), pages = UIPageControl()
            s.isOn = true
            pages.numberOfPages = 3
            let stack = UIStackView(arrangedSubviews: [s, slider, spinner, pages])
            stack.axis = .vertical
            stack.alignment = .leading
            stack.translatesAutoresizingMaskIntoConstraints = false
            window.addSubview(stack)
            NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: window.topAnchor), stack.leadingAnchor.constraint(equalTo: window.leadingAnchor)])
            let loose = UISwitch(frame: CGRect(x: 10, y: 400, width: 0, height: 0))
            add(loose, to: window)
            @MainActor func sizes() -> [CGFloat] {
                window.layoutIfNeeded()
                return [s.frame.width, slider.frame.height, spinner.frame.height, pages.frame.height, loose.frame.width]
            }
            let traits = UITraitCollection(userInterfaceStyle: .light)
            spinner.startAnimating()
            #expect(sizes() == [51, 31, 37, 26, 51])
            UITheme.current = .material
            #expect(sizes() == [52, 44, 40, 32, 52])
            #expect(s.subviews[0].backgroundColor == color(\.primary) && spinner._ring?.isSpinning == true)
            UITheme.current = .iOSCompatible
            #expect(sizes() == [51, 31, 37, 26, 51])
            #expect(s.subviews.count == 2 && s.subviews[0].backgroundColor == UIColor.systemGreen.resolvedColor(with: traits))
            #expect(s.subviews[1].frame == CGRect(x: 22, y: 2, width: 27, height: 27) && s.subviews[1].layer.shadowOpacity == 0.2)
            #expect(spinner._ring == nil)
        }
    }

    @Test func scaledControlsAndSharedCornersFollowTheTheme() {
        withWindow(.iOS) { window in
            let s = UISwitch(), spinner = UIActivityIndicatorView(style: .large)
            s.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
            window.addSubview(s)
            add(spinner, to: window)
            spinner.center = CGPoint(x: 100, y: 100)
            var theme = UITheme.material
            theme.controls.switch.corner = .small
            UITheme.current = theme
            window.layoutIfNeeded()
            #expect(s.bounds.size == CGSize(width: 52, height: 32) && s.subviews[0].layer.cornerRadius == 8)
            #expect(spinner.bounds.width == 40 && spinner.center == CGPoint(x: 100, y: 100))
            theme.shapes.small = 6
            UITheme.current = theme
            window.layoutIfNeeded()
            #expect(s.subviews[0].layer.cornerRadius == 6)
        }
    }

    @Test func aViewsOwnThemeReachesTheControlsInIt() {
        withWindow(.iOS) { window in
            let box = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300)), inside = UISwitch(), outside = UISwitch()
            box.addSubview(inside)
            window.addSubview(box)
            add(outside, to: window)
            box.traitOverrides.theme = .material
            _TraitChanges.updateAll(fallback: nil)
            window.layoutIfNeeded()
            #expect(inside.bounds.width == 52 && outside.bounds.width == 51)
            #expect(inside.subviews[0].layer.borderWidth == 2 && outside.subviews[0].layer.borderWidth == 0)
        }
    }

    @Test func colorsOfACopyReachControls() {
        var theme = UITheme.material
        theme.colors.primary = .init(.brown)
        theme.controls.switch.onThumb = .init(.init(.init(.yellow)))
        withWindow(theme) { window in
            let s = UISwitch()
            s.isOn = true
            add(s, to: window)
            #expect(s.subviews[0].backgroundColor == UITheme.Color(.brown).resolved(with: Self.traits))
            #expect(s.subviews[2].backgroundColor == UITheme.Color(.yellow).resolved(with: Self.traits))
        }
    }

    @Test func whatTheAppSetsWins() {
        withWindow { window in
            let s = UISwitch(), slider = UISlider(), progress = UIProgressView(progressViewStyle: .default)
            s.isOn = true
            (s.onTintColor, s.thumbTintColor) = (.red, .blue)
            slider.tintColor = .red
            slider.maximumTrackTintColor = .blue
            progress.progressTintColor = .red
            progress.progress = 0.5
            add(s, to: window)
            add(slider, to: window, at: CGRect(x: 0, y: 100, width: 200, height: 44))
            add(progress, to: window)
            #expect(s.subviews[0].backgroundColor == .red && s.subviews[2].backgroundColor == .blue)
            #expect(slider.subviews[0].backgroundColor == .blue && slider.subviews[1].backgroundColor == .red)
            #expect(progress.subviews[1].backgroundColor == .red && progress.subviews[2].backgroundColor == .red)
            s.isEnabled = false
            #expect(s.subviews[0].backgroundColor == UIColor.red.withAlphaComponent(0.12))
        }
    }

    @Test func appearanceWinsOverTheTheme() {
        defer { UISwitch.appearance().onTintColor = nil }
        UISwitch.appearance().onTintColor = .purple
        withWindow { window in
            let s = UISwitch()
            s.isOn = true
            add(s, to: window)
            #expect(s.subviews[0].backgroundColor == .purple)
        }
    }

    // MARK: Slider and progress

    private func parts(of slider: UISlider) -> (maximum: UIView, minimum: UIView, thumb: UIView, stop: UIView?) {
        let images = slider.subviews.compactMap { $0 as? UIImageView }
        return (images[0], images[1], images[4], slider.subviews.first { !($0 is UIImageView) })
    }

    @Test func sliderHasGapsAroundANarrowThumb() throws {
        try withWindow { window in
            let slider = UISlider()
            slider.value = 0.5
            add(slider, to: window, at: CGRect(x: 0, y: 0, width: 204, height: 44))
            let (maximum, minimum, thumb, dot) = parts(of: slider), stop = try #require(dot)
            #expect(thumb.frame == CGRect(x: 100, y: 0, width: 4, height: 44) && thumb.backgroundColor == color(\.primary))
            #expect(minimum.frame == CGRect(x: 0, y: 14, width: 94, height: 16) && minimum.backgroundColor == color(\.primary))
            #expect(maximum.frame == CGRect(x: 110, y: 14, width: 94, height: 16) && maximum.backgroundColor == color(\.secondaryContainer))
            #expect(minimum.layer._cornerRadii == SIMD4(8, 2, 2, 8) && maximum.layer._cornerRadii == SIMD4(2, 8, 8, 2))
            #expect(stop.frame == CGRect(x: 194, y: 20, width: 4, height: 4))

            let touches = ScrollTouchDriver(window: window)
            touches.send(1, .began, CGPoint(x: 102, y: 22))
            slider.layoutIfNeeded()
            #expect(thumb.frame.width == 2 && thumb.frame.midX == 102 && minimum.frame.width == 95)
            touches.send(1, .moved, CGPoint(x: 152, y: 22))
            touches.send(1, .ended, CGPoint(x: 152, y: 22))
            #expect(abs(slider.value - 0.75) < 0.01)

            slider.value = 1
            slider.layoutIfNeeded()
            #expect(maximum.isHidden && stop.isHidden)
            slider.value = 0
            slider.isEnabled = false
            slider.layoutIfNeeded()
            #expect(minimum.isHidden && !maximum.isHidden && maximum.backgroundColor == color(\.onSurface, 0.12))
            #expect(thumb.backgroundColor == color(\.onSurface, 0.38) && thumb.alpha == 1)
        }
    }

    @Test func sliderAndProgressAreMirroredRightToLeft() throws {
        withWindow { window in
            let slider = UISlider(), progress = UIProgressView(progressViewStyle: .default)
            for view in [slider, progress] { view.semanticContentAttribute = .forceRightToLeft }
            slider.value = 0.25
            progress.progress = 0.25
            add(slider, to: window, at: CGRect(x: 0, y: 0, width: 204, height: 44))
            add(progress, to: window, at: CGRect(x: 0, y: 100, width: 200, height: 4))
            let (maximum, minimum, thumb, stop) = parts(of: slider)
            #expect(thumb.frame.midX == 152)
            #expect(minimum.frame == CGRect(x: 160, y: 14, width: 44, height: 16) && maximum.frame == CGRect(x: 0, y: 14, width: 144, height: 16))
            #expect(minimum.layer._cornerRadii == SIMD4(2, 8, 8, 2) && stop?.frame.midX == 8)
            #expect(progress.subviews.map(\.frame) == [
                CGRect(x: 0, y: 0, width: 144, height: 4), CGRect(x: 148, y: 0, width: 52, height: 4), CGRect(x: 0, y: 0, width: 4, height: 4),
            ])
        }
    }

    @Test func progressHasAGapAndAStop() {
        withWindow { window in
            let progress = UIProgressView(progressViewStyle: .default)
            add(progress, to: window, at: CGRect(x: 0, y: 0, width: 200, height: 4))
            let track = progress.subviews[0], bar = progress.subviews[1], stop = progress.subviews[2]
            #expect(track.frame.width == 200 && bar.isHidden && stop.frame.maxX == 200)
            #expect(track.backgroundColor == color(\.secondaryContainer) && stop.backgroundColor == color(\.primary))
            progress.progress = 0.5
            #expect(bar.frame.maxX == 102 && track.frame.minX == 106 && track.layer.cornerRadius == 2)
            progress.progress = 1
            #expect(bar.frame.width == 200 && track.frame.width == 0)
            #expect(progress.accessibilityValue == "100%")
        }
    }

    @Test func ticksAndANeutralValueKeepTheGap() {
        withWindow { window in
            let slider = UISlider()
            slider.trackConfiguration = .init(allowsTickValuesOnly: false, neutralValue: 0.5, numberOfTicks: 3)
            slider.value = 0.75
            add(slider, to: window, at: CGRect(x: 0, y: 0, width: 204, height: 44))
            let (maximum, minimum, _, _) = parts(of: slider)
            #expect(minimum.frame == CGRect(x: 102, y: 14, width: 42, height: 16) && maximum.frame.minX == 160)
            @MainActor func pieces() -> [CGRect] { slider.subviews.filter { !($0 is UIImageView) && !$0.isHidden }.map(\.frame) }
            #expect(pieces() == [CGRect(x: 0, y: 14, width: 94, height: 16)])
            let ticks = slider.subviews.compactMap { $0 as? _UISliderTickView }
            #expect(ticks.map(\.frame.midX) == [8, 102, 196] && ticks.map(\.isHidden) == [false, true, false])

            // At the neutral value there's no fill, and a gap on either side. Without ticks, each end has its dot.
            slider.trackConfiguration = .init(allowsTickValuesOnly: false, neutralValue: 0.5, ticks: [])
            slider.value = 0.5
            slider.layoutIfNeeded()
            #expect(minimum.isHidden && maximum.frame == CGRect(x: 110, y: 14, width: 94, height: 16))
            #expect(pieces().contains(CGRect(x: 0, y: 14, width: 94, height: 16)) && pieces().contains(CGRect(x: 6, y: 20, width: 4, height: 4)))
            #expect(pieces().contains(CGRect(x: 194, y: 20, width: 4, height: 4)))
        }
    }

    // MARK: Spinners

    @Test func theRingMovesAsComposesDoes() {
        // Three turns at a steady speed over six seconds, and a quarter turn more in the first 300 ms of every 1.5.
        for (time, start, length) in [(0, 0, 0.1), (0.3, 0.15 + 0.25, 0.177), (1.5, 0.75 + 0.25, 0.485), (3, 1.5 + 0.5, 0.87), (6, 4, 0.1)] as [(Double, CGFloat, CGFloat)] {
            let position = _IndeterminateRing.position(at: time)
            #expect(abs(position.start - start) < 1e-6 && abs(position.length - length) < 1e-6, "\(time)")
        }
        let start = _IndeterminateRing.motion(of: "strokeStart"), end = _IndeterminateRing.motion(of: "strokeEnd")
        #expect(start.duration == 6 && start.repeatCount == .infinity)
        // It ends where it began, a whole number of turns further along the path of five.
        #expect((start.values?.last as? CGFloat) == 0.8 && abs((end.values?.last as? CGFloat ?? 0) - 0.82) < 1e-6)
    }

    @Test func spinnersKeepTheAppsColorAndStop() {
        withWindow { window in
            let spinner = UIActivityIndicatorView(style: .medium)
            add(spinner, to: window)
            #expect(spinner.bounds.width == 20 && spinner._ring?.color == color(\.primary) && spinner._ring?.isSpinning == false)
            spinner.color = .red
            spinner.startAnimating()
            #expect(spinner._ring?.color == .red && spinner._ring?.isSpinning == true && spinner.accessibilityLabel == "In progress")
            spinner.stopAnimating()
            #expect(spinner._ring?.isSpinning == false)
        }
    }

    @Test func refreshControlHasADisc() throws {
        try withWindow { window in
            let scroll = UIScrollView(), refresh = UIRefreshControl()
            scroll.refreshControl = refresh
            add(scroll, to: window, at: CGRect(x: 0, y: 0, width: 400, height: 400))
            refresh.beginRefreshing()
            window.layoutIfNeeded()
            let disc = try #require(refresh._container)
            #expect(disc.frame.size == CGSize(width: 40, height: 40) && disc.backgroundColor == color(\.surfaceContainerHigh))
            #expect(refresh._spinner._ring?.frame == CGRect(x: 12, y: 12, width: 16, height: 16) && refresh._spinner._ring?.color == color(\.onSurfaceVariant))
            UITheme.current = .iOSCompatible
            window.layoutIfNeeded()
            #expect(refresh._container == nil && refresh._spinner._ring == nil && refresh._spinner.frame.width == 28)
            refresh.endRefreshing()
        }
    }

    @Test func pageControlUsesTheThemesDots() {
        withWindow { window in
            let pages = UIPageControl()
            pages.numberOfPages = 3
            add(pages, to: window, at: CGRect(x: 0, y: 0, width: 200, height: 32))
            let dots = pages.subviews.compactMap { $0 as? UIImageView }
            #expect(dots.map(\.frame.midX) == [84, 100, 116] && dots[0].frame.width == 8)
            #expect(dots[0].backgroundColor == color(\.primary) && dots[1].backgroundColor == color(\.outlineVariant))
            #expect(pages.intrinsicContentSize == CGSize(width: 64, height: 32))
        }
    }

    // MARK: Theme files

    @Test func themeFilesChangeStyles() throws {
        let file = """
        {"base": "Material", "shapes": {"medium": 14}, "controls": {
            "minimumTouchTarget": 44,
            "switch": {"size": [60, 32], "corner": "medium", "onTrack": "tertiary", "onThumb": {"pressed": "#FF0000"}, "press": "stretch"},
            "slider": {"thumbCorner": 1, "maximumTrack": {"normal": {"color": "onSurface", "opacity": 0.5}}},
            "pageControl": {"dot": {"color": "onSurface", "opacity": 0.5}, "currentDot": {"light": "#00FF00", "dark": "#008000"}},
            "progress": {"height": 1e300, "gap": "wide", "track": "nope", "bar": {"light": "#00FF00", "dark": "#008000"}}}}
        """
        let theme = try JSONDecoder().decode(UITheme.self, from: Data(file.utf8))
        let expected = expectedStyles(checking: theme)
        #expect(theme == expected)
        #expect(try JSONDecoder().decode(UITheme.self, from: JSONEncoder().encode(theme)) == theme)
    }

    // Release the large Controls temporaries before comparing entire themes on Android's small worker stack.
    private func expectedStyles(checking theme: UITheme) -> UITheme {
        var expected = UITheme.material
        expected.shapes.medium = 14
        expected.controls.minimumTouchTarget = 44
        expected.controls.switch.size = CGSize(width: 60, height: 32)
        expected.controls.switch.corner = .medium
        expected.controls.switch.press = .stretch
        expected.controls.switch.onTrack.normal = .init(\.tertiary)
        expected.controls.switch.onThumb.pressed = .init(.init((255, 0, 0, 1), (255, 0, 0, 1)))
        expected.controls.slider.thumbCorner = .radius(1)
        expected.controls.slider.maximumTrack.normal = .init(\.onSurface, opacity: 0.5)
        expected.controls.progress.bar = .init(.init((0, 255, 0, 1), (0, 128, 0, 1)))
        // One color for every state but disabled, in each form.
        expected.controls.pageControl.dot.normal = .init(\.onSurface, opacity: 0.5)
        expected.controls.pageControl.currentDot.normal = expected.controls.progress.bar
        #expect(theme.controls.pageControl == expected.controls.pageControl)
        #expect(theme.shapes == expected.shapes)
        #expect(theme.controls.switch == expected.controls.switch)
        #expect(theme.controls.slider == expected.controls.slider)
        #expect(theme.controls.progress == expected.controls.progress)
        return expected
    }

    @Test func everyColorHasItsName() {
        let names = Mirror(reflecting: UITheme.iOS.colors).children.compactMap(\.label)
        #expect(Set(names) == Set(UITheme.Colors._named.keys))
        _ = UITheme.material.colors._withEach { colors in
            for (name, path) in UITheme.Colors._named { #expect(colors[name] == UITheme.material.colors[keyPath: path], "\(name)") }
        }
    }
}
}
