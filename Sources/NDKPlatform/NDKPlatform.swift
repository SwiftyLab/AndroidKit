#if os(Android)
import Android
import CAndroidNDK
import Compositor
import Dispatch
import Rasterizer
import UIKitPlatform
#if canImport(VulkanRenderer)
import VulkanRenderer
#endif
#if canImport(AndroidJNIServices)
import AndroidJNIServices
#endif

/// UIKit's host on Android, through NativeActivity and the NDK only.
///
/// Everything runs on the activity's main thread, the thread libdispatch treats as main, so
/// `DispatchQueue.main` and `@MainActor` work: NativeActivity calls `ANativeActivity_onCreate` there,
/// which runs the app's `main()`, which calls `start(client:)`. That attaches the input queue, vsync and
/// the main dispatch queue to the thread's `ALooper` and returns; the activity's looper does the rest.
public final class NDKPlatform: Platform {
    /// The current activity. The system can destroy it and create another in the same process (see
    /// `attach(_:)`), so don't keep it. Nil from the activity's `onDestroy` until the next one attaches:
    /// NativeActivity frees it then.
    public private(set) var activity: UnsafeMutablePointer<ANativeActivity>? {
        didSet { assets.set(activity?.pointee.assetManager) }
    }
    /// The activity's asset manager, for `asset(named:)` on any thread.
    private let assets = SharedAssetManager()
    /// The app's files directory, the same for every activity: kept, as fonts are looked up on any thread while
    /// `activity` may be going away.
    let filesPath: String?
    private weak var client: (any PlatformClient)?
    private let looper: OpaquePointer
    private var window: OpaquePointer?
    private var inputQueue: OpaquePointer?
    private var contentRect = ARect()
    private var density: Int32 = 160
    private var presenter: (any SurfacePresenter)?
    private var frameRequested = false
    private var started = false
    private var resumed = false
    /// Set once a presenter from `presenterFactory` failed mid-run: later windows render in software.
    private var presenterFactoryFailed = false
    /// Makes a presenter for a new window: `VulkanPresenter` by default on Android.
    /// Returning nil (Vulkan unavailable; `VulkanPresenter` logs why) falls back to `SoftwarePresenter`, as
    /// does a presenter whose `present` fails mid-run. The system property `debug.uikit.renderer`
    /// (`software` or `vulkan`) overrides the choice: `adb shell setprop debug.uikit.renderer software`.
    nonisolated(unsafe) public static var presenterFactory: ((OpaquePointer) -> (any SurfacePresenter)?)? = defaultPresenterFactory
    /// Makes the services that need Java APIs: `JNIServices` by default on Android. Set it to nil before
    /// UIKit starts to run on the NDK alone; UIKit then falls back as `PlatformServices` describes.
    nonisolated(unsafe) public static var servicesFactory: ((UnsafeMutablePointer<ANativeActivity>) -> (any PlatformServices)?)? = defaultServicesFactory
    /// The services `servicesFactory` made, if any: made on first use (UIKit reads the accessibility settings
    /// as it launches), so set `servicesFactory` before UIKit starts, e.g. in the app delegate's initializer.
    public var services: (any PlatformServices)? {
        if !servicesMade, let activity {
            servicesMade = true
            if let factory = NDKPlatform.servicesFactory { madeServices = factory(activity) }
        }
        return madeServices
    }
    private var servicesMade = false
    /// Input queues of earlier activities that `attach(_:)` already detached from the looper.
    private var detachedQueues: Set<OpaquePointer> = []
    private var madeServices: (any PlatformServices)?

    private func dropServices() {
        servicesMade = true
        madeServices = nil
        systemInsets = nil
        #if canImport(AndroidJNIServices)
        JNIServices.activityDestroyed()
        #endif
    }

    /// Moves to an activity the system created after destroying the previous one, while the app (its
    /// `UIApplication`, windows and view controllers) lives on: the new activity's window, input queue and
    /// Java objects (the services are made again) take over, and the new window gets a new presenter.
    private func attach(_ newActivity: UnsafeMutablePointer<ANativeActivity>) {
        log(.info, "Attaching to a recreated activity")
        activity = newActivity
        window = nil
        // The previous activity may still be alive (the system destroys it later): its queue stops feeding us.
        // Its `onInputQueueDestroyed` comes later and mustn't detach it again (that dereferences a null looper).
        if let inputQueue {
            AInputQueue_detachLooper(inputQueue)
            detachedQueues.insert(inputQueue)
        }
        inputQueue = nil
        presenter = nil
        contentRect = ARect()
        activePointers = [:]
        pointerPositions = [:]
        // A frame callback or inset poll pending when the old activity died found no host and was dropped, so
        // its flag would stay set and block every later frame (a black screen) or poll.
        frameRequested = false
        insetPolling = false
        dropServices()
        servicesMade = false
        // Callbacks that ran while there was no activity may have left these set.
        frameRequested = false
        insetPolling = false
        readConfiguration()
        NDKPlatform.shared = self
        NDKPlatform.recreated = nil
        installCallbacks()
        #if canImport(AndroidJNIServices)
        // Made now rather than on first use: notifications that arrive while the app shows reach it.
        _ = localNotifications
        #endif
        client?.platformSettingsDidChange()
    }
    /// The insets the services last reported; nil without a `WindowInsetsService` (the content rect is used then).
    private var systemInsets: SystemInsets?
    /// Until when (`now()`) to re-read the insets every 0.1 s.
    private var insetPollDeadline: Double = 0
    private var insetPolling = false
    /// UIKit wants the soft keyboard (a text input is first responder).
    private var keyboardRequested = false

