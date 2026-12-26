import UIKit

/// Hears what happens on the payment sheet. Dismiss the controller from
/// `paymentAuthorizationViewControllerDidFinish(_:)`.
/// Not isolated to the main actor, as on iOS, though the controller only calls it on the main thread: main-actor
/// delegates conform with `@preconcurrency`. Each event has a handler form, an async form and, for some, an older
/// completion form; implement any one of them. The controller calls the handler form, whose default reaches the
/// others.
public protocol PKPaymentAuthorizationViewControllerDelegate: AnyObject {
    /// The sheet has closed, after a payment or without one.
    func paymentAuthorizationViewControllerDidFinish(_ controller: PKPaymentAuthorizationViewController)
    /// The user authorized a payment: process it, then call `completion` with how that went.
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didAuthorizePayment payment: PKPayment,
                                            handler completion: @escaping @Sendable (PKPaymentAuthorizationResult) -> Void)
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                            didAuthorizePayment payment: PKPayment) async -> PKPaymentAuthorizationResult
    /// The older form of the methods above.
    @available(*, deprecated, message: "Use paymentAuthorizationViewController(_:didAuthorizePayment:handler:)")
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didAuthorizePayment payment: PKPayment,
                                            completion: @escaping @Sendable (PKPaymentAuthorizationStatus) -> Void)
    func paymentAuthorizationViewControllerWillAuthorizePayment(_ controller: PKPaymentAuthorizationViewController)

    /// The user picked a shipping method: answer with the summary items to show.
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect shippingMethod: PKShippingMethod,
                                            handler completion: @escaping @Sendable (PKPaymentRequestShippingMethodUpdate) -> Void)
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                            didSelect shippingMethod: PKShippingMethod) async -> PKPaymentRequestShippingMethodUpdate
    @available(*, deprecated, message: "Use paymentAuthorizationViewController(_:didSelect:handler:)")
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect shippingMethod: PKShippingMethod,
                                            completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKPaymentSummaryItem]) -> Void)

    /// The user picked a shipping contact: answer with the summary items, shipping methods and errors to show.
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelectShippingContact contact: PKContact,
                                            handler completion: @escaping @Sendable (PKPaymentRequestShippingContactUpdate) -> Void)
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                            didSelectShippingContact contact: PKContact) async -> PKPaymentRequestShippingContactUpdate
    @available(*, deprecated, message: "Use paymentAuthorizationViewController(_:didSelectShippingContact:handler:)")
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelectShippingContact contact: PKContact,
                                            completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKShippingMethod],
                                                                             [PKPaymentSummaryItem]) -> Void)

    /// The user picked a card: answer with the summary items and errors to show.
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect paymentMethod: PKPaymentMethod,
                                            handler completion: @escaping @Sendable (PKPaymentRequestPaymentMethodUpdate) -> Void)
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                            didSelect paymentMethod: PKPaymentMethod) async -> PKPaymentRequestPaymentMethodUpdate
    @available(*, deprecated, message: "Use paymentAuthorizationViewController(_:didSelect:handler:)")
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect paymentMethod: PKPaymentMethod,
                                            completion: @escaping @Sendable ([PKPaymentSummaryItem]) -> Void)

    /// The user entered a coupon code: answer with the summary items, shipping methods and errors to show.
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didChangeCouponCode couponCode: String,
                                            handler completion: @escaping @Sendable (PKPaymentRequestCouponCodeUpdate) -> Void)
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                            didChangeCouponCode couponCode: String) async -> PKPaymentRequestCouponCodeUpdate

    /// The sheet needs a new merchant session, for payments on the web. Android's providers don't ask.
    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                            didRequestMerchantSessionUpdate handler: @escaping @Sendable (PKPaymentRequestMerchantSessionUpdate) -> Void)
    func paymentAuthorizationViewControllerDidRequestMerchantSessionUpdate(controller: PKPaymentAuthorizationViewController) async
        -> PKPaymentRequestMerchantSessionUpdate
}

extension PKPaymentAuthorizationViewControllerDelegate {
    public func paymentAuthorizationViewControllerWillAuthorizePayment(_ controller: PKPaymentAuthorizationViewController) {}

