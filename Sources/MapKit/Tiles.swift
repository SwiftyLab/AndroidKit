// Where the base map comes from: square raster tiles in the usual z/x/y scheme (OpenStreetMap's, and most other
// tile servers'). MKMapView and MKMapSnapshotter draw whatever tile source they're given, so another backend
// (a vector renderer, a commercial tile service) only has to adopt `MKTileSource`.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import CoreLocation
import UIKit

/// A tile's address: column `x` and row `y` (from the top-left) at zoom `z`, where the world is 2^z tiles a side.
public struct MKTileOverlayPath: Hashable, Sendable {
    public var x: Int
    public var y: Int
    public var z: Int
    /// The screen scale the tile is for (1, 2 or 3).
    public var contentScaleFactor: CGFloat

    public init() {
        x = 0
        y = 0
        z = 0
        contentScaleFactor = 1
    }

    public init(x: Int, y: Int, z: Int, contentScaleFactor: CGFloat) {
        self.x = x
        self.y = y
        self.z = z
        self.contentScaleFactor = contentScaleFactor
    }
}

/// Android addition: the backend MKMapView and MKMapSnapshotter draw the base map from. It hands out square
/// tiles at zoom levels where the world is `2^z` tiles a side. `MKTileOverlay` adopts it, loading tiles from a
/// URL template; adopt it yourself for another backend.
public protocol MKTileSource: AnyObject, Sendable {
    /// The size, in points, at which a tile is drawn (256 for most servers).
    var tileSize: CGSize { get }
    var minimumZ: Int { get }
    var maximumZ: Int { get }
    /// Text the map must show on top of the tiles, as the tiles' license requires; nil for none.
    var attribution: String? { get }
    /// Loads a tile. The handler may run on any thread, and gets nil when there's no tile.
    func loadTileImage(at path: MKTileOverlayPath, result: @escaping @Sendable (CGImage?) -> Void)
    /// A tile already in memory, so a map can draw it without waiting; nil if it isn't.
    func cachedTileImage(at path: MKTileOverlayPath) -> CGImage?
}

extension MKTileSource {
    public func cachedTileImage(at path: MKTileOverlayPath) -> CGImage? { nil }
}

/// Raster tiles from a URL template, as an overlay or (Android addition) as a map's base map.
///
/// The template's `{x}`, `{y}` and `{z}` become the tile's column, row and zoom, and `{scale}` its scale factor.
/// Loaded tiles are kept in memory (up to `cacheLimit`) and in `URLCache.shared`.
open class MKTileOverlay: NSObject, MKOverlay, MKTileSource, @unchecked Sendable {
    public let urlTemplate: String?
    open var tileSize = CGSize(width: 256, height: 256)
    open var isGeometryFlipped = false
    open var minimumZ = 0
    open var maximumZ = 19
    open var canReplaceMapContent = false
    /// Android addition: the credit the tiles' license asks for; MKMapView shows it in a corner.
    open var attribution: String?
    /// Android addition: tiles kept in memory.
    open var cacheLimit = 512
    /// Android addition: the HTTP headers sent with each request. Many tile servers (OpenStreetMap's among them)
    /// refuse requests without a User-Agent that names the app.
    open var httpHeaders: [String: String]

    private let lock = NSLock()
    private var cache: [MKTileOverlayPath: CGImage] = [:]
    private var cacheOrder: [MKTileOverlayPath] = []
    private var waiting: [MKTileOverlayPath: [@Sendable (CGImage?) -> Void]] = [:]

    public init(urlTemplate URLTemplate: String?) {
        urlTemplate = URLTemplate
        httpHeaders = ["User-Agent": MKTileOverlay._userAgent]
        super.init()
    }

    /// Android addition: OpenStreetMap's standard tiles, with the attribution their license requires. Its servers
    /// are run by volunteers for light use: an app with real traffic must use its own or a commercial tile service
    /// (see docs/frameworks/mapkit.md).
    public static let openStreetMap: MKTileOverlay = {
        let overlay = MKTileOverlay(urlTemplate: "https://tile.openstreetmap.org/{z}/{x}/{y}.png")
        overlay.attribution = "© OpenStreetMap contributors"
        overlay.canReplaceMapContent = true
        return overlay
    }()

    static var _userAgent: String {
        let app = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        return "\(app) (AndroidKit MapKit)"
    }