    nonisolated(unsafe) fileprivate static var shared: NDKPlatform?
    /// The platform whose activity was destroyed, kept for the next activity of the process to attach to.
    nonisolated(unsafe) fileprivate static var recreated: NDKPlatform?

    /// The host for the activity that launched this process; nil when not running in a NativeActivity.
    public static func make() -> NDKPlatform? {
        if let shared { return shared }
        guard let activity = auk_activity else { return nil }
        let platform = NDKPlatform(activity: activity)
        shared = platform
        return platform
    }

    private init(activity: UnsafeMutablePointer<ANativeActivity>) {
        self.activity = activity
        filesPath = activity.pointee.internalDataPath.map { String(cString: $0) }
        assets.set(activity.pointee.assetManager)
        looper = ALooper_forThread()
        readConfiguration()
        NDKPlatform.setUpFileEnvironment(activity)
    }

    // MARK: Platform

    public func start(client: any PlatformClient) {
        self.client = client
        guard !started else { return }
        started = true
        auk_activity_recreated = { activity in (NDKPlatform.recreated ?? NDKPlatform.shared)?.attach(activity) }
        _ = refreshInsets()
        installCallbacks()
        ALooper_addFd(looper, auk_dispatch_main_queue_fd(), Int32(ALOOPER_POLL_CALLBACK), Int32(ALOOPER_EVENT_INPUT), { _, _, _ in
            auk_dispatch_drain_main_queue()
            return 1
        }, nil)
    }

    public var display: DisplayInfo? {
        guard let window else { return nil }
        let w = Int(ANativeWindow_getWidth(window)), h = Int(ANativeWindow_getHeight(window))
        var insets = SIMD4<Float>.zero
        var keyboard: Float = 0
        if let systemInsets {
            insets = systemInsets.safeArea
            keyboard = systemInsets.isKeyboardVisible ? systemInsets.keyboard.z : 0
        } else if contentRect.right > contentRect.left, contentRect.bottom > contentRect.top {
            // Without the insets service: the part of the window the activity's content view leaves out. That
            // includes the keyboard (adjustResize) but not a cutout, and is nothing when drawn edge to edge.
            insets = SIMD4(Float(contentRect.top), Float(contentRect.left),
                           Float(max(0, Int32(h) - contentRect.bottom)), Float(max(0, Int32(w) - contentRect.right)))
        }
        return DisplayInfo(width: w, height: h, scale: Float(density) / 160, safeArea: insets, keyboardHeight: keyboard)
    }

    public var accessibility: (any AccessibilityService)? { services?.accessibility }
    public var textInput: (any TextInputService)? { services?.textInput }
    public var pasteboard: (any PasteboardService)? { services?.pasteboard }

    public func requestFrame() {
        guard !frameRequested else { return }
        frameRequested = true
        AChoreographer_postFrameCallback64(AChoreographer_getInstance(), { frameTimeNanos, _ in
            // The vsync callback belongs to the thread, so it can come while no activity is attached (after
            // `onDestroy`): clear the request anyway, or no frame would ever be asked for again.
            guard let host = NDKPlatform.shared ?? NDKPlatform.recreated else { return }
            host.frameRequested = false
            guard NDKPlatform.shared === host else { return }
            let t = Double(frameTimeNanos) / 1e9
            host.client?.platformFrame(timestamp: t, targetTimestamp: t + 1.0 / 60)
        }, nil)
    }

    /// Draws a frame before returning. Android shows the window once `onNativeWindowRedrawNeeded` returns, so a
    /// frame left for the next vsync would put an empty window on screen first (at launch) or a stretched one (a resize).
    private func drawNow() {
        guard window != nil else { return requestFrame() }
        let t = now()
        client?.platformFrame(timestamp: t, targetTimestamp: t + 1.0 / 60)
    }

    public func present(_ items: [DrawItem], clear: Color) {
        guard let window else { return }
        if presenter == nil { presenter = makePresenter(window: window) }
        guard let failed = presentFailing(items, clear: clear) else { return retrySkippedFrame() }
        // The presenter can't go on (e.g. the GPU was lost): tear it down first, which disconnects it from
        // the window, then draw this frame and the rest in software.
        log(.error, "The \(failed) presenter failed: switching to software rendering")
        presenterFactoryFailed = true
        presenter = nil
        let fallback = SoftwarePresenter(window: window)
        presenter = fallback
        _ = fallback.present(items, clear: clear)
    }

