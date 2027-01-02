// `NotificationCenter.addObserver(_:selector:name:object:)`, which Android's Foundation lacks (it has only the
// closure-based observers). Each registration is a closure observer that performs the selector on the
// observer, which must adopt `SelectorPerforming`.
import Foundation

extension NotificationCenter {
    /// Calls `selector` on `observer` with each notification named `name` (any, when nil) posted by `object`
    /// (anyone, when nil), on the posting thread. As on iOS, the observer isn't retained, and is dropped once it
    /// deinitializes.
    ///
    /// Differs from iOS: `observer` must adopt `SelectorPerforming` (see `@SelectorTarget`); others are reported
    /// to `SelectorDispatch.failureHandler` and not registered. Registering the same observer, selector, name and
    /// object twice delivers twice, as on iOS.
    public func addObserver(_ observer: Any, selector: Selector, name: NSNotification.Name?, object: Any?) {
        guard let target = observer as? SelectorPerforming else {
            SelectorDispatch.report(.unsupported(
                "\(type(of: observer)) must adopt SelectorPerforming to observe \(name?.rawValue ?? "notifications") with \(selector.name)"
            ))
            return
        }
        let registration = SelectorObservers.Registration(observer: target, selector: selector, name: name, object: object)
        let token = addObserver(forName: name, object: object, queue: nil) { [weak self, weak registration] note in
            guard let registration else { return }
            if let target = registration.observer {
                target.perform(registration.selector, with: note)
            } else {
                // The observer is gone: stop listening for it.
                self?.removeSelectorRegistration(registration)
            }
        }
        registration.token = token
        // Registrations whose observers are gone (and haven't heard a notification since) go now.
        for dead in SelectorObservers.shared.add(registration, center: self) {
            if let token = dead.token { removeObserver(token as Any, name: nil, object: nil) }
        }
    }

    /// Removes `observer`'s selector registrations (as well as closure observers, when `observer` is the token
    /// one returned). As on iOS, this works in the observer's own `deinit`.
    ///
    /// Differs from iOS: this overload takes `AnyObject`, as Android's Foundation already has the `Any` one,
    /// which only knows closure tokens. A call with an observer typed `Any` reaches that one; cast it to
    /// `AnyObject` or call `removeSelectorObservers(_:)`.
    public func removeObserver(_ observer: AnyObject) {
        removeSelectorObservers(observer)
        removeObserver(observer as Any, name: nil, object: nil)
    }

    /// Removes `observer`'s selector registrations for `name` (all, when nil) and `object` (all, when nil),
    /// and closure observers as `removeObserver(_:name:object:)` does. Same overload note as
    /// `removeObserver(_:)`.
    public func removeObserver(_ observer: AnyObject, name: NSNotification.Name?, object: Any?) {
        removeSelectorObservers(observer, name: name, object: object)
        removeObserver(observer as Any, name: name, object: object)
    }

    /// Removes the selector registrations of `observer` (made with `addObserver(_:selector:name:object:)`) for
    /// `name` and `object` (all, when nil).
    public func removeSelectorObservers(_ observer: Any, name: NSNotification.Name? = nil, object: Any? = nil) {
        let removed = SelectorObservers.shared.remove(center: self, observer: observer as AnyObject, name: name, object: object)
        for registration in removed {
            if let token = registration.token { removeObserver(token as Any, name: nil, object: nil) }
        }
    }

    fileprivate func removeSelectorRegistration(_ registration: SelectorObservers.Registration) {
        guard SelectorObservers.shared.remove(registration, center: self) else { return }
        if let token = registration.token { removeObserver(token as Any, name: nil, object: nil) }
    }
}

/// The selector registrations of every notification center, by center and observer.
final class SelectorObservers: @unchecked Sendable {
    static let shared = SelectorObservers()

    final class Registration: @unchecked Sendable {
        weak var observer: SelectorPerforming?
        let observerID: ObjectIdentifier
        let selector: Selector
        let name: NSNotification.Name?
        weak var object: AnyObject?
        let hasObject: Bool
        var token: NSObjectProtocol?

        init(observer: SelectorPerforming, selector: Selector, name: NSNotification.Name?, object: Any?) {
            self.observer = observer
            observerID = ObjectIdentifier(observer)
            self.selector = selector
            self.name = name
            self.object = object.map { $0 as AnyObject }
            hasObject = object != nil
        }
    }

    private struct CenterRegistrations {
        weak var center: NotificationCenter?
        var registrations: [Registration] = []
    }

    private let lock = NSLock()
    private var centers: [ObjectIdentifier: CenterRegistrations] = [:]

    /// Adds `registration`, returning the ones it found whose observers are gone, now removed.
    func add(_ registration: Registration, center: NotificationCenter) -> [Registration] {
        lock.lock(); defer { lock.unlock() }
        let id = ObjectIdentifier(center)
        // Entries of centers that are gone, whose addresses a new center may reuse, are dropped.
        centers = centers.filter { $0.value.center != nil }
        if centers[id]?.center !== center { centers[id] = CenterRegistrations(center: center) }
        var dead: [Registration] = []
        centers[id]!.registrations.removeAll { registration in
            guard registration.observer == nil else { return false }
            dead.append(registration)
            return true
        }
        centers[id]!.registrations.append(registration)
        return dead
    }

    /// Removes and returns the registrations of `observer` matching `name` and `object` (any, when nil).
    func remove(center: NotificationCenter, observer: AnyObject, name: NSNotification.Name?, object: Any?) -> [Registration] {
        lock.lock(); defer { lock.unlock() }
        let id = ObjectIdentifier(center)
        guard var entry = centers[id], entry.center === center else { return [] }
        let observerID = ObjectIdentifier(observer)
        let objectRef = object.map { $0 as AnyObject }
        var removed: [Registration] = []
        entry.registrations.removeAll { registration in
            // Identity, checked against the live observer so a reused address doesn't match a registration
            // of someone else. One whose observer reads nil matches too: that's `observer` calling this in its
            // own deinit (when weak references already read nil), or a dead object's, which may go anyway.
            guard registration.observerID == observerID,
                  registration.observer == nil || registration.observer === observer
            else { return false }
            if let name, registration.name != name { return false }
            if let objectRef, !(registration.hasObject && registration.object === objectRef) { return false }
            removed.append(registration)
            return true
        }
        centers[id] = entry
        return removed
    }

    /// Removes `registration`, returning whether it was still there.
    func remove(_ registration: Registration, center: NotificationCenter) -> Bool {
        lock.lock(); defer { lock.unlock() }
        let id = ObjectIdentifier(center)
        guard centers[id]?.center === center,
              let index = centers[id]?.registrations.firstIndex(where: { $0 === registration })
        else { return false }
        centers[id]!.registrations.remove(at: index)
        return true
    }

    /// The number of registrations `center` holds (for tests).
    func count(center: NotificationCenter) -> Int {
        lock.lock(); defer { lock.unlock() }
        guard let entry = centers[ObjectIdentifier(center)], entry.center === center else { return 0 }
        return entry.registrations.count
    }
}
