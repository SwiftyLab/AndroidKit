import Foundation
@testable import PassKit
import Testing
import UIKit
import UIKitPlatform

private struct PassArchiveScope: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        guard testCase != nil else { return try await function() }
        try await _SharedStateLock.run(function)
    }
}

private extension Trait where Self == PassArchiveScope {
    static var sharedState: Self { Self() }
}

@MainActor @Suite(.sharedState) struct PassArchiveJourneyTests {
    @available(*, deprecated)
    @Test func ticketArchivePreservesBoardingTimesWithoutProvisioningAPaymentCard() throws {
        let ticket = makePass(boardingPassJSON)
        let pass = try PKPass(data: ticket)
        let duplicate = PKPass(_copying: pass)
        #expect(duplicate !== pass && duplicate.serialNumber == pass.serialNumber)
        #expect(duplicate.passTypeIdentifier == pass.passTypeIdentifier && duplicate._archive == ticket)
        let archive = makeZip([("flight.pkpass", ticket)])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pkpasses")
        try archive.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let date = try #require(pass.relevantDates.first)
        #expect(date.interval?.start == pass.relevantDate)
        #expect(pass.paymentPass == nil && pass.secureElementPass == nil && pass.icon.size == .zero)
        #expect(pass.deviceName == UIDevice.current.name || pass.deviceName.isEmpty)
        let decoded = try #require(PKPass._passes(inArchive: archive)?.first)
        #expect(Set([pass, decoded]).count == 1)
        let supported = PKAddPassesViewController.canAddPasses()
        let previews = [PKAddPassesViewController(passesArchiveAt: url),
                        PKAddPassesViewController(passesArchiveAtFileURL: url),
                        PKAddPassesViewController(passesArchiveData: archive)]
        for preview in previews {
            #expect((preview != nil) == supported)
            if let preview { #expect(preview._passes == [pass]) }
        }
        let card = try PKPaymentPass(data: ticket)
        #expect(card.passType == .payment && card.paymentPass === card && card.secureElementPass === card)
        #expect(card.activationState == .activated && card.passActivationState == .activated)
        #expect(card.deviceAccountIdentifier.isEmpty && card.deviceAccountNumberSuffix.isEmpty)
        #expect(card.primaryAccountIdentifier.isEmpty && card.primaryAccountNumberSuffix.isEmpty)
        #expect(card.devicePassIdentifier == nil && card.pairedTerminalIdentifier == nil && !card.isProvisioningAvailable)
    }

    @Test func malformedArchivesDoNotReachTheWallet() async throws {
        let archive = makeZip([("invalid.pkpass", Data([1, 2, 3]))])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pkpasses")
        try archive.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(PKAddPassesViewController(passesArchiveData: archive) == nil)
        let library = PKPassLibrary()
        #expect(await library.addPasses(fromArchiveAt: url) == .didCancelAddPasses)
        #expect(await library.addPasses(fromArchiveData: archive) == .didCancelAddPasses)
        let background = await library.requestAuthorization(for: .backgroundAddPasses)
        #expect(background == .restricted)
        let callback = await withCheckedContinuation { done in
            library.requestAuthorization(for: .backgroundAddPasses) { answer in done.resume(returning: answer) }
        }
        #expect(callback == background)
        let name = PKPassLibraryNotificationName(rawValue: "PKPassLibraryDidChangeNotification")
        let key = PKPassLibraryNotificationKey(rawValue: "PKPassLibraryAddedPassesUserInfoKey")
        #expect(name == .PKPassLibraryDidChange && key == .addedPassesUserInfoKey)
    }

    @Test func unlimitedRetentionIsIndependentFromAgeVerification() throws {
        let unrestricted = PKIdentityIntentToStore.mayStore
        let copy = try #require(unrestricted.copy(with: nil) as? PKIdentityIntentToStore)
        #expect(Set([copy, unrestricted, .willNotStore, .mayStore(days: 1)]).count == 3)
        let descriptor = PKIdentityDriversLicenseDescriptor()
        descriptor.addElements([.givenName], intentToStore: copy)
        descriptor.addElements([.age(atLeast: 21)], intentToStore: .willNotStore)
        #expect(descriptor.intentToStore(element: .givenName) == unrestricted)
        #expect(descriptor.intentToStore(element: .age(atLeast: 21)) == .willNotStore)
    }
}