    // Authorizing.

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didAuthorizePayment payment: PKPayment,
                                                   handler completion: @escaping @Sendable (PKPaymentAuthorizationResult) -> Void) {
        _PendingAnswer.run(answer: completion) { claimed in
            _legacyAuthorize(controller, payment) { status in
                if claimed() { completion(PKPaymentAuthorizationResult(status: status, errors: nil)) }
            }
        }
    }

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                                   didAuthorizePayment payment: PKPayment) async -> PKPaymentAuthorizationResult {
        // Without any of the forms nothing processes the payment, so it fails.
        PKPaymentAuthorizationResult(status: .failure, errors: nil)
    }

    @available(*, deprecated)
    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didAuthorizePayment payment: PKPayment,
                                                   completion: @escaping @Sendable (PKPaymentAuthorizationStatus) -> Void) {
        if let answer = _PendingAnswer.take(PKPaymentAuthorizationResult.self) {
            Task { @MainActor in answer(await self.paymentAuthorizationViewController(controller, didAuthorizePayment: payment)) }
        } else {
            completion(.failure)
        }
    }

    // Shipping methods.

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect shippingMethod: PKShippingMethod,
                                                   handler completion: @escaping @Sendable (PKPaymentRequestShippingMethodUpdate) -> Void) {
        _PendingAnswer.run(answer: completion) { claimed in
            _legacyShippingMethod(controller, shippingMethod) { status, items in
                guard claimed() else { return }
                let update = PKPaymentRequestShippingMethodUpdate(paymentSummaryItems: items)
                update.status = status
                completion(update)
            }
        }
    }

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                                   didSelect shippingMethod: PKShippingMethod) async -> PKPaymentRequestShippingMethodUpdate {
        PKPaymentRequestShippingMethodUpdate(paymentSummaryItems: await controller._request.paymentSummaryItems)
    }

    @available(*, deprecated)
    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect shippingMethod: PKShippingMethod,
                                                   completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKPaymentSummaryItem]) -> Void) {
        if let answer = _PendingAnswer.take(PKPaymentRequestShippingMethodUpdate.self) {
            Task { @MainActor in answer(await self.paymentAuthorizationViewController(controller, didSelect: shippingMethod)) }
        } else {
            MainActor.assumeIsolated { completion(.success, controller._request.paymentSummaryItems) }
        }
    }

    // Shipping contacts.

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelectShippingContact contact: PKContact,
                                                   handler completion: @escaping @Sendable (PKPaymentRequestShippingContactUpdate) -> Void) {
        _PendingAnswer.run(answer: completion) { claimed in
            _legacyShippingContact(controller, contact) { status, methods, items in
                guard claimed() else { return }
                let update = PKPaymentRequestShippingContactUpdate(errors: nil, paymentSummaryItems: items, shippingMethods: methods)
                update.status = status
                completion(update)
            }
        }
    }

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                                   didSelectShippingContact contact: PKContact) async -> PKPaymentRequestShippingContactUpdate {
        let request = await controller._request
        return PKPaymentRequestShippingContactUpdate(errors: nil, paymentSummaryItems: request.paymentSummaryItems,
                                                     shippingMethods: request.shippingMethods ?? [])
    }

    @available(*, deprecated)
    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelectShippingContact contact: PKContact,
                                                   completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKShippingMethod],
                                                                                    [PKPaymentSummaryItem]) -> Void) {
        if let answer = _PendingAnswer.take(PKPaymentRequestShippingContactUpdate.self) {
            Task { @MainActor in answer(await self.paymentAuthorizationViewController(controller, didSelectShippingContact: contact)) }
        } else {
            MainActor.assumeIsolated {
                completion(.success, controller._request.shippingMethods ?? [], controller._request.paymentSummaryItems)
            }
        }
    }

    // Cards.

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect paymentMethod: PKPaymentMethod,
                                                   handler completion: @escaping @Sendable (PKPaymentRequestPaymentMethodUpdate) -> Void) {
        _PendingAnswer.run(answer: completion) { claimed in
            _legacyPaymentMethod(controller, paymentMethod) { items in
                if claimed() { completion(PKPaymentRequestPaymentMethodUpdate(errors: nil, paymentSummaryItems: items)) }
            }
        }
    }

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                                   didSelect paymentMethod: PKPaymentMethod) async -> PKPaymentRequestPaymentMethodUpdate {
        PKPaymentRequestPaymentMethodUpdate(errors: nil, paymentSummaryItems: await controller._request.paymentSummaryItems)
    }

    @available(*, deprecated)
    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelect paymentMethod: PKPaymentMethod,
                                                   completion: @escaping @Sendable ([PKPaymentSummaryItem]) -> Void) {
        if let answer = _PendingAnswer.take(PKPaymentRequestPaymentMethodUpdate.self) {
            Task { @MainActor in answer(await self.paymentAuthorizationViewController(controller, didSelect: paymentMethod)) }
        } else {
            MainActor.assumeIsolated { completion(controller._request.paymentSummaryItems) }
        }
    }

    // Coupon codes and merchant sessions, which have no older form.

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didChangeCouponCode couponCode: String,
                                                   handler completion: @escaping @Sendable (PKPaymentRequestCouponCodeUpdate) -> Void) {
        Task { @MainActor in completion(await self.paymentAuthorizationViewController(controller, didChangeCouponCode: couponCode)) }
    }

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                                   didChangeCouponCode couponCode: String) async -> PKPaymentRequestCouponCodeUpdate {
        let request = await controller._request
        return PKPaymentRequestCouponCodeUpdate(errors: nil, paymentSummaryItems: request.paymentSummaryItems,
                                                shippingMethods: request.shippingMethods ?? [])
    }

    public func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController,
                                                   didRequestMerchantSessionUpdate handler: @escaping @Sendable (PKPaymentRequestMerchantSessionUpdate) -> Void) {
        Task { @MainActor in handler(await self.paymentAuthorizationViewControllerDidRequestMerchantSessionUpdate(controller: controller)) }
    }

    public func paymentAuthorizationViewControllerDidRequestMerchantSessionUpdate(controller: PKPaymentAuthorizationViewController) async
        -> PKPaymentRequestMerchantSessionUpdate {
        PKPaymentRequestMerchantSessionUpdate(status: .failure, merchantSession: nil)
    }

    // The older forms, called from the newer ones' defaults without a deprecation warning of their own.

    @available(*, deprecated)
    private func _legacyAuthorize(_ controller: PKPaymentAuthorizationViewController, _ payment: PKPayment,
                                  _ completion: @escaping @Sendable (PKPaymentAuthorizationStatus) -> Void) {
        paymentAuthorizationViewController(controller, didAuthorizePayment: payment, completion: completion)
    }

    @available(*, deprecated)
    private func _legacyShippingMethod(_ controller: PKPaymentAuthorizationViewController, _ method: PKShippingMethod,
                                       _ completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKPaymentSummaryItem]) -> Void) {
        paymentAuthorizationViewController(controller, didSelect: method, completion: completion)
    }

    @available(*, deprecated)
    private func _legacyShippingContact(_ controller: PKPaymentAuthorizationViewController, _ contact: PKContact,
                                        _ completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKShippingMethod],
                                                                           [PKPaymentSummaryItem]) -> Void) {
        paymentAuthorizationViewController(controller, didSelectShippingContact: contact, completion: completion)
    }

    @available(*, deprecated)
    private func _legacyPaymentMethod(_ controller: PKPaymentAuthorizationViewController, _ method: PKPaymentMethod,
                                      _ completion: @escaping @Sendable ([PKPaymentSummaryItem]) -> Void) {
        paymentAuthorizationViewController(controller, didSelect: method, completion: completion)
    }
}

