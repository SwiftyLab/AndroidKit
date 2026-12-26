import Foundation

#if !canImport(Darwin)
// Android's Foundation has no key-value coding, so `NSSortDescriptor(key:ascending:)` (UIKitFoundationShims)
// reads keys with `value(forKey:)`, which finds only stored properties by itself. Assets answer the keys a fetch
// sorts them by here.

extension PHAsset: KeyValueCodingUndefinedKeys {
    /// `PHAsset`'s properties by their iOS names: `creationDate`, `modificationDate`, `pixelWidth`, `pixelHeight`,
    /// `duration`, `mediaType`, `mediaSubtypes`, `isFavorite` (or `favorite`), `isHidden` (or `hidden`),
    /// `sourceType` and `burstIdentifier`; enumerations as their raw values. Nil for any other key, which leaves
    /// the order unchanged where iOS would raise an exception.
    public func value(forUndefinedKey key: String) -> Any? {
        switch key {
        case "creationDate": return creationDate
        case "modificationDate": return modificationDate
        case "pixelWidth": return pixelWidth
        case "pixelHeight": return pixelHeight
        case "duration": return duration
        case "mediaType": return mediaType.rawValue
        case "mediaSubtypes": return mediaSubtypes.rawValue
        case "isFavorite", "favorite": return isFavorite
        case "isHidden", "hidden": return isHidden
        case "sourceType": return sourceType.rawValue
        case "burstIdentifier": return burstIdentifier
        default: return nil
        }
    }

    /// Assets are read-only.
    public func setValue(_ value: Any?, forUndefinedKey key: String) {}
}
#endif