    /// A frame the presenter skipped (see `SurfacePresenter.skippedFrame`) is drawn again at the next vsync.
    private func retrySkippedFrame() {
        if presenter?.skippedFrame == true { requestFrame() }
    }

    /// Presents a frame; returns the presenter's name if it failed and isn't the software one. A function of
    /// its own, so no reference to the failed presenter outlives it (the caller's `presenter = nil` must end it).
    private func presentFailing(_ items: [DrawItem], clear: Color) -> String? {
        guard let current = presenter, !current.present(items, clear: clear), !(current is SoftwarePresenter) else { return nil }
        return current.name
    }

    private func makePresenter(window: OpaquePointer) -> any SurfacePresenter {
        let forced = NDKPlatform.systemProperty("debug.uikit.renderer")
        var made: (any SurfacePresenter)?
        switch forced {
        case "software":
            break
        case "vulkan":
            made = NDKPlatform.presenterFactory?(window)
            if made == nil { log(.error, "debug.uikit.renderer is vulkan, but Vulkan is unavailable") }
        default:
            if let forced { log(.warning, "Ignoring debug.uikit.renderer=\(forced): use software or vulkan") }
            if !presenterFactoryFailed { made = NDKPlatform.presenterFactory?(window) }
        }
        let result = made ?? SoftwarePresenter(window: window)
        log(.info, "Rendering with \(result.name)" + (forced.map { " (debug.uikit.renderer=\($0))" } ?? ""))
        return result
    }

    /// An Android system property (`adb shell setprop <name> <value>`), or nil when it's unset or empty.
    static func systemProperty(_ name: String) -> String? {
        guard let get = systemPropertyGet else { return nil }
        var value = [CChar](repeating: 0, count: 92) // PROP_VALUE_MAX
        let length = value.withUnsafeMutableBufferPointer { get(name, $0.baseAddress!) }
        return length > 0 ? String(cString: value) : nil
    }

    public func now() -> Double {
        var ts = timespec()
        clock_gettime(CLOCK_MONOTONIC, &ts)
        return Double(ts.tv_sec) + Double(ts.tv_nsec) / 1e9
    }

    public func asset(named path: String) -> [UInt8]? {
        assets.read(path)
    }

    public func decodeImage(_ data: [UInt8]) -> Bitmap? {
        var decoder: OpaquePointer?
        let created = data.withUnsafeBytes { AImageDecoder_createFromBuffer($0.baseAddress!, data.count, &decoder) }
        guard created == Int32(ANDROID_IMAGE_DECODER_SUCCESS), let decoder else { return nil }
        defer { AImageDecoder_delete(decoder) }
        AImageDecoder_setAndroidBitmapFormat(decoder, Int32(ANDROID_BITMAP_FORMAT_RGBA_8888.rawValue))
        let info = AImageDecoder_getHeaderInfo(decoder)
        let width = Int(AImageDecoderHeaderInfo_getWidth(info)), height = Int(AImageDecoderHeaderInfo_getHeight(info))
        let stride = width * 4
        var pixels = [UInt8](repeating: 0, count: stride * height)
        let result = pixels.withUnsafeMutableBytes { AImageDecoder_decodeImage(decoder, $0.baseAddress!, stride, $0.count) }
        guard result == Int32(ANDROID_IMAGE_DECODER_SUCCESS) else { return nil }
        return Bitmap(width: width, height: height, pixels: pixels)
    }

    public func log(_ level: LogLevel, _ message: String) {
        auk_log(level.rawValue, "UIKit", message)
    }

    public func setSoftKeyboardVisible(_ visible: Bool) {
        keyboardRequested = visible
        // An explicit request (no IMPLICIT flag): UIKit asks when a text responder becomes first responder,
        // usually after a tap, and an implicit request may be ignored.
        if services?.textInput?.setKeyboardVisible(visible) == true {
            // Done through the input method manager.
        } else if let activity {
            if visible { ANativeActivity_showSoftInput(activity, 0) } else { ANativeActivity_hideSoftInput(activity, 0) }
        }
        // The keyboard's insets change over its animation, with no native callback.
        pollInsets(for: 1.5)
    }

    public func finish() {
        guard let activity else { return }
        ANativeActivity_finish(activity)
    }

    /// Back with nothing left for UIKit to go back to: as Android 12 and later do for a launcher's root
    /// activity, the task moves to the back and the app keeps its state (a later launch is warm), rather
    /// than the activity finishing and the process ending.
    private func leaveOnBack() {
        guard let activity else { return }
        if auk_activity_move_task_to_back(activity) != 1 { finish() }
    }

    // MARK: Activity callbacks

