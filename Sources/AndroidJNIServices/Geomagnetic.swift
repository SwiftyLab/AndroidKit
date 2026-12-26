#if os(Android)
import Android
import CAndroidNDK

/// The Earth's magnetic field at a place, from Android's `android.hardware.GeomagneticField` (the World Magnetic
/// Model), for CoreLocation's true heading. Framework classes only: no Java helper is needed.
public enum JNIGeomagnetic {
    /// Degrees east of true north that magnetic north lies at, at a place (altitude in meters) and time (seconds
    /// since 1970); nil when JNI isn't reachable. Call it on the main thread.
    public static func declination(latitude: Double, longitude: Double, altitude: Double, timestamp: Double) -> Double? {
        guard let jni = JNI.current() else { return nil }
        return jni.withLocalFrame(capacity: 4) { () -> Double? in
            guard let field = jni.new(.geomagneticField, "(FFFJ)V",
                                      [jvalue(float: Float(latitude)), jvalue(float: Float(longitude)), jvalue(float: Float(altitude)),
                                       jvalue(long: Int64(timestamp * 1000))]),
                  let declination = jni.call(field, .geomagneticField, "getDeclination", "()F", returning: .float)?.f
            else { return nil }
            return Double(declination)
        }
    }
}

extension JavaClass {
    nonisolated(unsafe) static let geomagneticField = JavaClass("android/hardware/GeomagneticField")
}
#endif
