// Services made on first use and kept by the address of their activity. Android frees an activity's
// `ANativeActivity` when it's destroyed, and a later activity can be given the same address, so every cache
// is emptied when an activity goes: one that isn't would hand the new activity a service holding the dead
// activity's Java objects.

/// A service kept for one activity, the last that asked. Only used on the main thread.
public final class PerActivityCache<Service> {
    private var entry: (activity: UnsafeRawPointer, service: Service)?

    public init() { PerActivityCaches.drops.append { [weak self] in self?.entry = nil } }

    /// The activity's service, made when it's first asked for.
    public func service(for activity: UnsafeRawPointer, make: () -> Service) -> Service {
        if let entry, entry.activity == activity { return entry.service }
        let made = make()
        entry = (activity, made)
        return made
    }
}

public enum PerActivityCaches {
    nonisolated(unsafe) fileprivate static var drops: [() -> Void] = []

    /// Empties every cache: the activity is gone.
    public static func activityDestroyed() {
        for drop in drops { drop() }
    }
}
