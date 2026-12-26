// The sequence of promoted purchases the App Store starts, which Android doesn't have (Google Play never starts a
// purchase inside the app): the rest of `PurchaseIntent` is generated unavailable, and these conformances are too.

@available(Android, unavailable, message: "Not available on Android: App Store promoted purchases; Google Play never starts a purchase inside the app")
extension PurchaseIntent.PurchaseIntents: AsyncSequence {
    public typealias Element = PurchaseIntent
}

@available(Android, unavailable, message: "Not available on Android: App Store promoted purchases; Google Play never starts a purchase inside the app")
extension PurchaseIntent.PurchaseIntents.AsyncIterator: AsyncIteratorProtocol {
    public typealias Element = PurchaseIntent.PurchaseIntents.Element
}
