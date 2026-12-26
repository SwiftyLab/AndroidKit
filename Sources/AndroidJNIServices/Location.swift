#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// CoreLocation's backend: the location permissions, `LocationManager`'s providers, `Geocoder` and proximity alerts,
/// through AndroidKit's LocationBridge Java helper (Android/java). Without the class in the APK (`hasCode="false"`),
/// `forActivity` returns nil and CoreLocation reports location as unavailable.
///
/// Everything runs on the main thread; LocationBridge calls back there.
public final class JNILocation: LocationService, GeocoderService, RegionMonitoringService {
    private let activity: jobject
    private let bridge: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNILocation?>()
    nonisolated(unsafe) private static var loaded: JavaClass?

    /// Handlers for `LocationBridge.nativeEvent`, by token.
    nonisolated(unsafe) static var handlers: [Int64: (Int32, String) -> Void] = [:]
    nonisolated(unsafe) static var nextToken: Int64 = 1
    /// The token region crossings come with, and who gets them.
    nonisolated(unsafe) private static var regionToken: Int64?
    nonisolated(unsafe) private static var onRegionEvent: ((RegionEvent) -> Void)?

    // LocationBridge's event kinds and permission bits.
    private enum Kind {
        static let location: Int32 = 0, error: Int32 = 1, permission: Int32 = 2, geocoded: Int32 = 3, geocodeFailed: Int32 = 4
        static let region: Int32 = 5, current: Int32 = 6
    }
    private enum Bits {
        static let fine: Int32 = 1, coarse: Int32 = 2, background: Int32 = 4, refused: Int32 = 8, enabled: Int32 = 16
    }

    /// The services for an activity, made once per activity; nil without LocationBridge.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNILocation? {
        cache.service(for: activity) { JNILocation(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let vm = activity.pointee.vm, let object = activity.pointee.clazz else { return nil }
        if JNI.vm == nil { JNI.vm = vm }
        guard let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let cls = jni.loadAppClass("com.soumyamahunt.androidkit.LocationBridge", activity: object),
                  jni.registerNatives(cls, [("nativeEvent", "(JILjava/lang/String;)V", unsafeBitCast(Self.event, to: UnsafeMutableRawPointer.self))])
            else {
                log(.info, "No LocationBridge in the APK (hasCode=\"false\"?): no location, geocoding or region monitoring")
                return nil
            }
            Self.loaded = cls
        }
        guard let loaded = Self.loaded else { return nil }
        self.activity = object
        bridge = loaded
    }

    // MARK: Native method

    typealias Env = UnsafeMutablePointer<JNIEnv?>?

    private static let event: @convention(c) (Env, jclass?, jlong, jint, jstring?) -> Void = { env, _, token, kind, payload in
        guard let env else { return }
        let text = JNI(env: env).string(payload) ?? ""
        switch kind {
        case Kind.permission, Kind.geocoded, Kind.geocodeFailed, Kind.current:
            JNILocation.handlers.removeValue(forKey: token)?(kind, text)
        default:
            JNILocation.handlers[token]?(kind, text)
        }
    }

    private static func token(_ handler: @escaping (Int32, String) -> Void) -> Int64 {
        let token = nextToken
        nextToken += 1
        handlers[token] = handler
        return token
    }

    private static func object(_ payload: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [String: Any]
    }

    // MARK: LocationService

    public var permission: LocationPermission {
        guard let jni = JNI.current(),
              let bits = jni.callStatic(bridge, "permissionState", "(Landroid/content/Context;)I", [jvalue(object: activity)],
                                        returning: .int)?.i
        else { return LocationPermission(access: .denied, isPrecise: false) }
        return Self.permission(bits: bits)
    }

    /// Granted and location on: in use, or always with background location. Granted with location off: denied, as on
    /// iOS. Not granted: denied when the user's last answer to the dialog was a refusal, else not determined (never
    /// asked, a dialog still up, or a one-time grant that has expired), so the app can ask again.
    static func permission(bits: Int32) -> LocationPermission {
        let precise = bits & Bits.fine != 0
        if bits & (Bits.fine | Bits.coarse) != 0 {
            guard bits & Bits.enabled != 0 else { return LocationPermission(access: .denied, isPrecise: precise) }
            return LocationPermission(access: bits & Bits.background != 0 ? .always : .whileInUse, isPrecise: precise)
        }
        return LocationPermission(access: bits & Bits.refused != 0 ? .denied : .notDetermined, isPrecise: false)
    }

    public var isLocationEnabled: Bool {
        guard let jni = JNI.current(),
              let bits = jni.callStatic(bridge, "permissionState", "(Landroid/content/Context;)I", [jvalue(object: activity)],
                                        returning: .int)?.i
        else { return false }
        return bits & Bits.enabled != 0
    }

