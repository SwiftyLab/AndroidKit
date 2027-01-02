// MKMapSnapshotter: draws the same tiles as MKMapView into an image, off screen and off the main thread.

import Foundation
import CoreLocation
import UIKit

/// Makes an image of a map region: the tiles only, without annotations or overlays (draw those on top yourself,
/// with `Snapshot.point(for:)`).
open class MKMapSnapshotter: NSObject, @unchecked Sendable {
    public typealias CompletionHandler = @Sendable (MKMapSnapshotter.Snapshot?, (any Error)?) -> Void

    /// What to draw and how big.
    open class Options: NSObject, NSCopying, @unchecked Sendable {
        private var _region: MKCoordinateRegion?
        private var _mapRect: MKMapRect?

        /// The region to show; the image shows at least this much, more on one axis if the aspect ratios differ.
        /// Setting it replaces `mapRect`, and the other way around.
        open var region: MKCoordinateRegion {
            get { _region ?? MKCoordinateRegion(mapRect) }
            set { _region = newValue; _mapRect = nil }
        }

        open var mapRect: MKMapRect {
            get { _mapRect ?? _region?._mapRect ?? .world }
            set { _mapRect = newValue; _region = nil }
        }

        /// Setting a camera sets the region it sees at the image's size.
        open var camera: MKMapCamera {
            get {
                let r = mapRect
                let meters = r.height * MKMetersPerMapPointAtLatitude(region.center.latitude)
                return MKMapCamera(lookingAtCenter: region.center, fromDistance: meters / (2 * tan(MKMapCamera._verticalFieldOfView / 2)),
                                   pitch: 0, heading: 0)
            }
            set {
                let meters = newValue.centerCoordinateDistance * 2 * tan(MKMapCamera._verticalFieldOfView / 2)
                let h = meters * MKMapPointsPerMeterAtLatitude(newValue.centerCoordinate.latitude)
                let w = size.height > 0 ? h * Double(size.width / size.height) : h
                let c = MKMapPoint(newValue.centerCoordinate)
                mapRect = MKMapRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
            }
        }

        /// The image's size in points.
        open var size = CGSize(width: 256, height: 256)
        /// Pixels per point; the main screen's by default.
        open var scale: CGFloat = MKMapSnapshotter._mainScreenScale
        open var mapType: MKMapType = .standard
        open var showsBuildings = true
        open var showsPointsOfInterest = true
        open var pointOfInterestFilter: MKPointOfInterestFilter?
        open var traitCollection = UITraitCollection()
        private var _configuration: MKMapConfiguration = MKStandardMapConfiguration()
        /// The map's look; setting it sets `mapType` and `pointOfInterestFilter`.
        open var preferredConfiguration: MKMapConfiguration {
            get { _configuration.copy() as! MKMapConfiguration }
            set {
                _configuration = newValue.copy() as! MKMapConfiguration
                newValue._apply(to: self)
            }
        }
        /// Android addition: where the tiles come from; `MKMapView.defaultTileSource` by default.
        open var tileSource: any MKTileSource = MKMapView.defaultTileSource
        /// Android addition: how long to wait for tiles before giving up on the snapshot.
        open var timeout: TimeInterval = 30

        public override init() { super.init() }

        open func copy(with zone: NSZone? = nil) -> Any {
            let o = Options()
            o._region = _region
            o._mapRect = _mapRect
            o.size = size
            o.scale = scale
            o.mapType = mapType
            o.showsBuildings = showsBuildings
            o.showsPointsOfInterest = showsPointsOfInterest
            o.pointOfInterestFilter = pointOfInterestFilter
            o.traitCollection = traitCollection
            o._configuration = _configuration
            o.tileSource = tileSource
            o.timeout = timeout
            return o
        }
    }

    /// A finished snapshot: the image, and where coordinates fall in it.
    open class Snapshot: NSObject, @unchecked Sendable {
        private let _image: UIImage
        let _mapRect: MKMapRect
        private let _size: CGSize
        private let _traits: UITraitCollection

        public override init() {
            _image = UIImage()
            _mapRect = .world
            _size = .zero
            _traits = UITraitCollection()
            super.init()
        }

        init(image: UIImage, mapRect: MKMapRect, size: CGSize, traitCollection: UITraitCollection) {
            _image = image
            _mapRect = mapRect
            _size = size
            _traits = traitCollection
            super.init()
        }

        open var image: UIImage { _image }
        open var traitCollection: UITraitCollection { _traits }