    private func readConfiguration() {
        guard let assets = activity?.pointee.assetManager, let config = AConfiguration_new() else { return }
        defer { AConfiguration_delete(config) }
        AConfiguration_fromAssetManager(config, assets)
        let d = AConfiguration_getDensity(config)
        if d > 0, d != Int32(ACONFIGURATION_DENSITY_NONE) { density = d }
    }

    /// The platform, if `activity` is its current activity: callbacks from an activity it has moved on from
    /// are ignored (other than letting go of their input queue).
    private static func host(_ activity: UnsafeMutablePointer<ANativeActivity>?) -> NDKPlatform? {
        guard let host = shared, let activity, activity == host.activity else { return nil }
        return host
    }

    private func installCallbacks() {
        guard let callbacks = activity?.pointee.callbacks else { return }
        callbacks.pointee.onStart = { NDKPlatform.host($0)?.lifecycle(.willEnterForeground) }
        callbacks.pointee.onResume = {
            NDKPlatform.host($0)?.setResumed(true)
            NDKPlatform.host($0)?.client?.platformSettingsDidChange()
        }
        callbacks.pointee.onPause = { NDKPlatform.host($0)?.setResumed(false) }
        callbacks.pointee.onStop = { NDKPlatform.host($0)?.lifecycle(.didEnterBackground) }
        callbacks.pointee.onDestroy = { activity in
            guard let host = NDKPlatform.host(activity), let activity else { return }
            // A finishing activity (back, `finish()`) ends the app as far as UIKit is concerned. The system can
            // also destroy an activity it means to recreate (configuration changes the manifest doesn't
            // handle, "Don't keep activities"): then the app carries on in the next one.
            let finishing = auk_activity_is_finishing(activity) != 0
            if finishing { host.lifecycle(.willTerminate) }
            // The services hold the activity's Java objects, which die with it, and NativeActivity frees the
            // activity itself once this returns.
            host.dropServices()
            host.window = nil
            host.presenter = nil
            host.inputQueue = nil
            host.resumed = false
            host.activity = nil
            NDKPlatform.recreated = host
            NDKPlatform.shared = nil
            // On iOS the process ends after `willTerminate`, and an app launched again starts afresh
            // (`main()`, a new scene): so end it here too, once the activity's own `onDestroy` has returned,
            // rather than hand the next activity an app that tore itself down.
            if finishing {
                DispatchQueue.main.async {
                    auk_log(LogLevel.info.rawValue, "UIKit", "The activity finished: ending the process")
                    _exit(0)
                }
            }
        }
        callbacks.pointee.onLowMemory = { NDKPlatform.host($0)?.client?.platformMemoryWarning() }
        callbacks.pointee.onConfigurationChanged = {
            guard let host = NDKPlatform.host($0) else { return }
            host.readConfiguration()
            host.windowChanged()
            host.client?.platformSettingsDidChange()
            // After a rotation the new insets arrive a little later.
            host.pollInsets(for: 1)
            host.restoreKeyboardAfterConfigurationChange()
        }
        callbacks.pointee.onWindowFocusChanged = { activity, focused in
            guard let host = NDKPlatform.host(activity), focused != 0 else { return }
            // Settings changed in another app, and a keyboard hidden while away.
            host.insetsMayHaveChanged()
            host.client?.platformSettingsDidChange()
            // A keyboard can come back a little after focus returns (the input method's own, for the focused
            // bridge view, or `restoreKeyboardAfterConfigurationChange`'s): watch for it.
            host.pollInsets(for: 1.5)
        }
        callbacks.pointee.onContentRectChanged = { activity, rect in
            guard let host = NDKPlatform.host(activity), let rect else { return }
            host.contentRect = rect.pointee
            host.windowChanged()
        }
        callbacks.pointee.onNativeWindowCreated = { activity, window in
            guard let host = NDKPlatform.host(activity), let window else { return }
            host.window = window
            host.presenter = nil
            // The view is attached now, so the insets can be read for the first layout.
            _ = host.refreshInsets()
            if let display = host.display { host.client?.platformWindowDidAppear(display) }
            // Back from the background, or in a recreated activity: the keyboard a text input had comes back.
            host.restoreKeyboardAfterConfigurationChange()
        }
        callbacks.pointee.onNativeWindowResized = { activity, _ in NDKPlatform.host(activity)?.windowChanged() }
        callbacks.pointee.onNativeWindowRedrawNeeded = { activity, _ in NDKPlatform.host(activity)?.drawNow() }
        callbacks.pointee.onNativeWindowDestroyed = { activity, window in
            guard let host = NDKPlatform.host(activity), window == host.window else { return }
            host.presenter = nil
            host.window = nil
            host.client?.platformWindowDidDisappear()
        }
        callbacks.pointee.onInputQueueCreated = { activity, queue in
            guard let host = NDKPlatform.host(activity), let queue else { return }
            host.inputQueue = queue
            AInputQueue_attachLooper(queue, host.looper, 1, { _, _, _ in
                NDKPlatform.shared?.drainInput()
                return 1
            }, nil)
        }
        callbacks.pointee.onInputQueueDestroyed = { activity, queue in
            guard let queue else { return }
            if let platform = NDKPlatform.shared ?? NDKPlatform.recreated, platform.detachedQueues.remove(queue) != nil { return }
            AInputQueue_detachLooper(queue)
            if let host = NDKPlatform.host(activity), host.inputQueue == queue { host.inputQueue = nil }
        }
    }

