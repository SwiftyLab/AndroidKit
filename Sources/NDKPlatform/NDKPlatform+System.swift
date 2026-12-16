#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform
import Rasterizer

/// The system service comes from the JNI services, and so does the appearance (night mode, layout direction):
/// the activity's Java `Configuration` is current when `onConfigurationChanged` runs. Without the services the
/// NDK's configuration serves, which is right at launch but goes stale after a change. The files directory is
/// `ANativeActivity.internalDataPath`.
extension NDKPlatform: SystemPlatform {
    public var system: (any SystemService)? { (services as? any SystemServicesProviding)?.system }

    public var appearance: SystemAppearance {
        if let appearance = system?.systemAppearance() {
            NDKPlatform.lastAppearance = appearance
            return appearance
        }
        guard let assets = activity?.pointee.assetManager, let config = AConfiguration_new() else { return NDKPlatform.lastAppearance }
        defer { AConfiguration_delete(config) }
        AConfiguration_fromAssetManager(config, assets)
        let appearance = SystemAppearance(
            isDark: AConfiguration_getUiModeNight(config) == Int32(ACONFIGURATION_UI_MODE_NIGHT_YES),
            isRightToLeft: AConfiguration_getLayoutDirection(config) == Int32(ACONFIGURATION_LAYOUTDIR_RTL))
        NDKPlatform.lastAppearance = appearance
        return appearance
    }

    public var filesDirectory: String? {
        if let path = activity?.pointee.internalDataPath { NDKPlatform.lastFilesDirectory = String(cString: path) }
        return NDKPlatform.lastFilesDirectory
    }

    /// `AndroidBitmap_compress` (API 30), from premultiplied sRGB RGBA.
    public func encodeImage(_ bitmap: Bitmap, format: ImageFileFormat, quality: Int) -> [UInt8]? {
        guard bitmap.width > 0, bitmap.height > 0 else { return nil }
        var info = AndroidBitmapInfo()
        info.width = UInt32(bitmap.width)
        info.height = UInt32(bitmap.height)
        info.stride = UInt32(bitmap.width * 4)
        info.format = Int32(ANDROID_BITMAP_FORMAT_RGBA_8888.rawValue)
        info.flags = UInt32(ANDROID_BITMAP_FLAGS_ALPHA_PREMUL)
        let compressFormat = format == .png ? ANDROID_BITMAP_COMPRESS_FORMAT_PNG : ANDROID_BITMAP_COMPRESS_FORMAT_JPEG
        final class Sink { var bytes: [UInt8] = [] }
        let sink = Sink()
        let context = Unmanaged.passUnretained(sink).toOpaque()
        let result = withExtendedLifetime(sink) {
            bitmap.pixels.withUnsafeBytes { pixels in
                AndroidBitmap_compress(&info, Int32(ADATASPACE_SRGB.rawValue), pixels.baseAddress, Int32(compressFormat.rawValue),
                                       Int32(max(0, min(100, quality))), context) { context, data, size in
                    guard let context, let data else { return false }
                    let sink = Unmanaged<Sink>.fromOpaque(context).takeUnretainedValue()
                    sink.bytes.append(contentsOf: UnsafeRawBufferPointer(start: data, count: size))
                    return true
                }
            }
        }
        guard result == Int32(ANDROID_BITMAP_RESULT_SUCCESS), !sink.bytes.isEmpty else { return nil }
        return sink.bytes
    }

    /// What the last activity reported, for the moments between activities.
    nonisolated(unsafe) private static var lastAppearance = SystemAppearance()
    nonisolated(unsafe) private static var lastFilesDirectory: String?
}
#endif