        /// Where a coordinate is in the image, in points.
        open func point(for coordinate: CLLocationCoordinate2D) -> CGPoint {
            guard _mapRect.width > 0, _mapRect.height > 0 else { return .zero }
            let p = MKMapPoint(coordinate)
            var x = p.x
            while x - _mapRect.midX > _mkWorldSide / 2 { x -= _mkWorldSide }
            while _mapRect.midX - x > _mkWorldSide / 2 { x += _mkWorldSide }
            return CGPoint(x: (x - _mapRect.minX) / _mapRect.width * Double(_size.width),
                           y: (p.y - _mapRect.minY) / _mapRect.height * Double(_size.height))
        }
    }

    private let _options: Options
    private let _lock = NSLock()
    /// Bumped by each start and each cancel; a render whose generation is no longer current is dropped.
    private var _generation = 0
    private var _loading = false
    /// What a cancel tells the snapshot in progress (the async `start()` resumes its caller with it).
    private var _onCancel: (@Sendable () -> Void)?

    public init(options: Options) {
        _options = options.copy() as! Options
        super.init()
    }

    public override convenience init() { self.init(options: Options()) }

    open var isLoading: Bool { _lock.withLock { _loading } }

    /// Makes the snapshot and calls the handler on the main queue.
    open func start(completionHandler: @escaping CompletionHandler) {
        start(with: .main, completionHandler: completionHandler)
    }

    /// Makes the snapshot and calls the handler on `queue`. Calling it again while a snapshot is loading fails
    /// with `MKError.loadingThrottled`.
    open func start(with queue: DispatchQueue, completionHandler: @escaping CompletionHandler) {
        _start(queue: queue, onCancel: nil, completionHandler: completionHandler)
    }

    /// Starts a render and returns its generation, or nil when one is already loading.
    @discardableResult
    private func _start(queue: DispatchQueue, onCancel: (@Sendable () -> Void)?,
                        completionHandler: @escaping CompletionHandler) -> Int? {
        let generation: Int? = _lock.withLock {
            if _loading { return nil }
            _loading = true
            _generation += 1
            _onCancel = onCancel
            return _generation
        }
        guard let generation else {
            queue.async { completionHandler(nil, MKError(.loadingThrottled)) }
            return nil
        }
        let options = _options
        MKMapSnapshotter._render(options) { [self] snapshot, error in
            let current: Bool = _lock.withLock {
                guard _generation == generation else { return false }
                _loading = false
                _onCancel = nil
                return true
            }
            guard current else { return }
            queue.async { completionHandler(snapshot, error) }
        }
        return generation
    }

