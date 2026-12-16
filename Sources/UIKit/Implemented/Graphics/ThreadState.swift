import CoreGraphics
import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif

// What lets apps draw and measure off the main thread, as they can on iOS: the state iOS keeps per thread, and
// locked boxes for the values every thread reads.

/// The calling thread's own drawing state: its graphics contexts (`UIGraphicsPushContext`, image renderers, PDF
/// contexts), its `UITraitCollection.current`, and the optional-requirement probe it's in.
final class _ThreadState {
    var contexts: [CGContext] = []
    /// Contexts made by `UIGraphicsBeginImageContext`, with their scale.
    var imageContexts: [(CGContext, CGFloat)] = []
    var pdfContexts: [(writer: _PDFWriter, target: _PDFContexts.Target)] = []
    var traits: UITraitCollection?
    var isProbing = false
    var isMissing = false

    private static let key: pthread_key_t = {
        var key = pthread_key_t()
        // Frees the state as its thread exits.
        let status = pthread_key_create(&key, { _ThreadState.release($0) })
        precondition(status == 0, "UIKit: no thread-specific key left (\(status))")
        return key
    }()

    private static func release(_ pointer: UnsafeMutableRawPointer?) {
        if let pointer { Unmanaged<_ThreadState>.fromOpaque(pointer).release() }
    }

    /// The calling thread's state, made on first use.
    static var current: _ThreadState {
        if let pointer = pthread_getspecific(key) { return Unmanaged<_ThreadState>.fromOpaque(pointer).takeUnretainedValue() }
        let state = _ThreadState()
        pthread_setspecific(key, Unmanaged.passRetained(state).toOpaque())
        return state
    }
}

/// A value the main thread (usually) sets and any thread reads. `lock` isn't recursive: don't call out of
/// `withLock`.
final class _Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value

    init(_ value: Value) { stored = value }

    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set {
            lock.lock()
            let old = stored
            stored = newValue
            lock.unlock()
            // Freed after unlocking, as a deinit could come back here.
            withExtendedLifetime(old) {}
        }
    }

    func withLock<R>(_ body: (inout Value) throws -> R) rethrows -> R {
        lock.lock()
        defer { lock.unlock() }
        return try body(&stored)
    }
}
