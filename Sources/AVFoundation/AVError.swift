import Foundation
import CoreMedia

public let AVFoundationErrorDomain = "AVFoundationErrorDomain"

/// An AVFoundation error: a code in `AVFoundationErrorDomain` and the user info that explains it. AndroidKit
/// reports the codes that fit what Android's media classes say went wrong; the others are here so that code
/// matching on them compiles and behaves the same.
public struct AVError: CustomNSError, Hashable, Sendable {
    public enum Code: Int, Hashable, Sendable {
        case airPlayControllerRequiresInternet = -11856
        case airPlayReceiverRequiresInternet = -11857
        case airPlayReceiverTemporarilyUnavailable = -11882
        case applicationIsNotAuthorized = -11836
        case applicationIsNotAuthorizedToUseDevice = -11852
        case autoWhiteBalanceNotLocked = -11891
        case compositionTrackSegmentsNotContiguous = -11824
        case contentIsNotAuthorized = -11835
        case contentIsProtected = -11831
        case contentIsUnavailable = -11863
        case contentKeyRequestCancelled = -11879
        case contentNotUpdated = -11866
        case decodeFailed = -11821
        case decoderNotFound = -11833
        case decoderTemporarilyUnavailable = -11839
        case deviceAlreadyUsedByAnotherSession = -11804
        case deviceInUseByAnotherApplication = -11815
        @available(*, deprecated)
        case deviceIsNotAvailableInBackground = -11837
        case deviceLockedForConfigurationByAnotherProcess = -11817
        case deviceNotConnected = -11814
        case deviceWasDisconnected = -11808
        case diskFull = -11807
        case displayWasDisabled = -11845
        case encodeFailed = -11883
        case encoderNotFound = -11834
        case encoderTemporarilyUnavailable = -11840
        case exportFailed = -11820
        case externalPlaybackNotSupportedForAsset = -11870
        case externalSyncDeviceFrequencyHigherThanSpecified = -11895
        case externalSyncDeviceFrequencyLowerThanSpecified = -11896
        case failedToLoadMediaData = -11849
        case failedToLoadSampleData = -11881
        case failedToParse = -11853
        case fileAlreadyExists = -11823
        case fileFailedToParse = -11829
        case fileFormatNotRecognized = -11828
        case fileTypeDoesNotSupportSampleReferences = -11854
        case followExternalSyncDeviceTimedOut = -11892
        case followExternalSyncFailed = -11894
        case formatUnsupported = -11864
        case incompatibleAsset = -11848
        case incorrectlyConfigured = -11875
        case invalidCompositionTrackSegmentDuration = -11825
        case invalidCompositionTrackSegmentSourceDuration = -11827
        case invalidCompositionTrackSegmentSourceStartTime = -11826
        case invalidOutputURLPathExtension = -11843
        case invalidSampleCursor = -11880
        case invalidSourceMedia = -11822
        case invalidVideoComposition = -11841
        case malformedDepth = -11865
        case maximumDurationReached = -11810
        case maximumFileSizeReached = -11811
        case maximumNumberOfSamplesForFileFormatReached = -11813
        case maximumStillImageCaptureRequestsExceeded = -11830
        case mediaChanged = -11809
        case mediaDiscontinuity = -11812
        case mediaServicesWereReset = -11819
        case noCompatibleAlternatesForExternalDisplay = -11868
        case noDataCaptured = -11805
        case noImageAtTime = -11832
        case noLongerPlayable = -11867
        case noSmartFramingsEnabled = -11890
        case noSourceTrack = -11869
        case notEnoughSpaceForProVideoStorageReplenishment = -11897
        case operationCancelled = -11878
        case operationInterrupted = -11847
        case operationNotAllowed = -11862
        case operationNotSupportedForAsset = -11838
        case operationNotSupportedForPreset = -11871
        case outOfMemory = -11801
        case recordingAlreadyInProgress = -11859
        case referenceForbiddenByReferencePolicy = -11842
        case rosettaNotInstalled = -11877
        case sandboxExtensionDenied = -11884
        case screenCaptureFailed = -11844
        case segmentStartedWithNonSyncSample = -11876
        case serverIncorrectlyConfigured = -11850
        case sessionConfigurationChanged = -11806
        case sessionHardwareCostOverage = -11872
        case sessionNotRunning = -11803
        case sessionWasInterrupted = -11818
        case toneMappingFailed = -11885
        case torchLevelUnavailable = -11846
        case undecodableMediaData = -11855
        case unknown = -11800
        case unsupportedDeviceActiveFormat = -11873
        case unsupportedOutputSettings = -11861
        case videoCompositorFailed = -11858

    }