    public func requestPermission(background: Bool, completion: @escaping (LocationPermission) -> Void) {
        guard let jni = JNI.current() else {
            DispatchQueue.main.async { completion(self.permission) }
            return
        }
        let token = Self.token { [weak self] _, _ in
            completion(self?.permission ?? LocationPermission(access: .denied, isPrecise: false))
        }
        let started = jni.callStatic(bridge, "requestPermission", "(Landroid/app/Activity;JZ)Z",
                                     [jvalue(object: activity), jvalue(long: token), jvalue(bool: background)], returning: .boolean)?.z == 1
        if !started {
            Self.handlers[token] = nil
            DispatchQueue.main.async { completion(self.permission) }
        }
    }

    private final class Updates: LocationUpdates {
        let token: Int64
        let bridge: JavaClass
        init(token: Int64, bridge: JavaClass) {
            self.token = token
            self.bridge = bridge
        }

        func stop() {
            guard JNILocation.handlers.removeValue(forKey: token) != nil, let jni = JNI.current() else { return }
            jni.callStatic(bridge, "stopUpdates", "(J)V", [jvalue(long: token)], returning: .void)
        }

        deinit { stop() }
    }

    public func startUpdates(quality: LocationQuality, distanceFilter: Double, onLocation: @escaping ([LocationFix]) -> Void,
                             onError: @escaping (LocationFailure) -> Void) -> (any LocationUpdates)? {
        guard let jni = JNI.current() else { return nil }
        let token = Self.token { kind, payload in
            if kind == Kind.location, let fix = Self.fix(payload) {
                onLocation([fix])
            } else if kind == Kind.error {
                onError(payload == "denied" ? .denied : .unavailable)
            }
        }
        let started = jni.callStatic(bridge, "startUpdates", "(Landroid/content/Context;JIF)Z",
                                     [jvalue(object: activity), jvalue(long: token), jvalue(int: Int32(quality.rawValue)),
                                      jvalue(float: Float(distanceFilter))], returning: .boolean)?.z == 1
        guard started else {
            Self.handlers[token] = nil
            return nil
        }
        return Updates(token: token, bridge: bridge)
    }

    public func requestLocation(quality: LocationQuality, completion: @escaping (Result<LocationFix, LocationFailure>) -> Void) {
        guard let jni = JNI.current() else {
            DispatchQueue.main.async { completion(.failure(.unavailable)) }
            return
        }
        let token = Self.token { _, payload in
            if let fix = Self.fix(payload) { completion(.success(fix)) } else { completion(.failure(.unavailable)) }
        }
        let started = jni.callStatic(bridge, "requestLocation", "(Landroid/content/Context;JI)Z",
                                     [jvalue(object: activity), jvalue(long: token), jvalue(int: Int32(quality.rawValue))],
                                     returning: .boolean)?.z == 1
        if !started {
            Self.handlers[token] = nil
            DispatchQueue.main.async { completion(.failure(.denied)) }
        }
    }

    /// A fix from LocationBridge's JSON.
    static func fix(_ payload: String) -> LocationFix? {
        guard let o = object(payload), let latitude = o["lat"] as? Double, let longitude = o["lon"] as? Double else { return nil }
        let time = (o["time"] as? Double) ?? Date().timeIntervalSince1970 * 1000
        return LocationFix(latitude: latitude, longitude: longitude, altitude: o["alt"] as? Double,
                           horizontalAccuracy: (o["acc"] as? Double) ?? -1, verticalAccuracy: o["vacc"] as? Double,
                           speed: o["speed"] as? Double, speedAccuracy: o["sacc"] as? Double, course: o["course"] as? Double,
                           courseAccuracy: o["cacc"] as? Double, timestamp: time / 1000, provider: o["provider"] as? String,
                           isSimulated: (o["mock"] as? Bool) ?? false)
    }

    // MARK: GeocoderService

    public var isAvailable: Bool {
        guard let jni = JNI.current() else { return false }
        return jni.callStatic(bridge, "geocoderPresent", "()Z", returning: .boolean)?.z == 1
    }

    private final class Request: GeocodeRequest {
        let token: Int64
        init(token: Int64) { self.token = token }
        func cancel() { JNILocation.handlers[token] = nil }
    }

