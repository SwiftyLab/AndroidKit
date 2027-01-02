import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

@preconcurrency @MainActor open class UIScreen: NSObject, UITraitEnvironment {
    static let _main = UIScreen()
    open class var main: UIScreen { _main }

    /// The window in device pixels. Until the platform reports one, a typical phone: 1080×2400 at 420 dpi.
    var _display = DisplayInfo(width: 1080, height: 2400, scale: 2.625)
    private var _traits = UITraitCollection._device(width: 1080 / 2.625, height: 2400 / 2.625, scale: 2.625)

    public override init() { super.init() }

    /// The main screen's scale, readable off the main actor (image renderers, image decoding).
    nonisolated static var _mainScale: CGFloat {
        get { _mainScaleBox.value }
        set { _mainScaleBox.value = newValue }
    }
    nonisolated private static let _mainScaleBox = _Locked<CGFloat>(2.625)
    /// The main screen's traits, likewise.
    nonisolated static var _mainTraits: UITraitCollection {
        get { _mainTraitsBox.value }
        set { _mainTraitsBox.value = newValue }
    }
    nonisolated private static let _mainTraitsBox = _Locked(UITraitCollection._device(width: 1080 / 2.625, height: 2400 / 2.625, scale: 2.625))

    func _update(_ display: DisplayInfo) {
        _display = display
        _traits = UITraitCollection._device(width: bounds.width, height: bounds.height, scale: scale)
        if self === UIScreen._main {
            UIScreen._mainScale = CGFloat(display.scale)
            UIScreen._mainTraits = _traits
        }
    }

    open var scale: CGFloat { CGFloat(_display.scale) }
    open var nativeScale: CGFloat { scale }
    open var bounds: CGRect {
        CGRect(x: 0, y: 0, width: CGFloat(_display.width) / scale, height: CGFloat(_display.height) / scale)
    }
    /// In pixels and in the portrait-up orientation, as on iOS: it doesn't change when the interface rotates.
    open var nativeBounds: CGRect {
        let w = CGFloat(_display.width), h = CGFloat(_display.height)
        return _SystemEnvironment.interfaceOrientation.isLandscape ? CGRect(x: 0, y: 0, width: h, height: w) : CGRect(x: 0, y: 0, width: w, height: h)
    }
    /// The display's refresh rate (Android's `Display.getRefreshRate()`).
    open var maximumFramesPerSecond: Int {
        Int((_SystemEnvironment.service?.refreshRate() ?? _display.refreshRate).rounded())
    }
    open var traitCollection: UITraitCollection { _traits }
    open func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {}

    /// Where system bars cover the screen, in points.
    var _safeAreaInsets: UIEdgeInsets {
        let s = _display.safeArea, k = scale
        return UIEdgeInsets(top: CGFloat(s.x) / k, left: CGFloat(s.y) / k, bottom: CGFloat(s.z) / k, right: CGFloat(s.w) / k)
    }

    // MARK: Brightness

    private var _brightness: CGFloat = 0.5

    /// The window's brightness, 0...1. Setting it overrides the system's brightness while the app shows (the
    /// window's `screenBrightness`), as iOS's setting lasts until the device locks; reading gives the override,
    /// else the system's setting.
    open var brightness: CGFloat {
        get {
            if let value = _SystemEnvironment.service?.screenBrightness { _brightness = CGFloat(value) }
            return _brightness
        }
        set {
            let value = min(max(newValue, 0), 1)
            guard value != brightness else { return }
            _brightness = value
            _SystemEnvironment.service?.setScreenBrightness(Float(value))
            NotificationCenter.default.post(name: UIScreen.brightnessDidChangeNotification, object: self)
        }
    }
    open var wantsSoftwareDimming = false

    // MARK: Coordinate spaces

    /// The screen in the interface's orientation (window coordinates).
    open var coordinateSpace: any UICoordinateSpace { _ScreenCoordinateSpace(screen: self, fixed: false) }
    /// The screen in its portrait-up orientation, which doesn't change when the interface rotates.
    open var fixedCoordinateSpace: any UICoordinateSpace { _ScreenCoordinateSpace(screen: self, fixed: true) }