    private func lifecycle(_ event: PlatformLifecycle) { client?.platformLifecycle(event) }

    private func setResumed(_ value: Bool) {
        guard value != resumed else { return }
        resumed = value
        lifecycle(value ? .didBecomeActive : .willResignActive)
    }

    /// Android hides the soft keyboard when the configuration changes (a rotation), when the app goes to the
    /// background and when it recreates the activity, but on iOS it stays up (or comes back) while a text input
    /// is first responder: once the change settles, show it again if UIKit still wants it.
    private func restoreKeyboardAfterConfigurationChange(attempts: Int = 6) {
        guard keyboardRequested, attempts > 0 else { return }
        // The input method hides it a moment after the change: check a few times.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            // No activity (it was destroyed): the next one's window restores the keyboard.
            guard let host = NDKPlatform.shared, host.keyboardRequested, host.window != nil else { return }
            // Tell UIKit what was read: once stored, the inset polling no longer sees it as a change, so a
            // keyboard that came back would otherwise stay hidden to UIKit (its frame and layout guide).
            host.insetsMayHaveChanged()
            guard host.systemInsets?.isKeyboardVisible != true else {
                host.restoreKeyboardAfterConfigurationChange(attempts: attempts - 1)
                return
            }
            // A request made while the input method is still settling can be dropped: keep checking.
            host.log(.debug, "Showing the soft keyboard again for the text input that is still first responder")
            host.setSoftKeyboardVisible(true)
            host.restoreKeyboardAfterConfigurationChange(attempts: attempts - 1)
        }
    }

    private func windowChanged() {
        _ = refreshInsets()
        presenter?.surfaceChanged()
        if let display { client?.platformWindowDidChange(display) }
    }

    // MARK: Insets

    /// Reads the insets from the services; returns whether they changed.
    private func refreshInsets() -> Bool {
        guard let new = services?.windowInsets?.currentInsets(), new != systemInsets else { return false }
        systemInsets = new
        return true
    }

    private func insetsMayHaveChanged() {
        if refreshInsets(), window != nil, let display { client?.platformWindowDidChange(display) }
    }

    /// Re-reads the insets every 0.1 s for `seconds`, then every 0.5 s while the keyboard shows (it can be
    /// dismissed with the back gesture or its own button, which native code isn't told about).
    private func pollInsets(for seconds: Double) {
        guard services?.windowInsets != nil else { return }
        insetPollDeadline = max(insetPollDeadline, now() + seconds)
        guard !insetPolling else { return }
        insetPolling = true
        schedulePoll(after: 0.1)
    }

    private func schedulePoll(after delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard let host = NDKPlatform.shared ?? NDKPlatform.recreated else { return }
            // The activity was destroyed: stop, so the next one can poll again.
            guard NDKPlatform.shared === host else { host.insetPolling = false; return }
            host.insetsMayHaveChanged()
            if host.now() < host.insetPollDeadline {
                host.schedulePoll(after: 0.1)
            } else if host.systemInsets?.isKeyboardVisible == true, host.window != nil {
                host.schedulePoll(after: 0.5)
            } else {
                host.insetPolling = false
            }
        }
    }

    // MARK: Input

    private var activePointers: [Int32: TouchPhase] = [:]
    /// Where each pointer down was last reported.
    private var pointerPositions: [Int32: (x: Float, y: Float)] = [:]

    /// Moves of pointers already down, reported before the event that ends them.
    private func deliverMoves(_ touches: [PlatformTouch]) {
        guard !touches.isEmpty else { return }
        for t in touches { pointerPositions[Int32(t.id)] = (t.x, t.y) }
        client?.platformTouches(touches)
    }

    /// Ctrl+Z goes straight to UIKit: Gboard would take back one letter at a time itself, behind the undo
    /// manager's back.
    private static func isUndoKey(_ event: OpaquePointer) -> Bool {
        Int(AInputEvent_getType(event)) == Int(AINPUT_EVENT_TYPE_KEY) && AKeyEvent_getKeyCode(event) == 54
            && AKeyEvent_getMetaState(event) & (0x1000 | 0x10000) != 0
    }

    private func drainInput() {
        guard let queue = inputQueue else { return }
        var event: OpaquePointer?
        while AInputQueue_getEvent(queue, &event) >= 0, let e = event {
            if !Self.isUndoKey(e), AInputQueue_preDispatchEvent(queue, e) != 0 { continue }
            let handled: Bool
            switch Int(AInputEvent_getType(e)) {
            case Int(AINPUT_EVENT_TYPE_MOTION): handled = handleMotion(e)
            case Int(AINPUT_EVENT_TYPE_KEY): handled = handleKey(e)
            default: handled = false
            }
            AInputQueue_finishEvent(queue, e, handled ? 1 : 0)
        }
    }

    private func handleMotion(_ e: OpaquePointer) -> Bool {
        let action = AMotionEvent_getAction(e)
        let masked = action & Int32(AMOTION_EVENT_ACTION_MASK)
        let index = Int((action & Int32(AMOTION_EVENT_ACTION_POINTER_INDEX_MASK)) >> Int32(AMOTION_EVENT_ACTION_POINTER_INDEX_SHIFT))
        let time = Double(AMotionEvent_getEventTime(e)) / 1e9
        if let hover = Self.hover(from: e, action: masked) {
            (client as? any PlatformHoverClient)?.platformHover(hover)
            return true
        }
        if masked == Int32(AMOTION_EVENT_ACTION_SCROLL) {
            guard let client = client as? any PlatformScrollClient, let scroll = Self.scroll(from: e) else { return false }
            return client.platformScroll(scroll)
        }
        let count = Int(AMotionEvent_getPointerCount(e))
        // A busy app can get a finger's lift without the moves before it (Android drops moves that pile up). iOS always
        // reports the finger moving there first, and recognizers need that to see a drag rather than a tap.
        if masked == Int32(AMOTION_EVENT_ACTION_UP) || masked == Int32(AMOTION_EVENT_ACTION_POINTER_UP) {
            let lifting = AMotionEvent_getPointerId(e, index)
            let x = AMotionEvent_getX(e, index), y = AMotionEvent_getY(e, index)
            if activePointers[lifting] != nil, let last = pointerPositions[lifting], abs(last.x - x) > 0.5 || abs(last.y - y) > 0.5 {
                deliverMoves((0..<count).compactMap { i in
                    let id = AMotionEvent_getPointerId(e, i)
                    guard activePointers[id] != nil else { return nil }
                    return PlatformTouch(id: Int(id), phase: .moved, x: AMotionEvent_getX(e, i), y: AMotionEvent_getY(e, i),
                                         timestamp: time, pressure: AMotionEvent_getPressure(e, i),
                                         majorRadius: AMotionEvent_getTouchMajor(e, i) / 2,
                                         tool: Self.tool(AMotionEvent_getToolType(e, i)))
                })
            }
        }
        var touches: [PlatformTouch] = []
        for i in 0..<count {
            let id = AMotionEvent_getPointerId(e, i)
            var phase: TouchPhase
            switch masked {
            case Int32(AMOTION_EVENT_ACTION_DOWN): phase = .began
            case Int32(AMOTION_EVENT_ACTION_POINTER_DOWN): phase = i == index ? .began : .stationary
            case Int32(AMOTION_EVENT_ACTION_MOVE): phase = .moved
            case Int32(AMOTION_EVENT_ACTION_UP): phase = .ended
            case Int32(AMOTION_EVENT_ACTION_POINTER_UP): phase = i == index ? .ended : .stationary
            case Int32(AMOTION_EVENT_ACTION_CANCEL): phase = .cancelled
            default: return false
            }
            // A pointer the client never saw begin (e.g. it went down while paused) starts now.
            if activePointers[id] == nil, phase == .moved || phase == .stationary { phase = .began }
            if phase == .ended || phase == .cancelled { activePointers[id] = nil } else { activePointers[id] = phase }
            pointerPositions[id] = activePointers[id] == nil ? nil : (AMotionEvent_getX(e, i), AMotionEvent_getY(e, i))
            let tool = Self.tool(AMotionEvent_getToolType(e, i))
            var touch = PlatformTouch(id: Int(id), phase: phase, x: AMotionEvent_getX(e, i), y: AMotionEvent_getY(e, i),
                                      timestamp: time, pressure: AMotionEvent_getPressure(e, i),
                                      majorRadius: AMotionEvent_getTouchMajor(e, i) / 2, tool: tool)
            if tool == .stylus {
                touch.tilt = AMotionEvent_getAxisValue(e, Int32(AMOTION_EVENT_AXIS_TILT), i)
                touch.orientation = AMotionEvent_getOrientation(e, i)
            }
            // Android batches the moves of one frame into one event, the earlier ones as its history.
            if phase == .moved {
                touch.history = (0..<AMotionEvent_getHistorySize(e)).map { h in
                    PlatformTouchSample(x: AMotionEvent_getHistoricalX(e, i, h), y: AMotionEvent_getHistoricalY(e, i, h),
                                        timestamp: Double(AMotionEvent_getHistoricalEventTime(e, h)) / 1e9,
                                        pressure: AMotionEvent_getHistoricalPressure(e, i, h),
                                        majorRadius: AMotionEvent_getHistoricalTouchMajor(e, i, h) / 2)
                }
            }
            touches.append(touch)
        }
        client?.platformTouches(touches)
        return true
    }

    private static func tool(_ type: Int32) -> TouchTool {
        switch type {
        case Int32(AMOTION_EVENT_TOOL_TYPE_STYLUS): return .stylus
        case Int32(AMOTION_EVENT_TOOL_TYPE_MOUSE): return .mouse
        default: return .finger
        }
    }

    private var warnedAboutCommittedText = false

    /// The down time of the last back press acted on.
    private var handledBackPress: Int64 = -1

    private func handleKey(_ e: OpaquePointer) -> Bool {
        let code = AKeyEvent_getKeyCode(e)
        let action = AKeyEvent_getAction(e)
        let down = action == Int32(AKEY_EVENT_ACTION_DOWN)
        if code == Int32(AKEYCODE_BACK) {
            // Acts once per press: hides the soft keyboard if it shows, else closes the activity unless UIKit
            // handles it. The input method sees the key too and may keep the press or the release to itself
            // (Gboard's floating toolbar keeps either), so whichever arrives first counts. A floating keyboard
            // (with no inset) can read as visible after it was hidden: only one asked for since is hidden.
            let press = AKeyEvent_getDownTime(e)
            guard press != handledBackPress, !down || AKeyEvent_getRepeatCount(e) == 0 else { return true }
            handledBackPress = press
            if keyboardRequested, systemInsets?.isKeyboardVisible == true {
                setSoftKeyboardVisible(false)
            } else if client?.platformBack() != true {
                leaveOnBack()
            }
            return true
        }
        guard let client else { return false }
        var details = KeyEventDetails(
            downTime: AKeyEvent_getDownTime(e), eventTime: AKeyEvent_getEventTime(e), action: action, keyCode: code,
            repeatCount: AKeyEvent_getRepeatCount(e), metaState: AKeyEvent_getMetaState(e), deviceId: AInputEvent_getDeviceId(e),
            scanCode: AKeyEvent_getScanCode(e), flags: AKeyEvent_getFlags(e), source: AInputEvent_getSource(e))
        let soft = details.flags & Int32(AKEY_EVENT_FLAG_SOFT_KEYBOARD) != 0
        let modifiers = UInt32(bitPattern: details.metaState)
        let time = Double(details.eventTime) / 1e9
        func key(isDown: Bool, repeatCount: Int) -> PlatformKey {
            let text = characters(for: details, modifiers: modifiers)
            return PlatformKey(code: code, isDown: isDown, characters: text.characters, modifiers: modifiers, timestamp: time,
                               charactersIgnoringModifiers: text.charactersIgnoringModifiers, isFromSoftKeyboard: soft,
                               repeatCount: repeatCount)
        }
        switch action {
        case Int32(AKEY_EVENT_ACTION_DOWN), Int32(AKEY_EVENT_ACTION_UP):
            return client.platformKey(key(isDown: down, repeatCount: Int(details.repeatCount)))
        case Int32(AKEY_EVENT_ACTION_MULTIPLE) where code != Int32(AKEYCODE_UNKNOWN):
            // One key, `repeatCount` times over.
            let count = max(1, Int(details.repeatCount))
            details.action = Int32(AKEY_EVENT_ACTION_DOWN)
            details.repeatCount = 0
            let press = key(isDown: true, repeatCount: 0)
            var release = press
            release.isDown = false
            var handled = false
            for _ in 0..<count {
                handled = client.platformKey(press) || handled
                _ = client.platformKey(release)
            }
            return handled
        default:
            // ACTION_MULTIPLE with KEYCODE_UNKNOWN: an input method committed text that no key types. The text
            // lives only in the Java KeyEvent, which the text input service can reach; it types like a soft key.
            if let text = services?.textInput?.committedText(nativeEvent: UInt(bitPattern: Int(bitPattern: UnsafeRawPointer(e)))),
               !text.isEmpty {
                let press = PlatformKey(code: code, isDown: true, characters: text, modifiers: modifiers, timestamp: time,
                                        isFromSoftKeyboard: true)
                var release = press
                release.isDown = false
                let handled = client.platformKey(press)
                _ = client.platformKey(release)
                return handled
            }
            if !warnedAboutCommittedText {
                warnedAboutCommittedText = true
                log(.warning, "The input method sent text without key codes (ACTION_MULTIPLE); NativeActivity can't pass it to native code")
            }
            return false
        }
    }

    /// What a key types: from the device's key character map through the text input service, or a US
    /// layout without one.
    private func characters(for details: KeyEventDetails, modifiers: UInt32) -> KeyCharacters {
        if let service = services?.textInput { return service.characters(for: details) }
        let shiftAndCaps = modifiers & (KeyCodes.shiftOn | KeyCodes.capsLockOn)
        return KeyCharacters(characters: KeyCodes.basicCharacters(code: details.keyCode, modifiers: modifiers) ?? "",
                             charactersIgnoringModifiers: KeyCodes.basicCharacters(code: details.keyCode, modifiers: shiftAndCaps) ?? "")
    }
}

