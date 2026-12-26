import Foundation

/// What takes payments behind PassKit's API. iOS has Apple Pay; Android's wallet is Google Pay, which needs Play
/// Services libraries (or a payment processor's SDK) that AndroidKit doesn't depend on; an app adds one with
/// `PACKAGING=gradle DEPENDENCIES=...`, then sets `PaymentProviders.current` to a provider wrapping it, as early as
/// it launches, and PassKit's controllers and button then work as they do with Apple Pay. Without one,
/// `UnavailablePaymentProvider` says payments can't be made, as iOS does on a device without Apple Pay.
@preconcurrency @MainActor public protocol PaymentProvider: AnyObject {
    /// Whether the device can pay at all.
    func canMakePayments() -> Bool
    /// Whether the user has a card on one of the networks, with the capabilities, ready to pay with.
    func canMakePayments(usingNetworks supportedNetworks: [PKPaymentNetwork], capabilities: PKMerchantCapability) -> Bool
    /// Shows the provider's payment sheet for the request. Call `session.authorize` with each payment the user
    /// authorizes (it answers how processing went, for the sheet to show), the session's `select...` and
    /// `changeCouponCode` methods when the user changes those on the sheet, and `session.finish()` once, when the
    /// sheet has closed. Return false when the sheet can't be shown; the session then finishes by itself. For a
    /// disbursement, `session.disbursementRequest` is set and `request` holds the same details.
    func presentPaymentSheet(for request: PKPaymentRequest, session: PaymentSession) -> Bool
    /// Closes the sheet of a session that hasn't finished, when the app dismisses a `PKPaymentAuthorizationController`.
    /// Call `session.finish()` once it's closed. By default it does nothing.
    func dismissPaymentSheet(for session: PaymentSession)
    /// Whether the provider can pay money out to a card on one of the networks. False by default.
    func supportsDisbursements(usingNetworks supportedNetworks: [PKPaymentNetwork]?, capabilities: PKMerchantCapability) -> Bool
    /// The text the payment button shows, e.g. the wallet's name.
    func paymentButtonTitle(for type: PKPaymentButtonType) -> String
}

extension PaymentProvider {
    public func paymentButtonTitle(for type: PKPaymentButtonType) -> String { type._defaultTitle }
    public func dismissPaymentSheet(for session: PaymentSession) {}
    public func supportsDisbursements(usingNetworks supportedNetworks: [PKPaymentNetwork]?, capabilities: PKMerchantCapability) -> Bool {
        false
    }
}

/// The payment provider in use.
@preconcurrency @MainActor public enum PaymentProviders {
    /// `UnavailablePaymentProvider` by default.
    public static var current: any PaymentProvider = UnavailablePaymentProvider()

    /// The provider, from code that isn't isolated to the main actor, as iOS's class methods aren't: on the main
    /// thread directly, elsewhere by waiting for the main thread.
    nonisolated static func _withCurrent<T>(_ body: @MainActor (any PaymentProvider) -> T) -> T {
        if _PassKitMainQueue.isCurrent { return MainActor.assumeIsolated { body(current) } }
        return DispatchQueue.main.sync { MainActor.assumeIsolated { body(current) } }
    }
}

/// No way to pay: `canMakePayments()` is false and the payment sheet never shows.
@preconcurrency @MainActor public final class UnavailablePaymentProvider: PaymentProvider {
    public init() {}
    public func canMakePayments() -> Bool { false }
    public func canMakePayments(usingNetworks supportedNetworks: [PKPaymentNetwork], capabilities: PKMerchantCapability) -> Bool { false }
    public func presentPaymentSheet(for request: PKPaymentRequest, session: PaymentSession) -> Bool { false }
}

/// What a session relays to the controller's delegate.
struct _PaymentSessionHandlers {
    var authorize: @MainActor (PKPayment, @escaping (PKPaymentAuthorizationResult) -> Void) -> Void
    var shippingMethod: @MainActor (PKShippingMethod, @escaping (PKPaymentRequestShippingMethodUpdate) -> Void) -> Void
    var shippingContact: @MainActor (PKContact, @escaping (PKPaymentRequestShippingContactUpdate) -> Void) -> Void
    var paymentMethod: @MainActor (PKPaymentMethod, @escaping (PKPaymentRequestPaymentMethodUpdate) -> Void) -> Void
    var couponCode: @MainActor (String, @escaping (PKPaymentRequestCouponCodeUpdate) -> Void) -> Void
    var finish: @MainActor () -> Void
}