    // MARK: Display link

    /// A display link for this screen; add it to a run loop to start it, as on iOS. The target must adopt
    /// `SelectorPerforming` (see `CADisplayLink(target:selector:)`).
    @discardableResult open func displayLink(withTarget target: Any, selector sel: Selector) -> CADisplayLink? {
        CADisplayLink(target: target, selector: sel)
    }

    // MARK: Modes and screens

    open class var screens: [UIScreen] { [main] }
    /// Mirroring to an external display isn't exposed to Android apps.
    open var mirrored: UIScreen? { nil }
    /// Android tells apps about screen recording only from API 34 through a callback that needs a permission,
    /// so the screen reports it isn't captured.
    open var isCaptured: Bool { false }
    open var currentMode: UIScreenMode? {
        get { UIScreenMode(_size: nativeBounds.size) }
        set {}
    }
    open var preferredMode: UIScreenMode? { currentMode }
    open var availableModes: [UIScreenMode] { currentMode.map { [$0] } ?? [] }
    open var overscanCompensation: UIScreen.OverscanCompensation = .none
    open var overscanCompensationInsets: UIEdgeInsets { .zero }
    /// The screen minus the status bar (deprecated on iOS).
    open var applicationFrame: CGRect { bounds.inset(by: UIEdgeInsets(top: _safeAreaInsets.top, left: 0, bottom: 0, right: 0)) }
    open var calibratedLatency: CFTimeInterval { 0 }
    open var currentEDRHeadroom: CGFloat { 1 }
    open var potentialEDRHeadroom: CGFloat { 1 }
    open var referenceDisplayModeStatus: UIScreen.ReferenceDisplayModeStatus { .notSupported }
    open var focusedItem: (any UIFocusItem)? { _FocusEngine.focusedItem }
    open var focusedView: UIView? { _FocusEngine.focusedItem as? UIView }
    open var supportsFocus: Bool { false }

    /// A view showing what the screen shows now: the key window's layers rendered into an image.
    @discardableResult open func snapshotView(afterScreenUpdates afterUpdates: Bool) -> UIView {
        let view = UIView(frame: bounds)
        guard let window = UIApplication._shared?.windows.last(where: { !$0.isHidden }) else { return view }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
            window.layer.render(in: context.cgContext)
        }
        view.layer.contents = image.cgImage
        view.layer.contentsScale = scale
        return view
    }

    // MARK: @generated stubs begin UIScreen
    nonisolated public static let brightnessDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIScreenBrightnessDidChangeNotification")
    nonisolated public static let capturedDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIScreenCapturedDidChangeNotification")
    nonisolated public static let didConnectNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIScreenDidConnectNotification")
    nonisolated public static let didDisconnectNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIScreenDidDisconnectNotification")
    nonisolated public static let modeDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIScreenModeDidChangeNotification")
    nonisolated public static let referenceDisplayModeStatusDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIScreenReferenceDisplayModeStatusDidChangeNotification")
    // MARK: @generated stubs end
}

/// A screen's coordinate space: the interface's (the windows', which fill the screen) or, `fixed`, the portrait-up
/// one, a rotation of it.
@MainActor final class _ScreenCoordinateSpace: NSObject, UICoordinateSpace {
    let screen: UIScreen
    let fixed: Bool

    init(screen: UIScreen, fixed: Bool) {
        self.screen = screen
        self.fixed = fixed
        super.init()
    }

    var bounds: CGRect { fixed ? CGRect(origin: .zero, size: screen.nativeBounds.size.applying(CGAffineTransform(scaleX: 1 / screen.scale, y: 1 / screen.scale))) : screen.bounds }