#if canImport(AndroidJNIServices)
private let defaultServicesFactory: ((UnsafeMutablePointer<ANativeActivity>) -> (any PlatformServices)?)? = { JNIServices(activity: $0) }
#else
private let defaultServicesFactory: ((UnsafeMutablePointer<ANativeActivity>) -> (any PlatformServices)?)? = nil
#endif

/// libc's `__system_property_get`, which the Swift Android module doesn't declare.
private let systemPropertyGet: (@convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<CChar>) -> Int32)? =
    dlopen("libc.so", RTLD_NOW).flatMap { dlsym($0, "__system_property_get") }.map {
        unsafeBitCast($0, to: (@convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<CChar>) -> Int32).self)
    }

#if canImport(VulkanRenderer)
extension VulkanPresenter: SurfacePresenter {}
private let defaultPresenterFactory: ((OpaquePointer) -> (any SurfacePresenter)?)? = { window in
    // `debug.uikit.vulkan.fail_after` = N makes Vulkan fail as if the device were lost after N frames, to
    // try the software fallback.
    let failAfter = NDKPlatform.systemProperty("debug.uikit.vulkan.fail_after").flatMap { Int($0) }
    // `debug.uikit.vulkan.skip_every` = N makes every Nth frame give up as if the GPU or the display were stuck.
    let skipEvery = NDKPlatform.systemProperty("debug.uikit.vulkan.skip_every").flatMap { Int($0) }
    return VulkanPresenter(window: window, failAfterFrames: failAfter, skipEvery: skipEvery)
}
#else
private let defaultPresenterFactory: ((OpaquePointer) -> (any SurfacePresenter)?)? = nil
#endif

