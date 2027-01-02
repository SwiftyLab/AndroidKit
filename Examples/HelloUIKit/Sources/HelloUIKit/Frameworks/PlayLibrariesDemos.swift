import UIKit
import DeclaredAgeRange
import DeviceCheck
import PassKit
import StoreKit
import UserNotifications

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var playLibraries: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Google Play libraries",
                          subtitle: "StoreKit, DeviceCheck, DeclaredAgeRange, PassKit, UserNotifications") { PlayLibrariesDemo() },
        ]
    }
}

/// Each framework default that calls a Google library, and what it answered. Build with
/// `make apk PACKAGING=gradle DEPENDENCIES=Android/java-play/dependencies.txt` to have the libraries; without them,
/// each answers as an iPhone without the service would.
private final class PlayLibrariesDemo: Small1DemoScreen, PKPaymentAuthorizationControllerDelegate {
    private let review = PlayReviewProvider()
    private let store = PlayBillingStoreProvider()
    private let push = FirebaseRemotePushProvider()
    private var payment: PKPaymentAuthorizationController?

    override func build() {
        title = "Google Play libraries"
        addLabel("The frameworks' defaults on Google's Play and Firebase libraries, when the app depends on them.",
                 style: .subheadline, color: .secondaryLabel)
        row("Request a review") { done in
            self.review.requestReview(in: self.view.window?.windowScene)
            Task { @MainActor in
                let deadline = Date().addingTimeInterval(10)
                while self.review.completedCount + self.review.failedCount == 0, Date() < deadline {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                done("Review: \(self.review.completedCount) finished, \(self.review.failedCount) failed")
            }
        }
        row("Look up products") { done in
            Task {
                let products = try? await self.store.products(for: ["example_product"])
                let storefront = await self.store.storefront()
                let owned = await self.store.transactions().count
                done("Billing: can pay \(self.store.canMakePayments), \(products?.count ?? -1) products, "
                     + "\(owned) purchases, storefront \(storefront?.countryCode ?? "none")")
            }
        }
        row("Generate a device token") { done in
            DCDevice.current.generateToken { token, error in
                let text = token.map { "Integrity: a \($0.count)-byte token" }
                    ?? "Integrity: \((error as? DCError).map { "DCError \($0.code.rawValue), Play's code \($0.userInfo["PlayIntegrityErrorCode"] ?? "none")" } ?? "\(String(describing: error))")"
                DispatchQueue.main.async { done(text) }
            }
        }
        row("Request the age range") { done in
            Task { @MainActor in
                do {
                    let response = try await AgeRangeService.shared.requestAgeRange(ageGates: 13, 18, in: self)
                    switch response {
                    case .sharing(let range): done("Age Signals: \(range.lowerBound.map(String.init) ?? "?")-\(range.upperBound.map(String.init) ?? "?")")
                    case .declinedSharing: done("Age Signals: declined")
                    @unknown default: done("Age Signals: other answer")
                    }
                } catch {
                    done("Age Signals: \(error)")
                }
            }
        }
        row("Check Google Pay") { done in
            _ = PKPaymentAuthorizationController.canMakePayments(usingNetworks: [.visa, .masterCard])
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))
                done("Google Pay: can pay \(PKPaymentAuthorizationController.canMakePayments()), with a Visa or Mastercard "
                     + "\(PKPaymentAuthorizationController.canMakePayments(usingNetworks: [.visa, .masterCard]))")
            }
        }
        row("Show Google Pay's sheet") { done in
            let request = PKPaymentRequest()
            request.merchantIdentifier = "merchant.example"
            request.countryCode = "US"
            request.currencyCode = "USD"
            request.supportedNetworks = [.visa, .masterCard]
            request.merchantCapabilities = [.threeDSecure]
            request.paymentSummaryItems = [PKPaymentSummaryItem(label: "Example", amount: NSDecimalNumber(string: "1.00"))]
            let controller = PKPaymentAuthorizationController(paymentRequest: request)
            controller.delegate = self
            self.payment = controller
            controller.present { shown in done("Google Pay sheet shown: \(shown)") }
        }
        row("Ask for a driver's license") { done in
            let license = PKIdentityDriversLicenseDescriptor()
            license.addElements([.age(atLeast: 18)], intentToStore: .willNotStore)
            let request = PKIdentityRequest()
            request.descriptor = license
            request.nonce = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
            Task {
                do {
                    let document = try await PKIdentityAuthorizationController().requestDocument(request)
                    done("Credential Manager: a \(document.encryptedData.count)-byte response")
                } catch let error as PKIdentityError {
                    done("Credential Manager: PKIdentityError \(error.code.rawValue)")
                } catch {
                    done("Credential Manager: \(error)")
                }
            }
        }
        row("Register for push") { done in
            self.push.register { result in
                let text = switch result {
                case .success(let token): "FCM: a \(token.count)-byte token"
                case .failure(let error): "FCM: \(error.localizedDescription)"
                }
                DispatchQueue.main.async { done(text) }
            }
        }
    }

    /// A button and the label its answer goes in.
    private func row(_ title: String, _ run: @escaping (@escaping (String) -> Void) -> Void) {
        var result: UILabel?
        addButton(title) {
            result?.text = "…"
            run { result?.text = $0 }
        }
        result = addResult()
    }

    func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController, didAuthorizePayment payment: PKPayment,
                                        handler completion: @escaping (PKPaymentAuthorizationResult) -> Void) {
        completion(PKPaymentAuthorizationResult(status: .success, errors: nil))
    }

    func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) {
        controller.dismiss()
        payment = nil
    }
}
