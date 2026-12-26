import Foundation

// The Live Photo view's option values (the view is in PHLivePhotoView.swift).

/// How a Live Photo badge image is drawn.
public struct PHLivePhotoBadgeOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    /// Drawn to be shown over the photo itself.
    public static var overContent: PHLivePhotoBadgeOptions { PHLivePhotoBadgeOptions(rawValue: 1 << 0) }
    /// Shows that the Live Photo is turned off.
    public static var liveOff: PHLivePhotoBadgeOptions { PHLivePhotoBadgeOptions(rawValue: 1 << 1) }
}

/// How much of a Live Photo plays.
public enum PHLivePhotoViewPlaybackStyle: Int, @unchecked Sendable {
    case undefined = 0
    /// All of it, with sound.
    case full = 1
    /// A short part, without sound.
    case hint = 2
}
