import Foundation
import CoreGraphics
import CoreMedia

/// A property of an asset, track or metadata item that loads asynchronously, named by its key.
public class AVAnyAsyncProperty: CustomStringConvertible, @unchecked Sendable {
    let key: String

    init(key: String) { self.key = key }

    public var description: String { "AVAnyAsyncProperty(\(key))" }
}

/// An asynchronously loaded property of `Root`, whatever its value's type.
public class AVPartialAsyncProperty<Root>: AVAnyAsyncProperty, @unchecked Sendable {
    public override var description: String { "AVPartialAsyncProperty<\(Root.self)>(\(key))" }
}

/// An asynchronously loaded property of `Root` with a value of type `Value`: pass it to `load(_:)`.
public class AVAsyncProperty<Root, Value>: AVPartialAsyncProperty<Root>, @unchecked Sendable {
    let loader: @Sendable (Root) async throws -> Value

    init(key: String, loader: @escaping @Sendable (Root) async throws -> Value) {
        self.loader = loader
        super.init(key: key)
    }

    public override var description: String { "AVAsyncProperty<\(Root.self), \(Value.self)>(\(key))" }

    /// Where a property's loading is.
    @frozen public enum Status: CustomStringConvertible {
        case notYetLoaded
        case loading
        case loaded(Value)
        case failed(NSError)

        public var description: String {
            switch self {
            case .notYetLoaded: return "notYetLoaded"
            case .loading: return "loading"
            case .loaded(let value): return "loaded(\(value))"
            case .failed(let error): return "failed(\(error))"
            }
        }
    }
}

extension AVAsyncProperty.Status: Equatable where Value: Equatable {
    public static func == (lhs: AVAsyncProperty<Root, Value>.Status, rhs: AVAsyncProperty<Root, Value>.Status) -> Bool {
        switch (lhs, rhs) {
        case (.notYetLoaded, .notYetLoaded), (.loading, .loading): return true
        case (.loaded(let a), .loaded(let b)): return a == b
        case (.failed(let a), .failed(let b)): return a.domain == b.domain && a.code == b.code
        default: return false
        }
    }
}

/// A type whose properties load asynchronously: assets, tracks and metadata items.
public protocol AVAsynchronousKeyValueLoading {
    @available(*, deprecated, message: "Use status(of:) instead")
    func statusOfValue(forKey key: String, error outError: UnsafeMutablePointer<NSError?>?) -> AVKeyValueStatus

    @available(*, deprecated, message: "Use load(_:) instead")
    func loadValuesAsynchronously(forKeys keys: [String], completionHandler handler: (@Sendable () -> Void)?)
}

/// Where a loadable object keeps the properties it has loaded.
final class _AsyncValues: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Result<Any, NSError>] = [:]
    private var loading: Set<String> = []

    func value(_ key: String) -> Result<Any, NSError>? { lock.withLock { values[key] } }
    func isLoading(_ key: String) -> Bool { lock.withLock { loading.contains(key) } }
    func start(_ key: String) { lock.withLock { _ = loading.insert(key) } }
    func finish(_ key: String, _ result: Result<Any, NSError>) {
        lock.withLock {
            loading.remove(key)
            values[key] = result
        }
    }
    func cancel() { lock.withLock { loading.removeAll() } }
}

protocol _AsyncValueStoring: AnyObject {
    var _asyncValues: _AsyncValues { get }
}

extension AVAsynchronousKeyValueLoading {
    /// Loads the property (once: later loads give the same value) and returns its value.
    public func load<T>(_ property: AVAsyncProperty<Self, T>, isolation: isolated (any Actor)? = #isolation) async throws -> T {
        let store = (self as AnyObject as? _AsyncValueStoring)?._asyncValues
        if let cached = store?.value(property.key) {
            switch cached {
            case .success(let value): if let value = value as? T { return value }
            case .failure(let error): throw error
            }
        }
        store?.start(property.key)
        do {
            let value = try await property.loader(self)
            store?.finish(property.key, .success(value))
            return value
        } catch {
            store?.finish(property.key, .failure(error as NSError))
            throw error
        }
    }

    /// Loads several properties and returns their values in the same order.
    public func load<A, B, each C>(_ firstProperty: AVAsyncProperty<Self, A>, _ secondProperty: AVAsyncProperty<Self, B>,
                                   _ properties: repeat AVAsyncProperty<Self, each C>,
                                   isolation: isolated (any Actor)? = #isolation) async throws -> (A, B, repeat each C) {
        let a = try await load(firstProperty, isolation: isolation)
        let b = try await load(secondProperty, isolation: isolation)
        return (a, b, repeat try await load(each properties, isolation: isolation))
    }