/// One showing of a provider's payment sheet, which relays to the controller's delegate.
@preconcurrency @MainActor public final class PaymentSession {
    public let request: PKPaymentRequest
    /// Set when the sheet pays money out rather than in.
    public let disbursementRequest: PKDisbursementRequest?
    private let handlers: _PaymentSessionHandlers
    public private(set) var isFinished = false

    init(request: PKPaymentRequest, disbursementRequest: PKDisbursementRequest? = nil, handlers: _PaymentSessionHandlers) {
        self.request = request
        self.disbursementRequest = disbursementRequest
        self.handlers = handlers
    }

    /// The user authorized `payment`; `completion` gets how the app processed it (on the main thread).
    public func authorize(_ payment: PKPayment, completion: @escaping (PKPaymentAuthorizationResult) -> Void) {
        guard !isFinished else { return }
        handlers.authorize(payment, completion)
    }

    /// The user picked a shipping method; `completion` gets the summary items and methods to show now.
    public func selectShippingMethod(_ shippingMethod: PKShippingMethod, completion: @escaping (PKPaymentRequestShippingMethodUpdate) -> Void) {
        guard !isFinished else { return }
        handlers.shippingMethod(shippingMethod, completion)
    }

    /// The user picked a shipping contact (the provider may redact it, as iOS does, until the payment is
    /// authorized); `completion` gets the summary items, methods and errors to show now.
    public func selectShippingContact(_ contact: PKContact, completion: @escaping (PKPaymentRequestShippingContactUpdate) -> Void) {
        guard !isFinished else { return }
        handlers.shippingContact(contact, completion)
    }

    /// The user picked a card; `completion` gets the summary items and errors to show now.
    public func selectPaymentMethod(_ paymentMethod: PKPaymentMethod, completion: @escaping (PKPaymentRequestPaymentMethodUpdate) -> Void) {
        guard !isFinished else { return }
        handlers.paymentMethod(paymentMethod, completion)
    }

    /// The user entered a coupon code; `completion` gets the summary items, methods and errors to show now.
    public func changeCouponCode(_ couponCode: String, completion: @escaping (PKPaymentRequestCouponCodeUpdate) -> Void) {
        guard !isFinished else { return }
        handlers.couponCode(couponCode, completion)
    }

    /// The sheet has closed. Later calls do nothing.
    public func finish() {
        guard !isFinished else { return }
        isFinished = true
        handlers.finish()
    }
}

/// How a delegate method left to its default reaches the async form when the delegate only has that: the
/// handler form's default calls the older completion form inside `run`, and that one's default, finding the
/// call in progress, has the async form answer it. They run on the main thread, one inside the other.
enum _PendingAnswer {
    final class Box {
        var answer: ((Any) -> Void)?
        init(_ answer: @escaping (Any) -> Void) { self.answer = answer }
    }

    nonisolated(unsafe) static var stack: [Box] = []

    /// Runs `legacy`, the older form, with `answer` available to its default through `take`.
    static func run<R>(answer: @escaping (R) -> Void, legacy: (_ claimed: @escaping () -> Bool) -> Void) {
        let box = Box { answer($0 as! R) }
        stack.append(box)
        defer { stack.removeAll { $0 === box } }
        legacy {
            guard box.answer != nil else { return false }
            box.answer = nil
            return true
        }
    }

    /// The answer of the call in progress, taken so the older form's own completion is ignored.
    static func take<R>(_ type: R.Type) -> ((R) -> Void)? {
        guard let box = stack.last, let answer = box.answer else { return nil }
        box.answer = nil
        return { answer($0) }
    }
}

/// Whether the main actor is running the caller. It runs on the main queue, which is not always the main thread
/// (in tests).
enum _PassKitMainQueue {
    nonisolated(unsafe) private static let key: DispatchSpecificKey<Bool> = {
        let key = DispatchSpecificKey<Bool>()
        DispatchQueue.main.setSpecific(key: key, value: true)
        return key
    }()

    static var isCurrent: Bool { Thread.isMainThread || DispatchQueue.getSpecific(key: key) == true }
}