/// Draws frames into a window.
public protocol SurfacePresenter: AnyObject {
    var name: String { get }
    /// Draws a frame. Returns false when the presenter can't draw any more (the frame wasn't drawn), so
    /// the platform replaces it with `SoftwarePresenter` and draws the frame again.
    func present(_ items: [DrawItem], clear: Color) -> Bool
    /// Whether the last `present` gave up waiting for the display or the GPU, so its frame wasn't drawn though
    /// the presenter still works. Nothing redraws an idle app, so the platform has to ask for another frame.
    var skippedFrame: Bool { get }
    /// The window's size or configuration changed: rebuild what depends on it.
    func surfaceChanged()
}

/// Renders on the CPU and copies into the window's buffer: the fallback without Vulkan.
final class SoftwarePresenter: SurfacePresenter {
    let window: OpaquePointer
    var name: String { "software" }
    var skippedFrame: Bool { false }
    private var bitmap = Bitmap(width: 0, height: 0)
    /// `debug.uikit.frametimes` = 1 logs how long `SoftwareRenderer` takes for each frame.
    private let logsFrameTimes = NDKPlatform.systemProperty("debug.uikit.frametimes") == "1"

    private static func milliseconds() -> Double {
        var ts = timespec()
        clock_gettime(CLOCK_MONOTONIC, &ts)
        return Double(ts.tv_sec) * 1000 + Double(ts.tv_nsec) / 1e6
    }

