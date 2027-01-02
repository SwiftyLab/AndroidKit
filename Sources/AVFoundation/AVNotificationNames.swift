// The asset and playback notification names under their Objective-C spellings, as `NSNotification.Name.AVAssetDurationDidChange`.

import Foundation

extension NSNotification.Name {
    public static let AVAssetChapterMetadataGroupsDidChange = NSNotification.Name("AVAssetChapterMetadataGroupsDidChangeNotification")
    public static let AVAssetContainsFragmentsDidChange = NSNotification.Name("AVAssetContainsFragmentsDidChangeNotification")
    public static let AVAssetDurationDidChange = NSNotification.Name("AVAssetDurationDidChangeNotification")
    public static let AVAssetMediaSelectionGroupsDidChange = NSNotification.Name("AVAssetMediaSelectionGroupsDidChangeNotification")
    public static let AVAssetTrackSegmentsDidChange = NSNotification.Name("AVAssetTrackSegmentsDidChangeNotification")
    public static let AVAssetTrackTimeRangeDidChange = NSNotification.Name("AVAssetTrackTimeRangeDidChangeNotification")
    public static let AVAssetTrackTrackAssociationsDidChange = NSNotification.Name("AVAssetTrackTrackAssociationsDidChangeNotification")
    public static let AVAssetWasDefragmented = NSNotification.Name("AVAssetWasDefragmentedNotification")
    public static let AVFragmentedMovieContainsMovieFragmentsDidChange = NSNotification.Name("AVFragmentedMovieContainsMovieFragmentsDidChangeNotification")
    public static let AVFragmentedMovieDurationDidChange = NSNotification.Name("AVFragmentedMovieDurationDidChangeNotification")
    public static let AVFragmentedMovieTrackSegmentsDidChange = NSNotification.Name("AVFragmentedMovieTrackSegmentsDidChangeNotification")
    public static let AVFragmentedMovieTrackTimeRangeDidChange = NSNotification.Name("AVFragmentedMovieTrackTimeRangeDidChangeNotification")
    public static let AVFragmentedMovieWasDefragmented = NSNotification.Name("AVFragmentedMovieWasDefragmentedNotification")
    public static let AVPlayerInterstitialEventMonitorScheduleRequestCompleted = NSNotification.Name("AVPlayerInterstitialEventMonitorScheduleRequestCompletedNotification")
    public static let AVRouteDetectorMultipleRoutesDetectedDidChange = NSNotification.Name("AVRouteDetectorMultipleRoutesDetectedDidChangeNotification")
    public static let AVSampleBufferDisplayLayerFailedToDecode = NSNotification.Name("AVSampleBufferDisplayLayerFailedToDecodeNotification")
    public static let AVSampleBufferDisplayLayerOutputObscuredDueToInsufficientExternalProtectionDidChange = NSNotification.Name("AVSampleBufferDisplayLayerOutputObscuredDueToInsufficientExternalProtectionDidChangeNotification")
    public static let AVSampleBufferDisplayLayerReadyForDisplayDidChange = NSNotification.Name("AVSampleBufferDisplayLayerReadyForDisplayDidChangeNotification")
    public static let AVSampleBufferDisplayLayerRequiresFlushToResumeDecodingDidChange = NSNotification.Name("AVSampleBufferDisplayLayerRequiresFlushToResumeDecodingDidChangeNotification")
    @available(*, deprecated)
    public static let AVPlayerAvailableHDRModesDidChange = NSNotification.Name("AVPlayerAvailableHDRModesDidChangeNotification")
    @available(*, deprecated)
    public static let AVSampleBufferAudioRendererOutputConfigurationDidChange = NSNotification.Name("AVSampleBufferAudioRendererOutputConfigurationDidChangeNotification")
    @available(*, deprecated)
    public static let AVSampleBufferAudioRendererWasFlushedAutomatically = NSNotification.Name("AVSampleBufferAudioRendererWasFlushedAutomaticallyNotification")
    @available(*, deprecated, message: "Use AVPlayerInterstitialEventMonitor.assetListResponseStatusDidChangeNotification instead.")
    public static var AVPlayerInterstitialEventMonitorAssetListResponseStatusDidChange: NSNotification.Name { NSNotification.Name("AVPlayerInterstitialEventMonitorAssetListResponseStatusDidChangeNotification") }
    @available(*, deprecated, message: "Use AVPlayerItem.didPlayToEndTimeNotification instead.")
    public static var AVPlayerItemDidPlayToEndTime: NSNotification.Name { AVPlayerItem.didPlayToEndTimeNotification }
    @available(*, deprecated, message: "Use AVPlayerItem.failedToPlayToEndTimeNotification instead.")
    public static var AVPlayerItemFailedToPlayToEndTime: NSNotification.Name { AVPlayerItem.failedToPlayToEndTimeNotification }
    @available(*, deprecated, message: "Use AVPlayerItem.newAccessLogEntryNotification instead.")
    public static var AVPlayerItemNewAccessLogEntry: NSNotification.Name { AVPlayerItem.newAccessLogEntryNotification }
    @available(*, deprecated, message: "Use AVPlayerItem.newErrorLogEntryNotification instead.")
    public static var AVPlayerItemNewErrorLogEntry: NSNotification.Name { AVPlayerItem.newErrorLogEntryNotification }
    @available(*, deprecated, message: "Use AVPlayerItem.playbackStalledNotification instead.")
    public static var AVPlayerItemPlaybackStalled: NSNotification.Name { AVPlayerItem.playbackStalledNotification }
    @available(*, deprecated, message: "Use AVPlayerItem.timeJumpedNotification instead.")
    public static var AVPlayerItemTimeJumped: NSNotification.Name { AVPlayerItem.timeJumpedNotification }
}