    /// The property's loading state now, without loading it.
    public func status<T>(of property: AVAsyncProperty<Self, T>) -> AVAsyncProperty<Self, T>.Status {
        guard let store = (self as AnyObject as? _AsyncValueStoring)?._asyncValues else { return .notYetLoaded }
        switch store.value(property.key) {
        case .success(let value)?: return (value as? T).map { .loaded($0) } ?? .notYetLoaded
        case .failure(let error)?: return .failed(error)
        case nil: return store.isLoading(property.key) ? .loading : .notYetLoaded
        }
    }

    /// Loads the values of the keys (all of them at once here) and returns when they're loaded.
    @available(*, deprecated, message: "Use load(_:) instead")
    public func loadValues(forKeys keys: [String]) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            loadValuesAsynchronously(forKeys: keys) { continuation.resume() }
        }
    }
}

// MARK: Asset properties

extension AVPartialAsyncProperty where Root: AVAsset {
    private static func asset<V>(_ key: String, _ get: @escaping @Sendable (AVAsset, _AssetInfo) -> V) -> AVAsyncProperty<Root, V> {
        AVAsyncProperty(key: key) { asset in get(asset, try await asset._loadInfo()) }
    }

    public static var duration: AVAsyncProperty<Root, CMTime> { asset("duration") { $1.duration } }
    public static var preferredRate: AVAsyncProperty<Root, Float> { asset("preferredRate") { $1.preferredRate } }
    public static var preferredVolume: AVAsyncProperty<Root, Float> { asset("preferredVolume") { $1.preferredVolume } }
    public static var preferredTransform: AVAsyncProperty<Root, CGAffineTransform> { asset("preferredTransform") { $1.preferredTransform } }
    public static var minimumTimeOffsetFromLive: AVAsyncProperty<Root, CMTime> { asset("minimumTimeOffsetFromLive") { _, _ in .invalid } }
    public static var overallDurationHint: AVAsyncProperty<Root, CMTime> { asset("overallDurationHint") { $1.duration } }
    public static var providesPreciseDurationAndTiming: AVAsyncProperty<Root, Bool> { asset("providesPreciseDurationAndTiming") { $1.isLocal } }
    public static var tracks: AVAsyncProperty<Root, [AVAssetTrack]> { asset("tracks") { a, _ in a._tracks() } }
    public static var trackGroups: AVAsyncProperty<Root, [AVAssetTrackGroup]> { asset("trackGroups") { a, _ in a._trackGroups() } }
    public static var creationDate: AVAsyncProperty<Root, AVMetadataItem?> { asset("creationDate") { a, _ in a._creationDateItem() } }
    public static var lyrics: AVAsyncProperty<Root, String?> { asset("lyrics") { a, _ in a._lyrics() } }
    public static var commonMetadata: AVAsyncProperty<Root, [AVMetadataItem]> { asset("commonMetadata") { a, _ in a._commonMetadata() } }
    public static var metadata: AVAsyncProperty<Root, [AVMetadataItem]> { asset("metadata") { $1.metadata } }
    public static var availableMetadataFormats: AVAsyncProperty<Root, [AVMetadataFormat]> { asset("availableMetadataFormats") { $1.metadataFormats } }
    public static var availableChapterLocales: AVAsyncProperty<Root, [Locale]> { asset("availableChapterLocales") { _, _ in [] } }
    public static var availableMediaCharacteristicsWithMediaSelectionOptions: AVAsyncProperty<Root, [AVMediaCharacteristic]> {
        AVAsyncProperty(key: "availableMediaCharacteristicsWithMediaSelectionOptions") { asset in
            try await asset._loadSelectionSource()
            return asset._selectionCharacteristics()
        }
    }
    public static var hasProtectedContent: AVAsyncProperty<Root, Bool> { asset("hasProtectedContent") { _, _ in false } }
    public static var canContainFragments: AVAsyncProperty<Root, Bool> { asset("canContainFragments") { $1.canContainFragments } }
    public static var containsFragments: AVAsyncProperty<Root, Bool> { asset("containsFragments") { $1.canContainFragments } }
    public static var isPlayable: AVAsyncProperty<Root, Bool> { asset("isPlayable") { $1.isPlayable } }
    public static var isExportable: AVAsyncProperty<Root, Bool> { asset("isExportable") { $1.isLocal && !$1.tracks.isEmpty } }
    public static var isReadable: AVAsyncProperty<Root, Bool> { asset("isReadable") { $1.isLocal && !$1.tracks.isEmpty } }
    public static var isComposable: AVAsyncProperty<Root, Bool> { asset("isComposable") { $1.isLocal && !$1.tracks.isEmpty } }
    public static var isCompatibleWithSavedPhotosAlbum: AVAsyncProperty<Root, Bool> {
        asset("isCompatibleWithSavedPhotosAlbum") { $1.tracks.contains { $0.mediaType == .video } }
    }
    /// False: there's no AirPlay on Android.
    public static var isCompatibleWithAirPlayVideo: AVAsyncProperty<Root, Bool> { asset("isCompatibleWithAirPlayVideo") { _, _ in false } }
}

// MARK: Track properties