    /// This space's points to the interface's.
    private func toInterface(_ p: CGPoint) -> CGPoint {
        guard fixed else { return p }
        let b = screen.bounds
        switch _SystemEnvironment.interfaceOrientation {
        case .landscapeRight: return CGPoint(x: b.width - p.y, y: p.x)
        case .landscapeLeft: return CGPoint(x: p.y, y: b.height - p.x)
        case .portraitUpsideDown: return CGPoint(x: b.width - p.x, y: b.height - p.y)
        default: return p
        }
    }

    /// The interface's points to this space's.
    private func fromInterface(_ p: CGPoint) -> CGPoint {
        guard fixed else { return p }
        let b = screen.bounds
        switch _SystemEnvironment.interfaceOrientation {
        case .landscapeRight: return CGPoint(x: p.y, y: b.width - p.x)
        case .landscapeLeft: return CGPoint(x: b.height - p.y, y: p.x)
        case .portraitUpsideDown: return CGPoint(x: b.width - p.x, y: b.height - p.y)
        default: return p
        }
    }

    /// A point in another coordinate space, in the interface's.
    private static func interfacePoint(_ p: CGPoint, in space: any UICoordinateSpace) -> CGPoint {
        if let view = space as? UIView { return view.convert(p, to: nil) }
        if let screenSpace = space as? _ScreenCoordinateSpace { return screenSpace.toInterface(p) }
        return p
    }

    private static func point(_ p: CGPoint, inInterfaceTo space: any UICoordinateSpace) -> CGPoint {
        if let view = space as? UIView { return view.convert(p, from: nil) }
        if let screenSpace = space as? _ScreenCoordinateSpace { return screenSpace.fromInterface(p) }
        return p
    }

    func convert(_ point: CGPoint, to coordinateSpace: any UICoordinateSpace) -> CGPoint {
        Self.point(toInterface(point), inInterfaceTo: coordinateSpace)
    }

    func convert(_ point: CGPoint, from coordinateSpace: any UICoordinateSpace) -> CGPoint {
        fromInterface(Self.interfacePoint(point, in: coordinateSpace))
    }

    func convert(_ rect: CGRect, to coordinateSpace: any UICoordinateSpace) -> CGRect {
        Self.bounding([rect.origin, CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
            .map { convert($0, to: coordinateSpace) })
    }

    func convert(_ rect: CGRect, from coordinateSpace: any UICoordinateSpace) -> CGRect {
        Self.bounding([rect.origin, CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
            .map { convert($0, from: coordinateSpace) })
    }

    private static func bounding(_ points: [CGPoint]) -> CGRect {
        let xs = points.map(\.x), ys = points.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }
}

/// A scene's coordinate space as it was before a change (what `windowScene(_:didUpdate:interfaceOrientation:
/// traitCollection:)` gets): the old bounds, converting like the interface's space.
@MainActor final class _FrozenCoordinateSpace: NSObject, UICoordinateSpace {
    let bounds: CGRect
    init(bounds: CGRect) {
        self.bounds = bounds
        super.init()
    }
    func convert(_ point: CGPoint, to coordinateSpace: any UICoordinateSpace) -> CGPoint { UIScreen.main.coordinateSpace.convert(point, to: coordinateSpace) }
    func convert(_ point: CGPoint, from coordinateSpace: any UICoordinateSpace) -> CGPoint { UIScreen.main.coordinateSpace.convert(point, from: coordinateSpace) }
    func convert(_ rect: CGRect, to coordinateSpace: any UICoordinateSpace) -> CGRect { UIScreen.main.coordinateSpace.convert(rect, to: coordinateSpace) }
    func convert(_ rect: CGRect, from coordinateSpace: any UICoordinateSpace) -> CGRect { UIScreen.main.coordinateSpace.convert(rect, from: coordinateSpace) }
}

/// The screen's one mode: its native size in pixels.
open class UIScreenMode: NSObject {
    private let _size: CGSize
    init(_size size: CGSize) {
        _size = size
        super.init()
    }
    public override init() {
        _size = .zero
        super.init()
    }
    open var size: CGSize { _size }
    open var pixelAspectRatio: CGFloat { 1 }

    // MARK: @generated stubs begin UIScreenMode
    // MARK: @generated stubs end
}
