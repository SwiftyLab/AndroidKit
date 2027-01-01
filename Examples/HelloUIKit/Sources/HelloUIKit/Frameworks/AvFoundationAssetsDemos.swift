import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var avFoundationAssets: [FrameworkDemo] {
        guard #available(iOS 18.0, *) else { return [] }
        return [
            FrameworkDemo(title: "Asset inspector", subtitle: "load(.duration, .tracks), track sizes, rates and metadata") {
                AVFoundationAssetsInspectorViewController()
            },
            FrameworkDemo(title: "Thumbnails", subtitle: "AVAssetImageGenerator frames along a video") {
                AVFoundationAssetsThumbnailsViewController()
            },
            FrameworkDemo(title: "Queue and looper", subtitle: "AVQueuePlayer, AVPlayerLooper and boundary time observers") {
                AVFoundationAssetsQueueViewController()
            },
            FrameworkDemo(title: "Trim and export", subtitle: "AVAssetExportSession copying a clip into a new file") {
                AVFoundationAssetsExportViewController()
            },
            FrameworkDemo(title: "Reader and writer", subtitle: "AVAssetReader sample counts, sample cursors and an AVAssetWriter tone") {
                AVFoundationAssetsReaderWriterViewController()
            },
            FrameworkDemo(title: "Composition editor", subtitle: "AVMutableComposition segments: insert, cut, slow down") {
                AVFoundationAssetsCompositionViewController()
            },
            FrameworkDemo(title: "Streams and downloads", subtitle: "HLS variants, media selection options and AVAssetDownloadURLSession") {
                AVFoundationAssetsStreamViewController()
            },
            FrameworkDemo(title: "Video composition", subtitle: "AVVideoComposition layer ramps drawn by AVAssetImageGenerator") {
                AVFoundationAssetsVideoCompositionViewController()
            },
            FrameworkDemo(title: "Metadata identifiers", subtitle: "AVMetadataItem keys, key spaces and common keys") {
                AVFoundationAssetsMetadataViewController()
            },
        ]
    }
}