    public let code: Code
    nonisolated(unsafe) private let _userInfo: [String: Any]

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        _userInfo = userInfo
    }

    public static var errorDomain: String { AVFoundationErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { _userInfo }
    public var userInfo: [String: Any] { _userInfo }
    public var localizedDescription: String {
        (_userInfo[NSLocalizedDescriptionKey] as? String) ?? "The operation couldn\u{2019}t be completed. (\(Self.errorDomain) error \(code.rawValue).)"
    }

    public static func == (lhs: AVError, rhs: AVError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    // MARK: User info

    /// The device the error is about (`AVErrorDeviceKey`).
    public var device: AVCaptureDevice? { _userInfo[AVErrorDeviceKey] as? AVCaptureDevice }
    /// The time the error happened at, in the media (`AVErrorTimeKey`).
    public var time: CMTime? { Self.time(_userInfo[AVErrorTimeKey]) }
    public var fileSize: Int64? { (_userInfo[AVErrorFileSizeKey] as? NSNumber)?.int64Value ?? _userInfo[AVErrorFileSizeKey] as? Int64 }
    public var processID: Int? { (_userInfo[AVErrorPIDKey] as? NSNumber)?.intValue ?? _userInfo[AVErrorPIDKey] as? Int }
    public var recordingSuccessfullyFinished: Bool? {
        (_userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? NSNumber)?.boolValue ?? _userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool
    }
    public var mediaType: AVMediaType? {
        if let type = _userInfo[AVErrorMediaTypeKey] as? AVMediaType { return type }
        return (_userInfo[AVErrorMediaTypeKey] as? String).map(AVMediaType.init(rawValue:))
    }
    public var mediaSubtypes: [Int]? {
        if let subtypes = _userInfo[AVErrorMediaSubTypeKey] as? [Int] { return subtypes }
        return (_userInfo[AVErrorMediaSubTypeKey] as? [NSNumber])?.map(\.intValue)
    }
    public var presentationTimeStamp: CMTime? { Self.time(_userInfo[AVErrorPresentationTimeStampKey]) }
    /// The track the error is about (`AVErrorPersistentTrackIDKey`).
    public var persistentTrackID: CMPersistentTrackID? {
        (_userInfo[AVErrorPersistentTrackIDKey] as? NSNumber)?.int32Value ?? _userInfo[AVErrorPersistentTrackIDKey] as? Int32
    }
    public var fileType: AVFileType? {
        if let type = _userInfo[AVErrorFileTypeKey] as? AVFileType { return type }
        return (_userInfo[AVErrorFileTypeKey] as? String).map(AVFileType.init(rawValue:))
    }

    private static func time(_ value: Any?) -> CMTime? {
        if let time = value as? CMTime { return time }
        if let seconds = value as? Double { return CMTime(seconds: seconds, preferredTimescale: 600) }
        return nil
    }

    // MARK: Codes

    public static var airPlayControllerRequiresInternet: AVError.Code { .airPlayControllerRequiresInternet }
    public static var airPlayReceiverRequiresInternet: AVError.Code { .airPlayReceiverRequiresInternet }
    public static var airPlayReceiverTemporarilyUnavailable: AVError.Code { .airPlayReceiverTemporarilyUnavailable }
    public static var applicationIsNotAuthorized: AVError.Code { .applicationIsNotAuthorized }
    public static var applicationIsNotAuthorizedToUseDevice: AVError.Code { .applicationIsNotAuthorizedToUseDevice }
    public static var autoWhiteBalanceNotLocked: AVError.Code { .autoWhiteBalanceNotLocked }
    public static var compositionTrackSegmentsNotContiguous: AVError.Code { .compositionTrackSegmentsNotContiguous }
    public static var contentIsNotAuthorized: AVError.Code { .contentIsNotAuthorized }
    public static var contentIsProtected: AVError.Code { .contentIsProtected }
    public static var contentIsUnavailable: AVError.Code { .contentIsUnavailable }
    public static var contentKeyRequestCancelled: AVError.Code { .contentKeyRequestCancelled }
    public static var contentNotUpdated: AVError.Code { .contentNotUpdated }
    public static var decodeFailed: AVError.Code { .decodeFailed }
    public static var decoderNotFound: AVError.Code { .decoderNotFound }
    public static var decoderTemporarilyUnavailable: AVError.Code { .decoderTemporarilyUnavailable }
    public static var deviceAlreadyUsedByAnotherSession: AVError.Code { .deviceAlreadyUsedByAnotherSession }
    public static var deviceInUseByAnotherApplication: AVError.Code { .deviceInUseByAnotherApplication }
    @available(*, deprecated)
    public static var deviceIsNotAvailableInBackground: AVError.Code { .deviceIsNotAvailableInBackground }
    public static var deviceLockedForConfigurationByAnotherProcess: AVError.Code { .deviceLockedForConfigurationByAnotherProcess }
    public static var deviceNotConnected: AVError.Code { .deviceNotConnected }
    public static var deviceWasDisconnected: AVError.Code { .deviceWasDisconnected }
    public static var diskFull: AVError.Code { .diskFull }
    public static var displayWasDisabled: AVError.Code { .displayWasDisabled }
    public static var encodeFailed: AVError.Code { .encodeFailed }
    public static var encoderNotFound: AVError.Code { .encoderNotFound }
    public static var encoderTemporarilyUnavailable: AVError.Code { .encoderTemporarilyUnavailable }
    public static var exportFailed: AVError.Code { .exportFailed }
    public static var externalPlaybackNotSupportedForAsset: AVError.Code { .externalPlaybackNotSupportedForAsset }
    public static var externalSyncDeviceFrequencyHigherThanSpecified: AVError.Code { .externalSyncDeviceFrequencyHigherThanSpecified }
    public static var externalSyncDeviceFrequencyLowerThanSpecified: AVError.Code { .externalSyncDeviceFrequencyLowerThanSpecified }
    public static var failedToLoadMediaData: AVError.Code { .failedToLoadMediaData }
    public static var failedToLoadSampleData: AVError.Code { .failedToLoadSampleData }
    public static var failedToParse: AVError.Code { .failedToParse }
    public static var fileAlreadyExists: AVError.Code { .fileAlreadyExists }
    public static var fileFailedToParse: AVError.Code { .fileFailedToParse }
    public static var fileFormatNotRecognized: AVError.Code { .fileFormatNotRecognized }
    public static var fileTypeDoesNotSupportSampleReferences: AVError.Code { .fileTypeDoesNotSupportSampleReferences }
    public static var followExternalSyncDeviceTimedOut: AVError.Code { .followExternalSyncDeviceTimedOut }
    public static var followExternalSyncFailed: AVError.Code { .followExternalSyncFailed }
    public static var formatUnsupported: AVError.Code { .formatUnsupported }
    public static var incompatibleAsset: AVError.Code { .incompatibleAsset }
    public static var incorrectlyConfigured: AVError.Code { .incorrectlyConfigured }
    public static var invalidCompositionTrackSegmentDuration: AVError.Code { .invalidCompositionTrackSegmentDuration }
    public static var invalidCompositionTrackSegmentSourceDuration: AVError.Code { .invalidCompositionTrackSegmentSourceDuration }
    public static var invalidCompositionTrackSegmentSourceStartTime: AVError.Code { .invalidCompositionTrackSegmentSourceStartTime }
    public static var invalidOutputURLPathExtension: AVError.Code { .invalidOutputURLPathExtension }
    public static var invalidSampleCursor: AVError.Code { .invalidSampleCursor }
    public static var invalidSourceMedia: AVError.Code { .invalidSourceMedia }
    public static var invalidVideoComposition: AVError.Code { .invalidVideoComposition }
    public static var malformedDepth: AVError.Code { .malformedDepth }
    public static var maximumDurationReached: AVError.Code { .maximumDurationReached }
    public static var maximumFileSizeReached: AVError.Code { .maximumFileSizeReached }
    public static var maximumNumberOfSamplesForFileFormatReached: AVError.Code { .maximumNumberOfSamplesForFileFormatReached }
    public static var maximumStillImageCaptureRequestsExceeded: AVError.Code { .maximumStillImageCaptureRequestsExceeded }
    public static var mediaChanged: AVError.Code { .mediaChanged }
    public static var mediaDiscontinuity: AVError.Code { .mediaDiscontinuity }
    public static var mediaServicesWereReset: AVError.Code { .mediaServicesWereReset }
    public static var noCompatibleAlternatesForExternalDisplay: AVError.Code { .noCompatibleAlternatesForExternalDisplay }
    public static var noDataCaptured: AVError.Code { .noDataCaptured }
    public static var noImageAtTime: AVError.Code { .noImageAtTime }
    public static var noLongerPlayable: AVError.Code { .noLongerPlayable }
    public static var noSmartFramingsEnabled: AVError.Code { .noSmartFramingsEnabled }
    public static var noSourceTrack: AVError.Code { .noSourceTrack }
    public static var notEnoughSpaceForProVideoStorageReplenishment: AVError.Code { .notEnoughSpaceForProVideoStorageReplenishment }
    public static var operationCancelled: AVError.Code { .operationCancelled }
    public static var operationInterrupted: AVError.Code { .operationInterrupted }
    public static var operationNotAllowed: AVError.Code { .operationNotAllowed }
    public static var operationNotSupportedForAsset: AVError.Code { .operationNotSupportedForAsset }
    public static var operationNotSupportedForPreset: AVError.Code { .operationNotSupportedForPreset }
    public static var outOfMemory: AVError.Code { .outOfMemory }
    public static var recordingAlreadyInProgress: AVError.Code { .recordingAlreadyInProgress }
    public static var referenceForbiddenByReferencePolicy: AVError.Code { .referenceForbiddenByReferencePolicy }
    public static var rosettaNotInstalled: AVError.Code { .rosettaNotInstalled }
    public static var sandboxExtensionDenied: AVError.Code { .sandboxExtensionDenied }
    public static var screenCaptureFailed: AVError.Code { .screenCaptureFailed }
    public static var segmentStartedWithNonSyncSample: AVError.Code { .segmentStartedWithNonSyncSample }
    public static var serverIncorrectlyConfigured: AVError.Code { .serverIncorrectlyConfigured }
    public static var sessionConfigurationChanged: AVError.Code { .sessionConfigurationChanged }
    public static var sessionHardwareCostOverage: AVError.Code { .sessionHardwareCostOverage }
    public static var sessionNotRunning: AVError.Code { .sessionNotRunning }
    public static var sessionWasInterrupted: AVError.Code { .sessionWasInterrupted }
    public static var toneMappingFailed: AVError.Code { .toneMappingFailed }
    public static var torchLevelUnavailable: AVError.Code { .torchLevelUnavailable }
    public static var undecodableMediaData: AVError.Code { .undecodableMediaData }
    public static var unknown: AVError.Code { .unknown }
    public static var unsupportedDeviceActiveFormat: AVError.Code { .unsupportedDeviceActiveFormat }
    public static var unsupportedOutputSettings: AVError.Code { .unsupportedOutputSettings }
    public static var videoCompositorFailed: AVError.Code { .videoCompositorFailed }

}

/// Whether an error is an AVFoundation error with this code, as in `catch AVError.fileAlreadyExists`.
public func ~= (match: AVError.Code, error: any Error) -> Bool {
    let ns = error as NSError
    return ns.domain == AVFoundationErrorDomain && ns.code == match.rawValue
}
