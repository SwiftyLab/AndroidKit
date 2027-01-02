import UIKit

/// Hears what happens on a `PKPaymentAuthorizationController`'s sheet. Dismiss the controller from
/// `paymentAuthorizationControllerDidFinish(_:)`. As with the view controller's delegate, each event has a handler
/// form, an async form and, for some, an older completion form; implement any one of them.
public protocol PKPaymentAuthorizationControllerDelegate: AnyObject {
    /// The sheet has closed, after a payment or without one.
    @MainActor func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController)
    @MainActor func paymentAuthorizationControllerWillAuthorizePayment(_ controller: PKPaymentAuthorizationController)

    /// The user authorized a payment: process it, then call `completion` with how that went.
    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didAuthorizePayment payment: PKPayment,
                                                   handler completion: @escaping (PKPaymentAuthorizationResult) -> Void)
    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                   didAuthorizePayment payment: PKPayment) async -> PKPaymentAuthorizationResult
    @available(*, deprecated, message: "Use paymentAuthorizationController(_:didAuthorizePayment:handler:)")
    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didAuthorizePayment payment: PKPayment,
                                        completion: @escaping @Sendable (PKPaymentAuthorizationStatus) -> Void)

    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectShippingMethod shippingMethod: PKShippingMethod,
                                                   handler completion: @escaping (PKPaymentRequestShippingMethodUpdate) -> Void)
    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                   didSelectShippingMethod shippingMethod: PKShippingMethod) async -> PKPaymentRequestShippingMethodUpdate
    @available(*, deprecated, message: "Use paymentAuthorizationController(_:didSelectShippingMethod:handler:)")
    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectShippingMethod shippingMethod: PKShippingMethod,
                                        completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKPaymentSummaryItem]) -> Void)

    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectShippingContact contact: PKContact,
                                                   handler completion: @escaping (PKPaymentRequestShippingContactUpdate) -> Void)
    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                   didSelectShippingContact contact: PKContact) async -> PKPaymentRequestShippingContactUpdate
    @available(*, deprecated, message: "Use paymentAuthorizationController(_:didSelectShippingContact:handler:)")
    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectShippingContact contact: PKContact,
                                        completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKShippingMethod], [PKPaymentSummaryItem]) -> Void)

    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectPaymentMethod paymentMethod: PKPaymentMethod,
                                                   handler completion: @escaping (PKPaymentRequestPaymentMethodUpdate) -> Void)
    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                   didSelectPaymentMethod paymentMethod: PKPaymentMethod) async -> PKPaymentRequestPaymentMethodUpdate
    @available(*, deprecated, message: "Use paymentAuthorizationController(_:didSelectPaymentMethod:handler:)")
    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectPaymentMethod paymentMethod: PKPaymentMethod,
                                        completion: @escaping @Sendable ([PKPaymentSummaryItem]) -> Void)

    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didChangeCouponCode couponCode: String,
                                                   handler completion: @escaping (PKPaymentRequestCouponCodeUpdate) -> Void)
    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                   didChangeCouponCode couponCode: String) async -> PKPaymentRequestCouponCodeUpdate

    /// The sheet needs a new merchant session, for payments on the web. Android's providers don't ask.
    @MainActor func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                   didRequestMerchantSessionUpdate handler: @escaping (PKPaymentRequestMerchantSessionUpdate) -> Void)
    @MainActor func paymentAuthorizationControllerDidRequestMerchantSessionUpdate(controller: PKPaymentAuthorizationController) async
        -> PKPaymentRequestMerchantSessionUpdate

    /// The window to show the sheet over; the key window when nil, which is the default.
    func presentationWindow(for controller: PKPaymentAuthorizationController) -> UIWindow?
}

extension PKPaymentAuthorizationControllerDelegate {
    @MainActor public func paymentAuthorizationControllerWillAuthorizePayment(_ controller: PKPaymentAuthorizationController) {}

