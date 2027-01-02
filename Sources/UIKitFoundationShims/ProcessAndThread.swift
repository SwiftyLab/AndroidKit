// Names of iOS's `Thread` and `ProcessInfo` that Android's Foundation lacks or spells differently.
import Foundation

extension Thread {
    /// The main thread. Android's Foundation calls it `mainThread`; iOS imports `+[NSThread mainThread]` as `main`,
    /// beside the instance method `main()` that a thread runs.
    public class var main: Thread { mainThread }
}

extension ProcessInfo {
    /// Whether this is an iPhone or iPad app running on a Mac: never, on Android.
    public var isiOSAppOnMac: Bool { false }

    /// Whether this is a Mac Catalyst app: never, on Android.
    public var isMacCatalystApp: Bool { false }
}
