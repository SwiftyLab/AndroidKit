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

    /// Metadata for the next recording. Android's recorder writes one item into the MP4: a location
    /// (`quickTimeMetadataLocationISO6709` or `commonIdentifierLocation`, as an ISO 6709 string such as
    /// "+48.8577+002.2950/"); the others are kept here but not written.
    open var metadata: [AVMetadataItem]?

    /// The latitude and longitude of the metadata's location item.
    var _recordingLocation: (latitude: Double, longitude: Double)? {
        let ids: [AVMetadataIdentifier] = [.quickTimeMetadataLocationISO6709, .commonIdentifierLocation]
        guard let item = metadata?.first(where: { $0.identifier.map(ids.contains) ?? ($0.commonKey == .commonKeyLocation) }),
              let text = item.stringValue else { return nil }
        return Self._iso6709(text)
    }

    /// The latitude and longitude at the start of an ISO 6709 string: signed degrees ("+48.8577+002.2950"), or
    /// degrees with minutes ("+4851.46+00217.70") or seconds ("+485127.7+0021742.0"); nil for anything else.
    static func _iso6709(_ text: String) -> (latitude: Double, longitude: Double)? {
        var parts: [String] = []
        for ch in text {
            if ch == "+" || ch == "-" {
                if parts.count == 3 { break }
                parts.append(String(ch))
            } else if ch.isNumber || ch == "." {
                guard !parts.isEmpty else { return nil }
                parts[parts.count - 1].append(ch)
            } else {
                break
            }
        }
        guard parts.count >= 2 else { return nil }
        func degrees(_ s: String, degreeDigits: Int) -> Double? {
            let sign: Double = s.first == "-" ? -1 : 1
            let body = s.dropFirst()
            let whole = body.split(separator: ".", maxSplits: 1).first.map(String.init) ?? ""
            guard let value = Double(body) else { return nil }
            switch whole.count {
            case degreeDigits: return sign * value
            case degreeDigits + 2:
                let d = (value / 100).rounded(.towardZero)
                return sign * (d + (value - d * 100) / 60)
            case degreeDigits + 4:
                let d = (value / 10000).rounded(.towardZero)
                let m = ((value - d * 10000) / 100).rounded(.towardZero)
                return sign * (d + m / 60 + (value - d * 10000 - m * 100) / 3600)
            default: return nil
            }
        }
        guard let latitude = degrees(parts[0], degreeDigits: 2), let longitude = degrees(parts[1], degreeDigits: 3),
              abs(latitude) <= 90, abs(longitude) <= 180 else { return nil }
        return (latitude, longitude)
    }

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
        let location = _recordingLocation
        handle.setRecordingLocation(latitude: location?.latitude ?? 0, longitude: location?.longitude ?? 0, set: location != nil)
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
    /// `.unsupported` until set with `setPrimaryConstituentDeviceSwitchingBehaviorForRecording`.
    open private(set) var primaryConstituentDeviceSwitchingBehaviorForRecording: AVCaptureDevice.PrimaryConstituentDeviceSwitchingBehavior = .unsupported

    /// Needs `isPrimaryConstituentDeviceSwitchingBehaviorForRecordingEnabled`. Android switches a logical camera's
    /// lenses itself while recording, so only `.auto` with no restrictions can be chosen; anything else stops the
    /// app, as iOS raises.
    open func setPrimaryConstituentDeviceSwitchingBehaviorForRecording(
        _ switchingBehavior: AVCaptureDevice.PrimaryConstituentDeviceSwitchingBehavior,
        restrictedSwitchingBehaviorConditions: AVCaptureDevice.PrimaryConstituentDeviceRestrictedSwitchingBehaviorConditions
    ) {
        precondition(isPrimaryConstituentDeviceSwitchingBehaviorForRecordingEnabled,
                     "AVFoundation: switching behavior for recording needs isPrimaryConstituentDeviceSwitchingBehaviorForRecordingEnabled (NSInvalidArgumentException)")
        precondition(switchingBehavior == .auto && restrictedSwitchingBehaviorConditions.isEmpty,
                     "AVFoundation: Android switches a logical camera's lenses itself; only .auto is supported (NSInvalidArgumentException)")
        primaryConstituentDeviceSwitchingBehaviorForRecording = switchingBehavior
    }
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