extension AVPartialAsyncProperty where Root: AVAssetTrack {
    private static func track<V>(_ key: String, _ get: @escaping @Sendable (AVAssetTrack, _TrackInfo) -> V) -> AVAsyncProperty<Root, V> {
        AVAsyncProperty(key: key) { track in get(track, track._info) }
    }

    public static var isPlayable: AVAsyncProperty<Root, Bool> { track("isPlayable") { _, t in t.isDecodable } }
    public static var isDecodable: AVAsyncProperty<Root, Bool> { track("isDecodable") { _, t in t.isDecodable } }
    public static var isEnabled: AVAsyncProperty<Root, Bool> { track("isEnabled") { _, t in t.isEnabled } }
    public static var isSelfContained: AVAsyncProperty<Root, Bool> { track("isSelfContained") { _, _ in true } }
    public static var totalSampleDataLength: AVAsyncProperty<Root, Int64> { track("totalSampleDataLength") { _, t in t.totalSampleDataLength } }
    public static var mediaCharacteristics: AVAsyncProperty<Root, [AVMediaCharacteristic]> { track("mediaCharacteristics") { _, t in t.characteristics } }
    public static var timeRange: AVAsyncProperty<Root, CMTimeRange> { track("timeRange") { _, t in t.timeRange } }
    public static var naturalTimeScale: AVAsyncProperty<Root, CMTimeScale> { track("naturalTimeScale") { _, t in t.timescale } }
    public static var estimatedDataRate: AVAsyncProperty<Root, Float> { track("estimatedDataRate") { _, t in t.estimatedDataRate } }
    public static var languageCode: AVAsyncProperty<Root, String?> { track("languageCode") { _, t in t.languageCode } }
    public static var extendedLanguageTag: AVAsyncProperty<Root, String?> { track("extendedLanguageTag") { _, t in t.extendedLanguageTag } }
    public static var naturalSize: AVAsyncProperty<Root, CGSize> { track("naturalSize") { _, t in t.naturalSize } }
    public static var preferredTransform: AVAsyncProperty<Root, CGAffineTransform> { track("preferredTransform") { _, t in t.preferredTransform } }
    public static var preferredVolume: AVAsyncProperty<Root, Float> { track("preferredVolume") { _, t in t.volume } }
    public static var hasAudioSampleDependencies: AVAsyncProperty<Root, Bool> { track("hasAudioSampleDependencies") { _, _ in false } }
    public static var nominalFrameRate: AVAsyncProperty<Root, Float> { track("nominalFrameRate") { _, t in t.nominalFrameRate } }
    public static var minFrameDuration: AVAsyncProperty<Root, CMTime> { track("minFrameDuration") { _, t in t.minFrameDuration } }
    public static var requiresFrameReordering: AVAsyncProperty<Root, Bool> { track("requiresFrameReordering") { _, t in t.requiresFrameReordering } }
    public static var commonMetadata: AVAsyncProperty<Root, [AVMetadataItem]> {
        track("commonMetadata") { _, t in t.metadata.compactMap { $0._asCommon() } }
    }
    public static var metadata: AVAsyncProperty<Root, [AVMetadataItem]> { track("metadata") { _, t in t.metadata } }
    public static var availableMetadataFormats: AVAsyncProperty<Root, [AVMetadataFormat]> {
        track("availableMetadataFormats") { _, t in _AssetInfo.formats(of: t.metadata) }
    }
    public static var availableTrackAssociationTypes: AVAsyncProperty<Root, [AVAssetTrack.AssociationType]> {
        track("availableTrackAssociationTypes") { _, t in t.associations.keys.sorted { $0.rawValue < $1.rawValue } }
    }
    public static var canProvideSampleCursors: AVAsyncProperty<Root, Bool> { track("canProvideSampleCursors") { _, _ in false } }
}

// MARK: Metadata item properties

extension AVPartialAsyncProperty where Root: AVMetadataItem {
    private static func item<V>(_ key: String, _ get: @escaping @Sendable (AVMetadataItem) -> V) -> AVAsyncProperty<Root, V> {
        AVAsyncProperty(key: key) { item in
            try await item._loadValue()
            return get(item)
        }
    }

    public static var value: AVAsyncProperty<Root, (any NSCopying & NSObjectProtocol)?> { item("value") { $0.value } }
    public static var stringValue: AVAsyncProperty<Root, String?> { item("stringValue") { $0.stringValue } }
    public static var numberValue: AVAsyncProperty<Root, NSNumber?> { item("numberValue") { $0.numberValue } }
    public static var dateValue: AVAsyncProperty<Root, Date?> { item("dateValue") { $0.dateValue } }
    public static var dataValue: AVAsyncProperty<Root, Data?> { item("dataValue") { $0.dataValue } }
    public static var extraAttributes: AVAsyncProperty<Root, [AVMetadataExtraAttributeKey: Any]?> { item("extraAttributes") { $0.extraAttributes } }
}