    public func presentationWindow(for controller: PKPaymentAuthorizationController) -> UIWindow? { nil }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didAuthorizePayment payment: PKPayment,
                                                          handler completion: @escaping (PKPaymentAuthorizationResult) -> Void) {
        _PendingAnswer.run(answer: completion) { claimed in
            _legacyAuthorize(controller, payment) { status in
                let result = PKPaymentAuthorizationResult(status: status, errors: nil)
                nonisolated(unsafe) let answer = { if claimed() { completion(result) } }
                _onMain { (_: Void) in answer() }(())
            }
        }
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                          didAuthorizePayment payment: PKPayment) async -> PKPaymentAuthorizationResult {
        PKPaymentAuthorizationResult(status: .failure, errors: nil)
    }

    @available(*, deprecated)
    public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didAuthorizePayment payment: PKPayment,
                                               completion: @escaping @Sendable (PKPaymentAuthorizationStatus) -> Void) {
        if let answer = _PendingAnswer.take(PKPaymentAuthorizationResult.self) {
            Task { @MainActor in answer(await self.paymentAuthorizationController(controller, didAuthorizePayment: payment)) }
        } else {
            completion(.failure)
        }
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                          didSelectShippingMethod shippingMethod: PKShippingMethod,
                                                          handler completion: @escaping (PKPaymentRequestShippingMethodUpdate) -> Void) {
        _PendingAnswer.run(answer: completion) { claimed in
            _legacyShippingMethod(controller, shippingMethod) { status, items in
                let update = PKPaymentRequestShippingMethodUpdate(paymentSummaryItems: items)
                update.status = status
                nonisolated(unsafe) let answer = { if claimed() { completion(update) } }
                _onMain { (_: Void) in answer() }(())
            }
        }
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                          didSelectShippingMethod shippingMethod: PKShippingMethod) async
        -> PKPaymentRequestShippingMethodUpdate {
        PKPaymentRequestShippingMethodUpdate(paymentSummaryItems: controller._request.paymentSummaryItems)
    }

    @available(*, deprecated)
    public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectShippingMethod shippingMethod: PKShippingMethod,
                                               completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKPaymentSummaryItem]) -> Void) {
        if let answer = _PendingAnswer.take(PKPaymentRequestShippingMethodUpdate.self) {
            Task { @MainActor in answer(await self.paymentAuthorizationController(controller, didSelectShippingMethod: shippingMethod)) }
        } else {
            completion(.success, controller._request.paymentSummaryItems)
        }
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectShippingContact contact: PKContact,
                                                          handler completion: @escaping (PKPaymentRequestShippingContactUpdate) -> Void) {
        _PendingAnswer.run(answer: completion) { claimed in
            _legacyShippingContact(controller, contact) { status, methods, items in
                let update = PKPaymentRequestShippingContactUpdate(errors: nil, paymentSummaryItems: items, shippingMethods: methods)
                update.status = status
                nonisolated(unsafe) let answer = { if claimed() { completion(update) } }
                _onMain { (_: Void) in answer() }(())
            }
        }
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                          didSelectShippingContact contact: PKContact) async -> PKPaymentRequestShippingContactUpdate {
        PKPaymentRequestShippingContactUpdate(errors: nil, paymentSummaryItems: controller._request.paymentSummaryItems,
                                              shippingMethods: controller._request.shippingMethods ?? [])
    }

    @available(*, deprecated)
    public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectShippingContact contact: PKContact,
                                               completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKShippingMethod],
                                                                                [PKPaymentSummaryItem]) -> Void) {
        if let answer = _PendingAnswer.take(PKPaymentRequestShippingContactUpdate.self) {
            Task { @MainActor in answer(await self.paymentAuthorizationController(controller, didSelectShippingContact: contact)) }
        } else {
            completion(.success, controller._request.shippingMethods ?? [], controller._request.paymentSummaryItems)
        }
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                          didSelectPaymentMethod paymentMethod: PKPaymentMethod,
                                                          handler completion: @escaping (PKPaymentRequestPaymentMethodUpdate) -> Void) {
        _PendingAnswer.run(answer: completion) { claimed in
            _legacyPaymentMethod(controller, paymentMethod) { items in
                let update = PKPaymentRequestPaymentMethodUpdate(errors: nil, paymentSummaryItems: items)
                nonisolated(unsafe) let answer = { if claimed() { completion(update) } }
                _onMain { (_: Void) in answer() }(())
            }
        }
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                          didSelectPaymentMethod paymentMethod: PKPaymentMethod) async
        -> PKPaymentRequestPaymentMethodUpdate {
        PKPaymentRequestPaymentMethodUpdate(errors: nil, paymentSummaryItems: controller._request.paymentSummaryItems)
    }

    @available(*, deprecated)
    public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didSelectPaymentMethod paymentMethod: PKPaymentMethod,
                                               completion: @escaping @Sendable ([PKPaymentSummaryItem]) -> Void) {
        if let answer = _PendingAnswer.take(PKPaymentRequestPaymentMethodUpdate.self) {
            Task { @MainActor in answer(await self.paymentAuthorizationController(controller, didSelectPaymentMethod: paymentMethod)) }
        } else {
            completion(controller._request.paymentSummaryItems)
        }
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didChangeCouponCode couponCode: String,
                                                          handler completion: @escaping (PKPaymentRequestCouponCodeUpdate) -> Void) {
        Task { @MainActor in completion(await self.paymentAuthorizationController(controller, didChangeCouponCode: couponCode)) }
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                          didChangeCouponCode couponCode: String) async -> PKPaymentRequestCouponCodeUpdate {
        PKPaymentRequestCouponCodeUpdate(errors: nil, paymentSummaryItems: controller._request.paymentSummaryItems,
                                         shippingMethods: controller._request.shippingMethods ?? [])
    }

    @MainActor public func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                                          didRequestMerchantSessionUpdate handler: @escaping (PKPaymentRequestMerchantSessionUpdate) -> Void) {
        Task { @MainActor in handler(await self.paymentAuthorizationControllerDidRequestMerchantSessionUpdate(controller: controller)) }
    }

    @MainActor public func paymentAuthorizationControllerDidRequestMerchantSessionUpdate(controller: PKPaymentAuthorizationController) async
        -> PKPaymentRequestMerchantSessionUpdate {
        PKPaymentRequestMerchantSessionUpdate(status: .failure, merchantSession: nil)
    }

    @available(*, deprecated)
    private func _legacyAuthorize(_ controller: PKPaymentAuthorizationController, _ payment: PKPayment,
                                  _ completion: @escaping @Sendable (PKPaymentAuthorizationStatus) -> Void) {
        paymentAuthorizationController(controller, didAuthorizePayment: payment, completion: completion)
    }

    @available(*, deprecated)
    private func _legacyShippingMethod(_ controller: PKPaymentAuthorizationController, _ method: PKShippingMethod,
                                       _ completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKPaymentSummaryItem]) -> Void) {
        paymentAuthorizationController(controller, didSelectShippingMethod: method, completion: completion)
    }

    @available(*, deprecated)
    private func _legacyShippingContact(_ controller: PKPaymentAuthorizationController, _ contact: PKContact,
                                        _ completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKShippingMethod],
                                                                           [PKPaymentSummaryItem]) -> Void) {
        paymentAuthorizationController(controller, didSelectShippingContact: contact, completion: completion)
    }

    @available(*, deprecated)
    private func _legacyPaymentMethod(_ controller: PKPaymentAuthorizationController, _ method: PKPaymentMethod,
                                      _ completion: @escaping @Sendable ([PKPaymentSummaryItem]) -> Void) {
        paymentAuthorizationController(controller, didSelectPaymentMethod: method, completion: completion)
    }
}

