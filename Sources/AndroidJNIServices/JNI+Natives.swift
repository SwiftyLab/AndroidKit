#if os(Android)
import Android
import CAndroidNDK

extension JNI {
    /// Registers a class's native methods; false (logged) when it can't.
    func registerNatives(_ cls: JavaClass, _ methods: [(String, String, UnsafeMutableRawPointer)]) -> Bool {
        guard let ref = cls.ref(self) else { return false }
        // The names stay allocated: the VM may keep pointing at them.
        let table = methods.map { name, signature, fn in
            JNINativeMethod(name: UnsafePointer(strdup(name)), signature: UnsafePointer(strdup(signature)), fnPtr: fn)
        }
        let status = table.withUnsafeBufferPointer { fns.RegisterNatives(env, ref, $0.baseAddress, jint($0.count)) }
        if status != JNI_OK || check("RegisterNatives(\(cls.name))") {
            log(.error, "Couldn't register \(cls.name)'s native methods")
            return false
        }
        return true
    }
}
#endif