/// The payment sheet, through `PaymentProviders.current`. Present it as on iOS: it stands, transparent, over the
/// presenter while the provider's sheet is up, relays each authorized payment and each change on the sheet to its
/// delegate, and tells the delegate when the sheet has closed. The initializer returns nil when the provider can't
/// take payments (the default one never can) or the request has no amounts, currency or country.
@preconcurrency @MainActor open class PKPaymentAuthorizationViewController: UIViewController {
    /// Whether the device can pay at all, as the provider says.
    nonisolated open class func canMakePayments() -> Bool {
        PaymentProviders._withCurrent { $0.canMakePayments() }
    }

    /// Whether the user can pay on one of the networks.
    nonisolated open class func canMakePayments(usingNetworks supportedNetworks: [PKPaymentNetwork]) -> Bool {
        PaymentProviders._withCurrent { $0.canMakePayments(usingNetworks: supportedNetworks, capabilities: []) }
    }

    nonisolated open class func canMakePayments(usingNetworks supportedNetworks: [PKPaymentNetwork],
                                                capabilities capabilties: PKMerchantCapability) -> Bool {
        PaymentProviders._withCurrent { $0.canMakePayments(usingNetworks: supportedNetworks, capabilities: capabilties) }
    }

    /// Whether the provider can pay money out to a card.
    nonisolated open class func supportsDisbursements() -> Bool {
        PaymentProviders._withCurrent { $0.supportsDisbursements(usingNetworks: nil, capabilities: []) }
    }

    nonisolated open class func supportsDisbursements(using supportedNetworks: [PKPaymentNetwork]) -> Bool {
        PaymentProviders._withCurrent { $0.supportsDisbursements(usingNetworks: supportedNetworks, capabilities: []) }
    }