    public var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D() }
    public var boundingMapRect: MKMapRect { .world }

    /// The tile's URL, from the template; subclasses override this for other schemes.
    open func url(forTilePath path: MKTileOverlayPath) -> URL {
        let template = urlTemplate ?? ""
        let s = template
            .replacingOccurrences(of: "{x}", with: String(path.x))
            .replacingOccurrences(of: "{y}", with: String(isGeometryFlipped ? (1 << path.z) - 1 - path.y : path.y))
            .replacingOccurrences(of: "{z}", with: String(path.z))
            .replacingOccurrences(of: "{scale}", with: String(Int(path.contentScaleFactor)))
        return URL(string: s) ?? URL(fileURLWithPath: "/")
    }

    /// Loads the tile's data from `url(forTilePath:)`; subclasses override this to make tiles some other way.
    open func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, (any Error)?) -> Void) {
        var request = URLRequest(url: url(forTilePath: path))
        for (field, value) in httpHeaders { request.setValue(value, forHTTPHeaderField: field) }
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                result(nil, error ?? MKError(.serverFailure))
            } else {
                result(data, error)
            }
        }.resume()
    }

    /// Loads the tile's data through `loadTile(at:result:)`.
    open func loadTile(at path: MKTileOverlayPath) async throws -> Data {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, any Error>) in
            loadTile(at: path) { data, error in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: error ?? MKError(.serverFailure)) }
            }
        }
    }

    // MARK: MKTileSource

    public func cachedTileImage(at path: MKTileOverlayPath) -> CGImage? {
        lock.withLock { cache[_key(path)] }
    }

    public func loadTileImage(at path: MKTileOverlayPath, result: @escaping @Sendable (CGImage?) -> Void) {
        let key = _key(path)
        enum Next { case cached(CGImage), wait, load }
        let next: Next = lock.withLock {
            if let image = cache[key] { return .cached(image) }
            if waiting[key] != nil { waiting[key]!.append(result); return .wait }
            waiting[key] = [result]
            return .load
        }
        // The handler runs outside the lock, so it may call back into the overlay.
        if case .cached(let image) = next { result(image); return }
        guard case .load = next else { return }
        loadTile(at: path) { [weak self] data, _ in
            let image = data.flatMap { UIImage(data: $0)?.cgImage }
            guard let self else { result(image); return }
            let handlers: [@Sendable (CGImage?) -> Void] = self.lock.withLock {
                if let image {
                    self.cache[key] = image
                    self.cacheOrder.append(key)
                    while self.cacheOrder.count > max(self.cacheLimit, 1) {
                        self.cache[self.cacheOrder.removeFirst()] = nil
                    }
                }
                return self.waiting.removeValue(forKey: key) ?? []
            }
            for handler in handlers { handler(image) }
        }
    }

    /// Paths differing only in scale share a cache entry unless the template asks for the scale.
    private func _key(_ path: MKTileOverlayPath) -> MKTileOverlayPath {
        (urlTemplate?.contains("{scale}") ?? false) ? path : MKTileOverlayPath(x: path.x, y: path.y, z: path.z, contentScaleFactor: 1)
    }

    /// Android addition: forgets the tiles kept in memory.
    public func removeCachedTiles() { lock.withLock { cache = [:]; cacheOrder = [] } }
}

/// Draws a tile overlay that doesn't replace the map's content, over the base map. (One that does replace it
/// becomes the map's base tiles, which MKMapView draws itself.) Tiles not in memory yet are loaded, and the
/// overlay redraws as they come; a cached tile from a lower zoom stands in meanwhile.
open class MKTileOverlayRenderer: MKOverlayRenderer {
    public init(tileOverlay overlay: MKTileOverlay) { super.init(overlay: overlay) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }

    private let _lock = NSLock()
    /// Tiles asked for and not answered yet, and tiles the source had none for, so neither is asked for again.
    private var _requested = Set<MKTileOverlayPath>()
    /// Tiles loaded here, for sources that keep none in memory themselves; the oldest go first past the limit.
    private var _loaded: [MKTileOverlayPath: CGImage] = [:]
    private var _loadedOrder: [MKTileOverlayPath] = []
    private static let _loadedLimit = 256

    open func reloadData() {
        (overlay as? MKTileOverlay)?.removeCachedTiles()
        _lock.withLock {
            _requested = []
            _loaded = [:]
            _loadedOrder = []
        }
        setNeedsDisplay()
    }

    open override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        guard let source = overlay as? any MKTileSource, zoomScale > 0 else { return }
        let zoom = _MKTiles.zoom(mapPointsPerPoint: 1 / Double(zoomScale), source: source)
        let scale = MKMapSnapshotter._mainScreenScale
        context.saveGState()
        context.setAlpha(alpha)
        UIGraphicsPushContext(context)
        defer {
            UIGraphicsPopContext()
            context.restoreGState()
        }
        for (column, row) in _MKTiles.tiles(covering: mapRect, zoom: zoom) {
            let path = _MKTiles.path(column: column, row: row, zoom: zoom, scale: scale)
            let frame = rect(for: _MKTiles.mapRect(column: column, row: row, zoom: zoom))
            if let image = source.cachedTileImage(at: path) ?? _lock.withLock({ _loaded[path] }) {
                UIImage(cgImage: image).draw(in: frame)
                continue
            }
            if let (image, part) = _MKTiles.fallback(for: path, source: source), let cropped = image.cropping(to: CGRect(
                x: part.minX * CGFloat(image.width), y: part.minY * CGFloat(image.height),
                width: part.width * CGFloat(image.width), height: part.height * CGFloat(image.height))) {
                UIImage(cgImage: cropped).draw(in: frame)
            }
            _request(path, from: source)
        }
    }

    private func _request(_ path: MKTileOverlayPath, from source: any MKTileSource) {
        let isNew = _lock.withLock { _requested.insert(path).inserted }
        guard isNew else { return }
        source.loadTileImage(at: path) { [weak self] image in
            guard let self, let image else { return }
            // A missing tile stays requested, so it isn't asked for again.
            self._lock.withLock {
                self._requested.remove(path)
                if self._loaded.updateValue(image, forKey: path) == nil { self._loadedOrder.append(path) }
                while self._loadedOrder.count > Self._loadedLimit { self._loaded[self._loadedOrder.removeFirst()] = nil }
            }
            self.setNeedsDisplay()
        }
    }
}