/// The payment sheet without a view controller of its own: `present` shows the provider's sheet over the app, and
/// the delegate hears what happens on it, as with `PKPaymentAuthorizationViewController`. Unlike the view
/// controller's initializer, this one always succeeds; `present` then reports false when the provider can't pay.
open class PKPaymentAuthorizationController: NSObject {
    /// Whether the device can pay at all, as the provider says.
    open class func canMakePayments() -> Bool {
        PaymentProviders._withCurrent { $0.canMakePayments() }
    }

    open class func canMakePayments(usingNetworks supportedNetworks: [PKPaymentNetwork]) -> Bool {
        PaymentProviders._withCurrent { $0.canMakePayments(usingNetworks: supportedNetworks, capabilities: []) }
    }

    open class func canMakePayments(usingNetworks supportedNetworks: [PKPaymentNetwork], capabilities capabilties: PKMerchantCapability) -> Bool {
        PaymentProviders._withCurrent { $0.canMakePayments(usingNetworks: supportedNetworks, capabilities: capabilties) }
    }

    /// Whether the provider can pay money out to a card.
    open class func supportsDisbursements() -> Bool {
        PaymentProviders._withCurrent { $0.supportsDisbursements(usingNetworks: nil, capabilities: []) }
    }

    open class func supportsDisbursements(using supportedNetworks: [PKPaymentNetwork]) -> Bool {
        PaymentProviders._withCurrent { $0.supportsDisbursements(usingNetworks: supportedNetworks, capabilities: []) }
    }

    open class func supportsDisbursements(using supportedNetworks: [PKPaymentNetwork], capabilities capabilties: PKMerchantCapability) -> Bool {
        PaymentProviders._withCurrent { $0.supportsDisbursements(usingNetworks: supportedNetworks, capabilities: capabilties) }
    }

    open weak var delegate: (any PKPaymentAuthorizationControllerDelegate)?

    let _request: PKPaymentRequest
    private let _disbursement: PKDisbursementRequest?
    nonisolated(unsafe) private var _session: PaymentSession?
    /// The controllers whose sheet is up, kept alive until it closes, as iOS keeps them.
    nonisolated(unsafe) private static var _presenting: [PKPaymentAuthorizationController] = []