    nonisolated open class func supportsDisbursements(using supportedNetworks: [PKPaymentNetwork], capabilities: PKMerchantCapability) -> Bool {
        PaymentProviders._withCurrent { $0.supportsDisbursements(usingNetworks: supportedNetworks, capabilities: capabilities) }
    }

    open weak var delegate: (any PKPaymentAuthorizationViewControllerDelegate)?

    let _request: PKPaymentRequest
    private let _disbursement: PKDisbursementRequest?
    private var _session: PaymentSession?

    public init?(paymentRequest request: PKPaymentRequest) {
        guard PaymentProviders.current.canMakePayments(), !request.paymentSummaryItems.isEmpty,
              !request.currencyCode.isEmpty, !request.countryCode.isEmpty else { return nil }
        _request = request
        _disbursement = nil
        super.init(nibName: nil, bundle: nil)
        _setUp()
    }

    /// A sheet that pays money out to the user's card. When the provider can't, it closes as soon as it's shown.
    public convenience init(disbursementRequest request: PKDisbursementRequest) {
        self.init(_disbursement: request)
    }

    init(_disbursement request: PKDisbursementRequest) {
        _request = request._paymentRequest
        _disbursement = request
        super.init(nibName: nil, bundle: nil)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        _request = PKPaymentRequest()
        _disbursement = nil
        super.init(coder: coder)
    }

    private func _setUp() {
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.2)
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard _session == nil else { return }
        let session = PaymentSession(request: _request, disbursementRequest: _disbursement, handlers: _handlers())
        _session = session
        let shown = (_disbursement == nil || PaymentProviders.current.supportsDisbursements(usingNetworks: _request.supportedNetworks,
                                                                                            capabilities: _request.merchantCapabilities))
            && PaymentProviders.current.presentPaymentSheet(for: _request, session: session)
        if !shown { session.finish() }
    }

    private func _handlers() -> _PaymentSessionHandlers {
        let request = _request
        return _PaymentSessionHandlers(
            authorize: { [weak self] payment, completion in
                guard let self, let delegate = self.delegate else {
                    completion(PKPaymentAuthorizationResult(status: .failure, errors: nil))
                    return
                }
                delegate.paymentAuthorizationViewControllerWillAuthorizePayment(self)
                delegate.paymentAuthorizationViewController(self, didAuthorizePayment: payment, handler: _onMain(completion))
            },
            shippingMethod: { [weak self] method, completion in
                guard let self, let delegate = self.delegate else {
                    return completion(PKPaymentRequestShippingMethodUpdate(paymentSummaryItems: request.paymentSummaryItems))
                }
                delegate.paymentAuthorizationViewController(self, didSelect: method, handler: _onMain { update in
                    request._apply(update)
                    completion(update)
                })
            },
            shippingContact: { [weak self] contact, completion in
                guard let self, let delegate = self.delegate else {
                    return completion(PKPaymentRequestShippingContactUpdate(errors: nil, paymentSummaryItems: request.paymentSummaryItems,
                                                                            shippingMethods: request.shippingMethods ?? []))
                }
                delegate.paymentAuthorizationViewController(self, didSelectShippingContact: contact, handler: _onMain { update in
                    request._apply(update)
                    completion(update)
                })
            },
            paymentMethod: { [weak self] method, completion in
                guard let self, let delegate = self.delegate else {
                    return completion(PKPaymentRequestPaymentMethodUpdate(errors: nil, paymentSummaryItems: request.paymentSummaryItems))
                }
                delegate.paymentAuthorizationViewController(self, didSelect: method, handler: _onMain { update in
                    request._apply(update)
                    completion(update)
                })
            },
            couponCode: { [weak self] code, completion in
                request.couponCode = code
                guard let self, let delegate = self.delegate else {
                    return completion(PKPaymentRequestCouponCodeUpdate(errors: nil, paymentSummaryItems: request.paymentSummaryItems,
                                                                       shippingMethods: request.shippingMethods ?? []))
                }
                delegate.paymentAuthorizationViewController(self, didChangeCouponCode: code, handler: _onMain { update in
                    request._apply(update)
                    completion(update)
                })
            },
            finish: { [weak self] in self?._finish() })
    }

    private func _finish() {
        if let delegate {
            delegate.paymentAuthorizationViewControllerDidFinish(self)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        }
    }
}

/// A completion that delegates may call from any thread, which answers on the main thread.
func _onMain<T>(_ body: @escaping @MainActor (T) -> Void) -> @Sendable (T) -> Void {
    nonisolated(unsafe) let body = body
    return { value in
        nonisolated(unsafe) let value = value
        if _PassKitMainQueue.isCurrent {
            MainActor.assumeIsolated { body(value) }
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated { body(value) } }
        }
    }
}

