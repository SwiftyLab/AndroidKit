import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var avFoundationCapture: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Camera", subtitle: "Preview, photos, torch, zoom, focus and movie recording") {
                CaptureCameraDemoViewController()
            },
            FrameworkDemo(title: "Cameras on this device", subtitle: "AVCaptureDevice discovery, formats and ranges") {
                CaptureDevicesDemoViewController()
            },
            FrameworkDemo(title: "Manual camera", subtitle: "Custom exposure, lens position, frame-rate picker and white balance lock") {
                ManualCameraDemoViewController()
            },
            FrameworkDemo(title: "Microphone samples", subtitle: "AVCaptureAudioDataOutput sample buffers and audio channel levels") {
                MicrophoneSamplesDemoViewController()
            },
            FrameworkDemo(title: "External storage", subtitle: "AVExternalStorageDevice volumes and next file names") {
                ExternalStorageDemoViewController()
            },
            FrameworkDemo(title: "Captions", subtitle: "AVCaption styles, grouping and AVCaptionRenderer") {
                CaptionsDemoViewController()
            },
            FrameworkDemo(title: "Timecodes and audio mixes", subtitle: "AVCaptureTimecode counting and volume ramps") {
                TimecodeMixDemoViewController()
            },
            FrameworkDemo(title: "Speech synthesis", subtitle: "AVSpeechSynthesizer voices, rate, pitch, pausing and word ranges") {
                SpeechSynthesisDemoViewController()
            },
            FrameworkDemo(title: "Audio engine", subtitle: "AVAudioEngine with a source node, a player node, the mixer and a tap") {
                AudioEngineDemoViewController()
            },
            FrameworkDemo(title: "Audio effects", subtitle: "EQ, distortion, delay, reverb and time-pitch units, and AVAudioConverter") {
                AudioEffectsDemoViewController()
            },
        ]
    }
}