    public init(paymentRequest request: PKPaymentRequest) {
        _request = request
        _disbursement = nil
        super.init()
    }

    public convenience init(disbursementRequest request: PKDisbursementRequest) {
        self.init(_disbursement: request)
    }

    init(_disbursement request: PKDisbursementRequest) {
        _request = request._paymentRequest
        _disbursement = request
        super.init()
    }

    /// Shows the provider's sheet. `completion` gets whether it's showing: false when the provider can't pay, the
    /// request lacks amounts, currency or country, or a sheet of this controller is already up.
    open func present(completion: (@Sendable (Bool) -> Void)? = nil) {
        nonisolated(unsafe) let me = self
        _onMain { (_: Void) in completion?(me._present()) }(())
    }

    open func present() async -> Bool {
        await withCheckedContinuation { continuation in
            present { continuation.resume(returning: $0) }
        }
    }

    /// Closes the sheet; the delegate hears `paymentAuthorizationControllerDidFinish` once it has, if it hasn't yet.
    open func dismiss(completion: (@Sendable () -> Void)? = nil) {
        nonisolated(unsafe) let me = self
        _onMain { (_: Void) in
            if let session = me._session, !session.isFinished { PaymentProviders.current.dismissPaymentSheet(for: session) }
            completion?()
        }(())
    }

    open func dismiss() async {
        await withCheckedContinuation { continuation in
            dismiss { continuation.resume() }
        }
    }

    @MainActor private func _present() -> Bool {
        if let session = _session, !session.isFinished { return false }
        let provider = PaymentProviders.current
        guard provider.canMakePayments(), !_request.paymentSummaryItems.isEmpty, !_request.currencyCode.isEmpty,
              !_request.countryCode.isEmpty else { return false }
        if _disbursement != nil,
           !provider.supportsDisbursements(usingNetworks: _request.supportedNetworks, capabilities: _request.merchantCapabilities) {
            return false
        }
        let session = PaymentSession(request: _request, disbursementRequest: _disbursement, handlers: _handlers())
        _session = session
        guard provider.presentPaymentSheet(for: _request, session: session) else {
            _session = nil
            return false
        }
        Self._presenting.append(self)
        return true
    }

    @MainActor private func _handlers() -> _PaymentSessionHandlers {
        let request = _request
        return _PaymentSessionHandlers(
            authorize: { [weak self] payment, completion in
                guard let self, let delegate = self.delegate else {
                    completion(PKPaymentAuthorizationResult(status: .failure, errors: nil))
                    return
                }
                delegate.paymentAuthorizationControllerWillAuthorizePayment(self)
                delegate.paymentAuthorizationController(self, didAuthorizePayment: payment, handler: completion)
            },
            shippingMethod: { [weak self] method, completion in
                guard let self, let delegate = self.delegate else {
                    return completion(PKPaymentRequestShippingMethodUpdate(paymentSummaryItems: request.paymentSummaryItems))
                }
                delegate.paymentAuthorizationController(self, didSelectShippingMethod: method) { update in
                    request._apply(update)
                    completion(update)
                }
            },
            shippingContact: { [weak self] contact, completion in
                guard let self, let delegate = self.delegate else {
                    return completion(PKPaymentRequestShippingContactUpdate(errors: nil, paymentSummaryItems: request.paymentSummaryItems,
                                                                            shippingMethods: request.shippingMethods ?? []))
                }
                delegate.paymentAuthorizationController(self, didSelectShippingContact: contact) { update in
                    request._apply(update)
                    completion(update)
                }
            },
            paymentMethod: { [weak self] method, completion in
                guard let self, let delegate = self.delegate else {
                    return completion(PKPaymentRequestPaymentMethodUpdate(errors: nil, paymentSummaryItems: request.paymentSummaryItems))
                }
                delegate.paymentAuthorizationController(self, didSelectPaymentMethod: method) { update in
                    request._apply(update)
                    completion(update)
                }
            },
            couponCode: { [weak self] code, completion in
                request.couponCode = code
                guard let self, let delegate = self.delegate else {
                    return completion(PKPaymentRequestCouponCodeUpdate(errors: nil, paymentSummaryItems: request.paymentSummaryItems,
                                                                       shippingMethods: request.shippingMethods ?? []))
                }
                delegate.paymentAuthorizationController(self, didChangeCouponCode: code) { update in
                    request._apply(update)
                    completion(update)
                }
            },
            finish: { [weak self] in
                guard let self else { return }
                Self._presenting.removeAll { $0 === self }
                self.delegate?.paymentAuthorizationControllerDidFinish(self)
            })
    }
}