extension PKPaymentRequest {
    /// Takes an update's summary items and shipping methods, so the sheet and later defaults show them.
    func _apply(_ update: PKPaymentRequestUpdate) {
        if !update.paymentSummaryItems.isEmpty { paymentSummaryItems = update.paymentSummaryItems }
        if !update.shippingMethods.isEmpty { shippingMethods = update.shippingMethods }
        if let recurring = update.recurringPaymentRequest { recurringPaymentRequest = recurring }
        if let reload = update.automaticReloadPaymentRequest { automaticReloadPaymentRequest = reload }
        if let deferred = update.deferredPaymentRequest { deferredPaymentRequest = deferred }
        if let contexts = update.multiTokenContexts { multiTokenContexts = contexts }
    }
}

/// What the payment button says.
public enum PKPaymentButtonType: Int, Sendable {
    case plain = 0, buy, setUp, inStore, donate, checkout, book, subscribe, reload, addMoney, topUp, order, rent, support, contribute, tip
    case `continue`

    var _defaultTitle: String {
        switch self {
        case .plain, .inStore: return "Pay"
        case .buy: return "Buy"
        case .setUp: return "Set up"
        case .donate: return "Donate"
        case .checkout: return "Check out"
        case .book: return "Book"
        case .subscribe: return "Subscribe"
        case .reload: return "Reload"
        case .addMoney: return "Add money"
        case .topUp: return "Top up"
        case .order: return "Order"
        case .rent: return "Rent"
        case .support: return "Support"
        case .contribute: return "Contribute"
        case .tip: return "Tip"
        case .continue: return "Continue"
        }
    }
}

/// The payment button's colors.
public enum PKPaymentButtonStyle: Int, Sendable {
    case white = 0, whiteOutline, black
    /// Black in light mode, white in dark mode.
    case automatic
}

/// A button that starts a payment. It has no wallet's artwork: it shows the provider's title for its type
/// (`paymentButtonTitle(for:)`; "Pay", "Book" and so on by default) in its style's colors, with rounded corners.
@preconcurrency @MainActor open class PKPaymentButton: UIButton {
    public let paymentButtonType: PKPaymentButtonType
    public let paymentButtonStyle: PKPaymentButtonStyle

    /// The corners' radius; 4 by default.
    open var cornerRadius: CGFloat = 4 {
        didSet { layer.cornerRadius = cornerRadius }
    }

    public init(paymentButtonType type: PKPaymentButtonType, paymentButtonStyle style: PKPaymentButtonStyle) {
        paymentButtonType = type
        paymentButtonStyle = style
        super.init(frame: .zero)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        paymentButtonType = .plain
        paymentButtonStyle = .automatic
        super.init(coder: coder)
        _setUp()
    }

    public convenience init(type: PKPaymentButtonType, style: PKPaymentButtonStyle) {
        self.init(paymentButtonType: type, paymentButtonStyle: style)
    }

    /// The button never shows card art, so `disableCardArt` changes nothing.
    public convenience init(paymentButtonType type: PKPaymentButtonType, paymentButtonStyle style: PKPaymentButtonStyle, disableCardArt: Bool) {
        self.init(paymentButtonType: type, paymentButtonStyle: style)
    }

    public convenience init(type: PKPaymentButtonType, style: PKPaymentButtonStyle, disableCardArt: Bool) {
        self.init(paymentButtonType: type, paymentButtonStyle: style)
    }

    private func _setUp() {
        let title = PaymentProviders.current.paymentButtonTitle(for: paymentButtonType)
        let dark = UIColor.black, light = UIColor.white
        let background: UIColor, foreground: UIColor
        switch paymentButtonStyle {
        case .black: (background, foreground) = (dark, light)
        case .white, .whiteOutline: (background, foreground) = (light, dark)
        case .automatic:
            background = UIColor { $0.userInterfaceStyle == .dark ? light : dark }
            foreground = UIColor { $0.userInterfaceStyle == .dark ? dark : light }
        }
        backgroundColor = background
        setTitle(title, for: .normal)
        setTitleColor(foreground, for: .normal)
        setTitleColor(foreground.withAlphaComponent(0.5), for: .highlighted)
        titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        if paymentButtonStyle == .whiteOutline {
            layer.borderWidth = 1
            layer.borderColor = dark.cgColor
        }
        layer.cornerRadius = cornerRadius
        clipsToBounds = true
        accessibilityLabel = title
    }

    /// At least 140 by 30 points, as on iOS.
    open override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: max(size.width + 32, 140), height: max(size.height, 30))
    }
}
