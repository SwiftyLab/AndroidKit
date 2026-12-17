import Compositor
import Foundation
import Rasterizer

/// A platform without a screen, for tests: frames render on the CPU into `lastFrame`, and tests drive
/// vsync and input by calling the client directly (or through `deliverFrame` and `touch`).
public final class HeadlessPlatform: Platform {
    public private(set) weak var client: (any PlatformClient)?
    public var display: DisplayInfo?
    public private(set) var frameRequested = false
    /// The last presented frame, rendered in software.
    public private(set) var lastFrame: Bitmap?
    public private(set) var lastItems: [DrawItem] = []
    /// Whether to rasterize presented frames (slower; off when only draw lists matter).
    public var rendersFrames = true
    public var fontDirectories: [String]
    public var assetDirectory: String?
    /// The system's default font; nil by default, so UIKit looks for Roboto.
    public var systemFont: FontFile?
    /// What `log(_:_:)` got, from any thread.
    public var logs: [(LogLevel, String)] {
        get { logLock.withLock { logged } }
        set { logLock.withLock { logged = newValue } }
    }
    private var logged: [(LogLevel, String)] = []
    private let logLock = NSLock()
    /// What `setSoftKeyboardVisible` was asked, in order.
    public var softKeyboardRequests: [Bool] = []
    public var isSoftKeyboardVisible: Bool { softKeyboardRequests.last ?? false }
    /// Fakes of the platform services; nil by default, so UIKit uses its fallbacks.
    public var accessibility: (any AccessibilityService)?
    public var textInput: (any TextInputService)?
    public var pasteboard: (any PasteboardService)?
    /// Haptics (see Haptics.swift); nil by default.
    public var haptics: (any HapticsService)?
    private var clock: Double = 0

    public init(display: DisplayInfo = DisplayInfo(width: 390, height: 844, scale: 1),
                fontDirectories: [String] = ["/usr/share/fonts", "/system/fonts"], assetDirectory: String? = nil) {
        self.display = display
        self.fontDirectories = fontDirectories
        self.assetDirectory = assetDirectory
    }

    public func start(client: any PlatformClient) {
        self.client = client
        if let display { client.platformWindowDidAppear(display) }
    }

    public func requestFrame() { frameRequested = true }

    /// Runs one vsync if the client asked for one; returns whether it did.
    @discardableResult
    public func deliverFrame(advancing seconds: Double = 1.0 / 60) -> Bool {
        guard frameRequested else { return false }
        frameRequested = false
        clock += seconds
        client?.platformFrame(timestamp: clock, targetTimestamp: clock + seconds)
        return true
    }

    /// Sends a touch at a point in pixels.
    public func touch(id: Int = 0, _ phase: TouchPhase, x: Float, y: Float) {
        client?.platformTouches([PlatformTouch(id: id, phase: phase, x: x, y: y, timestamp: clock)])
    }

    /// Sends a key press or release; returns whether UIKit handled it.
    @discardableResult
    public func key(_ key: PlatformKey) -> Bool {
        client?.platformKey(key) ?? false
    }

    public func present(_ items: [DrawItem], clear: Color) {
        lastItems = items
        guard rendersFrames, let display else { return }
        var bitmap = Bitmap(width: display.width, height: display.height)
        SoftwareRenderer().render(items, into: &bitmap, clear: clear)
        lastFrame = bitmap
    }

    public func now() -> Double { clock }

    public func systemFontFile() -> FontFile? { systemFont }

    public func fontFiles() -> [FontFile] {
        var result: [FontFile] = []
        for dir in fontDirectories {
            guard let e = FileManager.default.enumerator(atPath: dir) else { continue }
            for case let rel as String in e {
                let lower = rel.lowercased()
                guard lower.hasSuffix(".ttf") || lower.hasSuffix(".otf") || lower.hasSuffix(".ttc") else { continue }
                let bold = lower.contains("bold"), italic = lower.contains("italic") || lower.contains("oblique")
                result.append(FontFile(path: dir + "/" + rel, weight: bold ? 700 : 400, italic: italic))
            }
        }
        return result
    }

    public func asset(named path: String) -> [UInt8]? {
        guard let dir = assetDirectory, let data = FileManager.default.contents(atPath: dir + "/" + path) else { return nil }
        return [UInt8](data)
    }

    /// Decodes image files for tests that set it; without it nothing decodes, and tests build images from bitmaps.
    public var imageDecoder: (([UInt8]) -> Bitmap?)?
    public func decodeImage(_ data: [UInt8]) -> Bitmap? { imageDecoder?(data) }

    public func log(_ level: LogLevel, _ message: String) { logLock.withLock { logged.append((level, message)) } }
    public func setSoftKeyboardVisible(_ visible: Bool) { softKeyboardRequests.append(visible) }
    public func finish() {}
}
