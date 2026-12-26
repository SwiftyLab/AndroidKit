import Foundation
import CoreMedia
import UIKitPlatform

/// What a file output tells its delegate about a recording. All but the end have defaults that do nothing.
public protocol AVCaptureFileOutputRecordingDelegate: NSObjectProtocol {
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection])
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, startPTS: CMTime, from connections: [AVCaptureConnection])
    func fileOutput(_ output: AVCaptureFileOutput, didPauseRecordingTo fileURL: URL, from connections: [AVCaptureConnection])
    func fileOutput(_ output: AVCaptureFileOutput, didResumeRecordingTo fileURL: URL, from connections: [AVCaptureConnection])
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: (any Error)?)
}

extension AVCaptureFileOutputRecordingDelegate {
    public func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {}
    public func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, startPTS: CMTime, from connections: [AVCaptureConnection]) {}
    public func fileOutput(_ output: AVCaptureFileOutput, didPauseRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {}
    public func fileOutput(_ output: AVCaptureFileOutput, didResumeRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {}
}

/// Records a session's media into a file.
open class AVCaptureFileOutput: AVCaptureOutput, @unchecked Sendable {
    private var _url: URL?
    private var _delegate: (any AVCaptureFileOutputRecordingDelegate)?
    private var _started: Date?
    private var _pausedAt: Date?
    private var _pausedTotal: TimeInterval = 0
    private var _recording = false

    override init() { super.init() }

    override var _acceptedMediaTypes: [AVMediaType] { [.video, .audio] }

    open var maxRecordedDuration: CMTime = .invalid
    open var maxRecordedFileSize: Int64 = 0
    open var minFreeDiskSpaceLimit: Int64 = 0

    open var isRecording: Bool { _recording }
    open var isRecordingPaused: Bool { _pausedAt != nil }
    open var outputFileURL: URL? { _url }

    /// Since the recording started, less its pauses.
    open var recordedDuration: CMTime {
        guard let started = _started else { return .zero }
        let paused = _pausedTotal + (_pausedAt.map { Date().timeIntervalSince($0) } ?? 0)
        return CMTime(seconds: max(0, Date().timeIntervalSince(started) - paused), preferredTimescale: 600)
    }

    open var recordedFileSize: Int64 {
        guard let path = _url?.path, let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber else { return 0 }
        return size.int64Value
    }

    /// Records into the file URL (an existing file fails the recording, as on iOS). The delegate is called on the
    /// main queue.
    open func startRecording(to outputFileURL: URL, recordingDelegate delegate: any AVCaptureFileOutputRecordingDelegate) {
        nonisolated(unsafe) let delegate = delegate
        _onMain { self._start(outputFileURL, delegate) }
    }

    private func _fail(_ url: URL, _ delegate: any AVCaptureFileOutputRecordingDelegate, _ message: String) {
        delegate.fileOutput(self, didFinishRecordingTo: url, from: connections,
                            error: AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: message]))
    }

    private func _start(_ url: URL, _ delegate: any AVCaptureFileOutputRecordingDelegate) {
        guard !_recording else { return _fail(url, delegate, "Already recording") }
        guard url.isFileURL else { return _fail(url, delegate, "The URL isn't a file URL") }
        guard !FileManager.default.fileExists(atPath: url.path) else { return _fail(url, delegate, "A file exists at the URL") }
        guard let session = _session, let handle = session._recorder() else { return _fail(url, delegate, "The session isn't running") }
        _url = url
        _delegate = delegate
        _recording = true
        _pausedAt = nil
        _pausedTotal = 0
        session._recordingListener = { [weak self] event in self?._event(event) }
        let audio = session._hasAudioInput && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        handle.startRecording(to: url.path, audio: audio, maxSeconds: maxRecordedDuration.isNumeric ? maxRecordedDuration.seconds : 0,
                              maxBytes: maxRecordedFileSize)
    }

    private func _event(_ event: CameraSessionEvent) {
        guard let url = _url, let delegate = _delegate else { return }
        switch event {
        case .recordingStarted:
            _started = Date()
            delegate.fileOutput(self, didStartRecordingTo: url, from: connections)
            delegate.fileOutput(self, didStartRecordingTo: url, startPTS: .zero, from: connections)
        case let .recordingFinished(message):
            _recording = false
            _delegate = nil
            _session?._recordingListener = nil
            let error = message.map { AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: $0]) }
            delegate.fileOutput(self, didFinishRecordingTo: url, from: connections, error: error)
            _started = nil
        default:
            break
        }
    }

    open func stopRecording() {
        _onMain { if self._recording { self._session?._recorder()?.stopRecording() } }
    }

    /// Pauses the recording (Android 7 and later).
    open func pauseRecording() {
        _onMain {
            guard self._recording, self._pausedAt == nil, let url = self._url else { return }
            self._session?._recorder()?.pauseRecording()
            self._pausedAt = Date()
            self._delegate?.fileOutput(self, didPauseRecordingTo: url, from: self.connections)
        }
    }

    open func resumeRecording() {
        _onMain {
            guard self._recording, let paused = self._pausedAt, let url = self._url else { return }
            self._session?._recorder()?.resumeRecording()
            self._pausedTotal += Date().timeIntervalSince(paused)
            self._pausedAt = nil
            self._delegate?.fileOutput(self, didResumeRecordingTo: url, from: self.connections)
        }
    }
}

/// Records MPEG-4 movies (H.264 video and AAC audio with a microphone input) through Android's `MediaRecorder`,
/// at up to 1080p. Photos can't be taken while it records.
open class AVCaptureMovieFileOutput: AVCaptureFileOutput, @unchecked Sendable {
    /// Movies are H.264 (with AAC audio), as Android's MediaRecorder writes them here.
    open var availableVideoCodecTypes: [AVVideoCodecType] { [.h264] }
    /// Apple's ProRes external storage isn't offered here.
    open var isProVideoStorageSupported: Bool { false }

    private var _settings: [ObjectIdentifier: [String: Any]] = [:]

    public override init() { super.init() }

    /// Fragments aren't written: movies get their index when they end.
    open var movieFragmentInterval: CMTime = CMTime(seconds: 10, preferredTimescale: 1)
    open var isPrimaryConstituentDeviceSwitchingBehaviorForRecordingEnabled: Bool = false
    open var primaryConstituentDeviceSwitchingBehaviorForRecording: AVCaptureDevice.PrimaryConstituentDeviceSwitchingBehavior { .unsupported }
    open var primaryConstituentDeviceRestrictedSwitchingBehaviorConditionsForRecording: AVCaptureDevice.PrimaryConstituentDeviceRestrictedSwitchingBehaviorConditions { [] }

    /// Kept, not applied: the recorder uses H.264 at about 5 bits per pixel per second and AAC at 128 kbit/s.
    open func outputSettings(for connection: AVCaptureConnection) -> [String: Any] { _settings[ObjectIdentifier(connection)] ?? [:] }

    open func setOutputSettings(_ outputSettings: [String: Any]?, for connection: AVCaptureConnection) {
        _settings[ObjectIdentifier(connection)] = outputSettings
    }

    open func supportedOutputSettingsKeys(for connection: AVCaptureConnection) -> [String] { [] }

    open func recordsVideoOrientationAndMirroringChangesAsMetadataTrack(for connection: AVCaptureConnection) -> Bool { false }

    open func setRecordsVideoOrientationAndMirroringChangesAsMetadataTrack(_ doRecordChanges: Bool, for connection: AVCaptureConnection) {}
}