    private static func geocodeToken(_ completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> Int64 {
        token { kind, payload in
            if kind == Kind.geocoded {
                completion(.success(addresses(payload)))
            } else {
                completion(.failure(payload == "noResult" ? .noResult : .network))
            }
        }
    }

    public func reverseGeocode(latitude: Double, longitude: Double, localeIdentifier: String?,
                               completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)? {
        guard let jni = JNI.current() else { return nil }
        let token = Self.geocodeToken(completion)
        let ok = jni.withLocalFrame { () -> Bool? in
            let locale = localeIdentifier.flatMap { jni.string($0) }
            return jni.callStatic(bridge, "reverseGeocode", "(Landroid/content/Context;JDDLjava/lang/String;)V",
                                  [jvalue(object: activity), jvalue(long: token), jvalue(double: latitude), jvalue(double: longitude),
                                   jvalue(object: locale)], returning: .void) != nil
        } ?? false
        guard ok else {
            Self.handlers[token] = nil
            return nil
        }
        return Request(token: token)
    }

    public func geocode(address: String, within bounds: GeoBounds?, localeIdentifier: String?,
                        completion: @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)? {
        guard let jni = JNI.current() else { return nil }
        let token = Self.geocodeToken(completion)
        let box = bounds ?? GeoBounds(south: 0, west: 0, north: 0, east: 0)
        let ok = jni.withLocalFrame { () -> Bool? in
            guard let text = jni.string(address) else { return false }
            let locale = localeIdentifier.flatMap { jni.string($0) }
            return jni.callStatic(bridge, "geocode", "(Landroid/content/Context;JLjava/lang/String;Ljava/lang/String;ZDDDD)V",
                                  [jvalue(object: activity), jvalue(long: token), jvalue(object: text), jvalue(object: locale),
                                   jvalue(bool: bounds != nil), jvalue(double: box.south), jvalue(double: box.west),
                                   jvalue(double: box.north), jvalue(double: box.east)], returning: .void) != nil
        } ?? false
        guard ok else {
            Self.handlers[token] = nil
            return nil
        }
        return Request(token: token)
    }

    /// Addresses from LocationBridge's JSON.
    static func addresses(_ payload: String) -> [GeocodedAddress] {
        guard let array = (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [[String: Any]] else { return [] }
        return array.map(address)
    }

    /// An `android.location.Address` as CoreLocation sees it. Its feature name is often just the house number, so the
    /// place's name is the feature name only when it's more than that; otherwise the street address or first line.
    static func address(_ o: [String: Any]) -> GeocodedAddress {
        func text(_ key: String) -> String? {
            guard let value = o[key] as? String, !value.isEmpty else { return nil }
            return value
        }
        let lines = (o["lines"] as? [String]) ?? []
        let street = [text("subThoroughfare"), text("thoroughfare")].compactMap { $0 }.joined(separator: " ")
        var name = text("feature")
        if name == text("subThoroughfare") || name == text("postalCode") { name = nil }
        let premises = text("premises")
        return GeocodedAddress(
            latitude: o["lat"] as? Double, longitude: o["lon"] as? Double,
            name: name ?? premises ?? (street.isEmpty ? nil : street) ?? lines.first, thoroughfare: text("thoroughfare"),
            subThoroughfare: text("subThoroughfare"), locality: text("locality"), subLocality: text("subLocality"),
            administrativeArea: text("adminArea"), subAdministrativeArea: text("subAdminArea"), postalCode: text("postalCode"),
            countryCode: text("countryCode"), countryName: text("countryName"),
            areasOfInterest: premises.map { [$0] } ?? [], lines: lines)
    }

    // MARK: RegionMonitoringService

    /// Proximity alerts take any radius; this keeps them to a city's size.
    public var maximumRadius: Double { 100_000 }

    public func startMonitoring(identifier: String, latitude: Double, longitude: Double, radius: Double,
                                onEvent: @escaping (RegionEvent) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        Self.onRegionEvent = onEvent
        let token: Int64
        if let existing = Self.regionToken {
            token = existing
        } else {
            token = Self.token { _, payload in
                guard let o = Self.object(payload), let id = o["id"] as? String else { return }
                Self.onRegionEvent?((o["entering"] as? Bool) == true ? .entered(identifier: id) : .exited(identifier: id))
            }
            Self.regionToken = token
        }
        return jni.withLocalFrame { () -> Bool? in
            guard let id = jni.string(identifier) else { return false }
            return jni.callStatic(bridge, "addRegion", "(Landroid/content/Context;JLjava/lang/String;DDF)Z",
                                  [jvalue(object: activity), jvalue(long: token), jvalue(object: id), jvalue(double: latitude),
                                   jvalue(double: longitude), jvalue(float: Float(radius))], returning: .boolean)?.z == 1
        } ?? false
    }

    public func stopMonitoring(identifier: String) {
        guard let jni = JNI.current() else { return }
        _ = jni.withLocalFrame { () -> Bool? in
            guard let id = jni.string(identifier) else { return false }
            jni.callStatic(bridge, "removeRegion", "(Landroid/content/Context;Ljava/lang/String;)V",
                           [jvalue(object: activity), jvalue(object: id)], returning: .void)
            return true
        }
    }
}

#endif
