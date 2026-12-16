// Device motion and hovering pointers: the platform side of motion effects, shake events and hover
// gestures. Separate protocols rather than members of `Platform` or `PlatformClient`, so platforms and
// clients without them needn't mention them.

// MARK: Motion

/// One accelerometer reading, in the device's own axes (Android's: x to the right of the screen, y to its top,
/// z out of its face), in m/s², including gravity. `timestamp` is seconds since boot.
public struct AccelerometerSample: Equatable, Sendable {
    public var x: Float
    public var y: Float
    public var z: Float
    public var timestamp: Double

    public init(x: Float, y: Float, z: Float, timestamp: Double) {
        self.x = x
        self.y = y
        self.z = z
        self.timestamp = timestamp
    }
}

public protocol MotionSensorService: AnyObject {
    /// Whether the device has an accelerometer.
    var isAccelerometerAvailable: Bool { get }
    /// Delivers readings on the main thread about every `interval` seconds; nil stops them.
    func setAccelerometerHandler(interval: Double, _ handler: ((AccelerometerSample) -> Void)?)
}

/// A platform that can read the device's motion sensors.
public protocol MotionSensorProviding: AnyObject {
    var motionSensors: (any MotionSensorService)? { get }
}

/// A sensor that reports what tests feed it, for `MotionSensorService`.
public final class SimulatedMotionSensors: MotionSensorService {
    public var isAccelerometerAvailable = true
    public private(set) var interval: Double?
    private var handler: ((AccelerometerSample) -> Void)?

    public init() {}

    public var isRunning: Bool { handler != nil }

    public func setAccelerometerHandler(interval: Double, _ handler: ((AccelerometerSample) -> Void)?) {
        self.interval = handler == nil ? nil : interval
        self.handler = handler
    }

    /// Delivers a reading, as the sensor would.
    public func send(_ sample: AccelerometerSample) { handler?(sample) }
}

// MARK: Hover

public enum HoverPhase: Sendable { case entered, moved, exited }

/// A pointer moving over the window without touching it: a mouse, a touchpad, or a stylus near the screen
/// (Android's `ACTION_HOVER_ENTER`, `ACTION_HOVER_MOVE` and `ACTION_HOVER_EXIT`). Positions are in window
/// pixels; time is seconds since boot.
public struct PlatformHover: Sendable {
    public var phase: HoverPhase
    public var x: Float
    public var y: Float
    public var timestamp: Double
    public var tool: TouchTool
    /// A stylus's distance from the screen (`AXIS_DISTANCE`, 0 when the device can't tell), tilt from the
    /// screen's normal (`AXIS_TILT`) and orientation (`AXIS_ORIENTATION`: 0 points to the top of the screen,
    /// positive clockwise), in radians.
    public var distance: Float
    public var tilt: Float
    public var orientation: Float
    /// Android `AMETA_*` flags held as the pointer moved.
    public var modifiers: UInt32

    public init(phase: HoverPhase, x: Float, y: Float, timestamp: Double, tool: TouchTool = .mouse, distance: Float = 0,
                tilt: Float = 0, orientation: Float = 0, modifiers: UInt32 = 0) {
        self.phase = phase
        self.x = x
        self.y = y
        self.timestamp = timestamp
        self.tool = tool
        self.distance = distance
        self.tilt = tilt
        self.orientation = orientation
        self.modifiers = modifiers
    }
}

/// A client that takes hover events (UIKit's application does).
public protocol PlatformHoverClient: AnyObject {
    func platformHover(_ hover: PlatformHover)
}

/// A turn of a mouse wheel or a touchpad's scroll with the pointer over the window (Android's `ACTION_SCROLL`):
/// the pointer's position in window pixels, and the wheel's movement in notches, positive up
/// (`AXIS_VSCROLL`) and right (`AXIS_HSCROLL`).
public struct PlatformScroll: Sendable {
    public var x: Float
    public var y: Float
    public var horizontal: Float
    public var vertical: Float
    public var timestamp: Double

    public init(x: Float, y: Float, horizontal: Float = 0, vertical: Float = 0, timestamp: Double) {
        self.x = x
        self.y = y
        self.horizontal = horizontal
        self.vertical = vertical
        self.timestamp = timestamp
    }
}

/// A client that takes wheel scrolls (UIKit's application does).
public protocol PlatformScrollClient: AnyObject {
    /// Returns whether something scrolled.
    func platformScroll(_ scroll: PlatformScroll) -> Bool
}

/// The mouse pointer's look while it's over the window, for `PointerIconService`.
public enum PointerIcon: Equatable, Sendable {
    /// The system's arrow.
    case arrow
    /// A hand, over something that acts when clicked.
    case hand
    /// An I-beam, over text.
    case text
    /// Crosshairs.
    case crosshair
    case grab, grabbing
    case resizeHorizontal, resizeVertical
    /// No pointer (`UIPointerStyle.hidden()`).
    case hidden
}

public protocol PointerIconService: AnyObject {
    /// Shows `icon` for the mouse pointer over the window; returns whether the system took it.
    @discardableResult func setPointerIcon(_ icon: PointerIcon) -> Bool
}

public protocol PointerIconProviding: AnyObject {
    var pointerIcons: (any PointerIconService)? { get }
}