// MARK: - Tile math shared by the map view and the snapshotter

enum _MKTiles {
    /// The zoom whose tiles show at about their natural size with `mapPointsPerPoint`, clamped to the source's.
    static func zoom(mapPointsPerPoint: Double, source: any MKTileSource) -> Int {
        let tilePoints = Double(source.tileSize.width > 0 ? source.tileSize.width : 256)
        let exact = log2(_mkWorldSide / (tilePoints * max(mapPointsPerPoint, 1e-9)))
        return min(max(Int(exact.rounded()), source.minimumZ, 0), max(source.maximumZ, source.minimumZ))
    }

    /// The tiles covering `rect` at `zoom`: unwrapped columns (they may run past the world, which repeats east and
    /// west) and rows clamped to the world.
    static func tiles(covering rect: MKMapRect, zoom: Int) -> [(column: Int, row: Int)] {
        guard !rect.isNull, rect.width > 0, rect.height > 0 else { return [] }
        let n = 1 << zoom
        let side = _mkWorldSide / Double(n)
        let x0 = Int((rect.minX / side).rounded(.down)), x1 = Int((rect.maxX / side).rounded(.up)) - 1
        let y0 = max(Int((rect.minY / side).rounded(.down)), 0), y1 = min(Int((rect.maxY / side).rounded(.up)) - 1, n - 1)
        guard x1 >= x0, y1 >= y0, x1 - x0 < 64, y1 - y0 < 64 else { return [] }
        var out: [(Int, Int)] = []
        for y in y0...y1 { for x in x0...x1 { out.append((x, y)) } }
        return out
    }

    /// The tile path for an unwrapped column.
    static func path(column: Int, row: Int, zoom: Int, scale: CGFloat) -> MKTileOverlayPath {
        let n = 1 << zoom
        return MKTileOverlayPath(x: ((column % n) + n) % n, y: row, z: zoom, contentScaleFactor: scale)
    }

    /// The map rect of a tile at an unwrapped column.
    static func mapRect(column: Int, row: Int, zoom: Int) -> MKMapRect {
        let side = _mkWorldSide / Double(1 << zoom)
        return MKMapRect(x: Double(column) * side, y: Double(row) * side, width: side, height: side)
    }

    /// A cached tile from a lower zoom that covers this one, with the part of it that does; for drawing something
    /// while the tile itself loads.
    static func fallback(for path: MKTileOverlayPath, source: any MKTileSource, levels: Int = 6) -> (CGImage, CGRect)? {
        var x = path.x, y = path.y, z = path.z
        var size = 1.0, ox = 0.0, oy = 0.0
        for _ in 0..<levels where z > 0 {
            ox = (ox + Double(x & 1)) / 2
            oy = (oy + Double(y & 1)) / 2
            size /= 2
            x >>= 1; y >>= 1; z -= 1
            if let image = source.cachedTileImage(at: MKTileOverlayPath(x: x, y: y, z: z, contentScaleFactor: path.contentScaleFactor)) {
                return (image, CGRect(x: ox, y: oy, width: size, height: size))
            }
        }
        return nil
    }
}

// MARK: - Errors

public let MKErrorDomain = "MKErrorDomain"

/// A MapKit failure: a tile server that didn't answer, a place that wasn't found.
public struct MKError: Error, Hashable, Sendable, CustomNSError {
    public enum Code: UInt, Sendable {
        case unknown = 1
        case serverFailure = 2
        case loadingThrottled = 3
        case placemarkNotFound = 4
        case directionsNotFound = 5
        case decodingFailed = 6
    }

    public let code: Code
    public init(_ code: Code) { self.code = code }

    public static var errorDomain: String { MKErrorDomain }
    public var errorCode: Int { Int(code.rawValue) }

    public static var unknown: Code { .unknown }
    public static var serverFailure: Code { .serverFailure }
    public static var loadingThrottled: Code { .loadingThrottled }
    public static var placemarkNotFound: Code { .placemarkNotFound }
    public static var directionsNotFound: Code { .directionsNotFound }
    public static var decodingFailed: Code { .decodingFailed }
}