    init(window: OpaquePointer) {
        self.window = window
        ANativeWindow_acquire(window)
        ANativeWindow_setBuffersGeometry(window, 0, 0, Int32(WINDOW_FORMAT_RGBA_8888.rawValue))
    }

    deinit { ANativeWindow_release(window) }

    func surfaceChanged() {}

    func present(_ items: [DrawItem], clear: Color) -> Bool {
        let w = Int(ANativeWindow_getWidth(window)), h = Int(ANativeWindow_getHeight(window))
        if bitmap.width != w || bitmap.height != h { bitmap = Bitmap(width: w, height: h) }
        let start = logsFrameTimes ? Self.milliseconds() : 0
        SoftwareRenderer().render(items, into: &bitmap, clear: clear)
        if logsFrameTimes {
            let ms = Self.milliseconds() - start
            auk_log(4, "UIKit", "Software frame: \(Int(ms.rounded())) ms, \(items.count) items, \(w)x\(h)")
        }
        var buffer = ANativeWindow_Buffer()
        guard ANativeWindow_lock(window, &buffer, nil) == 0, let bits = buffer.bits else { return true }
        // 4 bytes a pixel, as asked for in init; anything else (another API still holding the window) is skipped.
        guard buffer.format == Int32(WINDOW_FORMAT_RGBA_8888.rawValue) || buffer.format == Int32(WINDOW_FORMAT_RGBX_8888.rawValue) else {
            ANativeWindow_unlockAndPost(window)
            return true
        }
        let rows = min(h, Int(buffer.height)), rowBytes = min(w, Int(buffer.width)) * 4
        bitmap.pixels.withUnsafeBytes { src in
            for y in 0..<rows {
                (bits + y * Int(buffer.stride) * 4).copyMemory(from: src.baseAddress! + y * w * 4, byteCount: rowBytes)
            }
        }
        ANativeWindow_unlockAndPost(window)
        return true
    }
}
#endif
