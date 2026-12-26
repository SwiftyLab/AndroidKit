import Foundation
import Testing
@testable import PassKit

/// Hands back a fixed document, so the controller's flow can be checked.
private final class FixedIdentityProvider: IdentityDocumentProvider, @unchecked Sendable {
    let document = PKIdentityDocument(encryptedData: Data([1, 2, 3]))
    func canRequestDocument(_ descriptor: any PKIdentityDocumentDescriptor) async -> Bool { descriptor is PKIdentityDriversLicenseDescriptor }
    func requestDocument(_ request: PKIdentityRequest) async throws -> PKIdentityDocument {
        try await Task.sleep(for: .milliseconds(100))
        return document
    }
    func cancelRequest() {}
}

@Suite(.serialized) struct PassKitIdentityTests {
    @Test func elementsDescriptorsAndIntents() {
        #expect(PKIdentityElement.givenName == PKIdentityElement.givenName)
        #expect(PKIdentityElement.age(atLeast: 21) == PKIdentityElement.age(atLeast: 21))
        #expect(PKIdentityElement.age(atLeast: 21) != PKIdentityElement.age(atLeast: 18))
        let license = PKIdentityDriversLicenseDescriptor()
        license.addElements([.givenName, .familyName], intentToStore: .willNotStore)
        license.addElements([.portrait], intentToStore: .mayStore(days: 30))
        #expect(license.elements.count == 3)
        #expect(license.intentToStore(element: .portrait) == .mayStore(days: 30))
        #expect(license.intentToStore(element: .givenName) == .willNotStore)
        #expect(license.intentToStore(element: .address) == nil)
        let any = PKIdentityAnyOfDescriptor(descriptors: [license, PKIdentityPhotoIDDescriptor()])
        #expect(any.descriptors.count == 2)
        #expect(PKIdentityError(.cancelled).code == .cancelled)
        #expect(PKIdentityError.cancelled ~= (PKIdentityError(.cancelled) as any Error))
        #expect(PKIdentityError.errorDomain == PKIdentityErrorDomain)
    }

    @Test func withoutAProviderNothingCanBeRequested() async throws {
        let controller = PKIdentityAuthorizationController()
        let license = PKIdentityDriversLicenseDescriptor()
        license.addElements([.age(atLeast: 18)], intentToStore: .willNotStore)
        #expect(await controller.canRequestDocument(license) == false)
        let empty = PKIdentityRequest()
        await #expect(throws: PKIdentityError(.noElementsRequested)) { try await controller.requestDocument(empty) }
        let request = PKIdentityRequest()
        request.descriptor = license
        request.nonce = Data([9])
        await #expect(throws: PKIdentityError(.notSupported)) { try await controller.requestDocument(request) }
    }

    @Test func aProviderAnswersRequestsOneAtATime() async throws {
        let provider = FixedIdentityProvider()
        let saved = IdentityDocumentProviders.current
        IdentityDocumentProviders.current = provider
        defer { IdentityDocumentProviders.current = saved }
        let controller = PKIdentityAuthorizationController()
        let license = PKIdentityDriversLicenseDescriptor()
        license.addElements([.givenName], intentToStore: .willNotStore)
        #expect(await controller.canRequestDocument(license))
        #expect(await controller.canRequestDocument(PKIdentityPhotoIDDescriptor()) == false)
        let request = PKIdentityRequest()
        request.descriptor = license
        async let first = controller.requestDocument(request)
        try await Task.sleep(for: .milliseconds(20))
        await #expect(throws: PKIdentityError(.requestAlreadyInProgress)) { try await controller.requestDocument(request) }
        #expect(try await first === provider.document)
        #expect(try await controller.requestDocument(request).encryptedData == Data([1, 2, 3]))
    }

    @Test func paymentSetupWithoutSettingsIsHandled() {
        // Without a platform there are no settings to open; the call returns without trapping.
        PKPassLibrary().openPaymentSetup()
    }
}
