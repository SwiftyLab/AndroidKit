import Dispatch
import Foundation

/// A repeating timer on the main queue for the demos' live readouts. Android's main thread runs its own looper
/// rather than a `RunLoop`, so a closure `Timer` never fires there (see the UIKit limits); a dispatch timer does.
final class MainTicker {
    private let source: DispatchSourceTimer

    init(every interval: TimeInterval, _ tick: @escaping @MainActor () -> Void) {
        source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now() + interval, repeating: interval)
        source.setEventHandler { MainActor.assumeIsolated { tick() } }
        source.resume()
    }

    func invalidate() { source.cancel() }

    deinit { source.cancel() }
}