    /// Makes the snapshot, finishing on `queue`.
    open func start(with queue: DispatchQueue) async throws -> Snapshot {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Snapshot, any Error>) in
            start(with: queue) { snapshot, error in
                if let snapshot { continuation.resume(returning: snapshot) }
                else { continuation.resume(throwing: error ?? MKError(.unknown)) }
            }
        }
    }

    /// Makes the snapshot. Cancelling the task, or calling `cancel()`, ends it with `CancellationError`.
    open func start() async throws -> Snapshot {
        let started = _MKStartedGeneration()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Snapshot, any Error>) in
                let generation = _start(queue: DispatchQueue.global(), onCancel: {
                    continuation.resume(throwing: CancellationError())
                }) { snapshot, error in
                    if let snapshot { continuation.resume(returning: snapshot) }
                    else { continuation.resume(throwing: error ?? MKError(.unknown)) }
                }
                // A task cancelled while starting cancels the render it started, and only that one.
                if let generation, started.set(generation) { _cancel(generation: generation) }
            }
        } onCancel: {
            if let generation = started.cancel() { _cancel(generation: generation) }
        }
    }

    /// Stops the snapshot in progress. A handler passed to `start(completionHandler:)` isn't called; the async
    /// `start()` throws `CancellationError`.
    open func cancel() { _cancel(generation: nil) }

    /// Cancels the render in progress, if it's `generation` (or any, when nil).
    private func _cancel(generation: Int?) {
        let onCancel: (@Sendable () -> Void)?? = _lock.withLock {
            guard _loading, generation == nil || generation == _generation else { return nil }
            _generation += 1
            _loading = false
            defer { _onCancel = nil }
            return .some(_onCancel)
        }
        if let onCancel { onCancel?() }
    }

    // MARK: Rendering

    /// The map rect the snapshot shows: `options.mapRect` grown on one axis to the image's aspect ratio.
    static func _fittedRect(_ options: Options) -> MKMapRect {
        let rect = options.mapRect
        let size = options.size
        guard size.width > 0, size.height > 0 else { return rect }
        let scale = max(rect.width / Double(size.width), rect.height / Double(size.height), 1e-9)
        let w = Double(size.width) * scale, h = Double(size.height) * scale
        return MKMapRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
    }

    static func _render(_ options: Options, completion: @escaping @Sendable (Snapshot?, (any Error)?) -> Void) {
        let size = options.size
        guard size.width > 0, size.height > 0, options.scale > 0 else {
            completion(nil, MKError(.unknown))
            return
        }
        let rect = _fittedRect(options)
        let mapPointsPerPoint = rect.width / Double(size.width)
        let source = options.tileSource
        let zoom = _MKTiles.zoom(mapPointsPerPoint: mapPointsPerPoint, source: source)
        let tiles = _MKTiles.tiles(covering: rect, zoom: zoom)
        let results = _TileResults()
        let group = DispatchGroup()
        for (column, row) in tiles {
            let path = _MKTiles.path(column: column, row: row, zoom: zoom, scale: options.scale)
            group.enter()
            source.loadTileImage(at: path) { image in
                results.set(column, row, image)
                group.leave()
            }
        }
        let timeout = options.timeout
        DispatchQueue.global().async {
            let waited = group.wait(timeout: .now() + timeout)
            let images = results.all
            if waited == .timedOut || (!tiles.isEmpty && images.isEmpty) {
                completion(nil, MKError(.serverFailure))
                return
            }
            let format = UIGraphicsImageRendererFormat()
            format.scale = options.scale
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                let ctx = context.cgContext
                ctx.setFillColor(UIColor(red: 0.93, green: 0.92, blue: 0.89, alpha: 1).cgColor)
                ctx.fill(CGRect(origin: .zero, size: size))
                for (column, row) in tiles {
                    guard let tile = images[_TileResults.Key(column: column, row: row)] else { continue }
                    let tileRect = _MKTiles.mapRect(column: column, row: row, zoom: zoom)
                    let frame = CGRect(x: (tileRect.minX - rect.minX) / mapPointsPerPoint, y: (tileRect.minY - rect.minY) / mapPointsPerPoint,
                                       width: tileRect.width / mapPointsPerPoint, height: tileRect.height / mapPointsPerPoint)
                    UIImage(cgImage: tile).draw(in: frame)
                }
                if let attribution = source.attribution {
                    let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9),
                                                                .foregroundColor: UIColor(white: 0.2, alpha: 1)]
                    let text = attribution as NSString
                    let textSize = text.size(withAttributes: attrs)
                    let box = CGRect(x: size.width - textSize.width - 6, y: size.height - textSize.height - 2,
                                     width: textSize.width + 4, height: textSize.height)
                    ctx.setFillColor(UIColor(white: 1, alpha: 0.7).cgColor)
                    ctx.fill(box)
                    text.draw(at: CGPoint(x: box.minX + 2, y: box.minY), withAttributes: attrs)
                }
            }
            completion(Snapshot(image: image, mapRect: rect, size: size, traitCollection: options.traitCollection), nil)
        }
    }

    /// The main screen's scale when read on the main thread, else 2.
    static var _mainScreenScale: CGFloat {
        guard Thread.isMainThread else { return 2 }
        return MainActor.assumeIsolated { UIScreen.main.scale }
    }
}

/// The generation an async `start()` started, shared with its task's cancellation handler, which may run first.
private final class _MKStartedGeneration: @unchecked Sendable {
    private let lock = NSLock()
    private var generation: Int?
    private var cancelled = false

    /// Records the generation; true if the task was cancelled before it was known.
    func set(_ generation: Int) -> Bool {
        lock.withLock {
            self.generation = generation
            return cancelled
        }
    }

    /// Marks the task cancelled; the generation to cancel, if it's known yet.
    func cancel() -> Int? {
        lock.withLock {
            cancelled = true
            return generation
        }
    }
}

/// Tiles as they arrive, from any thread.
private final class _TileResults: @unchecked Sendable {
    struct Key: Hashable {
        var column: Int
        var row: Int
    }

    private let lock = NSLock()
    private var images: [Key: CGImage] = [:]

    func set(_ column: Int, _ row: Int, _ image: CGImage?) {
        guard let image else { return }
        lock.withLock { images[Key(column: column, row: row)] = image }
    }

    var all: [Key: CGImage] { lock.withLock { images } }
}
