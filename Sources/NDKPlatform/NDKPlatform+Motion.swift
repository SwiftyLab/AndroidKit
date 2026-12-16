#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

/// The accelerometer through the NDK's `ASensorManager`, on the main looper (sensors.c).
extension NDKPlatform: MotionSensorProviding {
    public var motionSensors: (any MotionSensorService)? { NDKMotionSensors.shared }
}

final class NDKMotionSensors: MotionSensorService {
    nonisolated(unsafe) static let shared = NDKMotionSensors()
    private var handler: ((AccelerometerSample) -> Void)?

    var isAccelerometerAvailable: Bool { auk_accelerometer_available() != 0 }

    func setAccelerometerHandler(interval: Double, _ handler: ((AccelerometerSample) -> Void)?) {
        self.handler = handler
        guard handler != nil else { auk_accelerometer_stop(); return }
        let started = auk_accelerometer_start(Int32(max(1000, interval * 1_000_000)), { _, x, y, z, time in
            NDKMotionSensors.shared.handler?(AccelerometerSample(x: x, y: y, z: z, timestamp: time))
        }, nil)
        if started == 0 { self.handler = nil }
    }
}

extension NDKPlatform {
    /// A hover event (`ACTION_HOVER_ENTER`, `_MOVE`, `_EXIT`) from a mouse, touchpad or stylus, or nil for any
    /// other motion event. A finger "hovering" on the touchscreen is TalkBack's touch exploration: that's left
    /// to the view, whose accessibility bridge speaks what's under the finger.
    static func hover(from e: OpaquePointer, action masked: Int32) -> PlatformHover? {
        let phase: HoverPhase
        switch masked {
        case Int32(AMOTION_EVENT_ACTION_HOVER_ENTER): phase = .entered
        case Int32(AMOTION_EVENT_ACTION_HOVER_MOVE): phase = .moved
        case Int32(AMOTION_EVENT_ACTION_HOVER_EXIT): phase = .exited
        default: return nil
        }
        guard AMotionEvent_getPointerCount(e) > 0 else { return nil }
        let touchscreen = Int32(AINPUT_SOURCE_TOUCHSCREEN)
        if AInputEvent_getSource(e) & touchscreen == touchscreen, AMotionEvent_getToolType(e, 0) == Int32(AMOTION_EVENT_TOOL_TYPE_FINGER) {
            return nil
        }
        let tool: TouchTool
        switch AMotionEvent_getToolType(e, 0) {
        case Int32(AMOTION_EVENT_TOOL_TYPE_STYLUS), Int32(AMOTION_EVENT_TOOL_TYPE_ERASER): tool = .stylus
        case Int32(AMOTION_EVENT_TOOL_TYPE_FINGER): tool = .finger
        default: tool = .mouse
        }
        return PlatformHover(phase: phase, x: AMotionEvent_getX(e, 0), y: AMotionEvent_getY(e, 0),
                             timestamp: Double(AMotionEvent_getEventTime(e)) / 1e9, tool: tool,
                             distance: AMotionEvent_getAxisValue(e, Int32(AMOTION_EVENT_AXIS_DISTANCE), 0),
                             tilt: AMotionEvent_getAxisValue(e, Int32(AMOTION_EVENT_AXIS_TILT), 0),
                             orientation: AMotionEvent_getOrientation(e, 0),
                             modifiers: UInt32(bitPattern: AMotionEvent_getMetaState(e)))
    }

    /// A turn of a mouse wheel, or a touchpad's scroll (`ACTION_SCROLL`).
    static func scroll(from e: OpaquePointer) -> PlatformScroll? {
        guard AMotionEvent_getPointerCount(e) > 0 else { return nil }
        return PlatformScroll(x: AMotionEvent_getX(e, 0), y: AMotionEvent_getY(e, 0),
                              horizontal: AMotionEvent_getAxisValue(e, Int32(AMOTION_EVENT_AXIS_HSCROLL), 0),
                              vertical: AMotionEvent_getAxisValue(e, Int32(AMOTION_EVENT_AXIS_VSCROLL), 0),
                              timestamp: Double(AMotionEvent_getEventTime(e)) / 1e9)
    }
}
#endif
