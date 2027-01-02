// The capture notification names under their Objective-C spellings, as `NSNotification.Name.AVCaptureSessionDidStartRunning`.
// Each is the same name the capture classes post under, so observers written either way see the same notifications.

import Foundation

extension NSNotification.Name {
    public static var AVCaptureDeviceSubjectAreaDidChange: NSNotification.Name { AVCaptureDevice.subjectAreaDidChangeNotification }
    public static var AVCaptureDeviceWasConnected: NSNotification.Name { AVCaptureDevice.wasConnectedNotification }
    public static var AVCaptureDeviceWasDisconnected: NSNotification.Name { AVCaptureDevice.wasDisconnectedNotification }
    public static var AVCaptureInputPortFormatDescriptionDidChange: NSNotification.Name {
        AVCaptureInput.Port.formatDescriptionDidChangeNotification
    }
    public static var AVCaptureSessionDidStartRunning: NSNotification.Name { AVCaptureSession.didStartRunningNotification }
    public static var AVCaptureSessionDidStopRunning: NSNotification.Name { AVCaptureSession.didStopRunningNotification }
    public static var AVCaptureSessionInterruptionEnded: NSNotification.Name { AVCaptureSession.interruptionEndedNotification }
    public static var AVCaptureSessionRuntimeError: NSNotification.Name { AVCaptureSession.runtimeErrorNotification }
    public static var AVCaptureSessionWasInterrupted: NSNotification.Name { AVCaptureSession.wasInterruptedNotification }
}
