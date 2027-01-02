import AdSupport
import DeclaredAgeRange
import DeviceCheck
import Foundation
import SwiftUI
import Testing
@testable import UIKit

// Keep each provider swap in the serialized suite that owns that service.
extension DeviceCheckTests {
    @Test func appAttestCallbacksReturnTheInstalledProvidersResults() async throws {
        let original = DCAppAttestService.provider
        defer { DCAppAttestService.provider = original }
        DCAppAttestService.provider = FakeAttest()
        let service = DCAppAttestService.shared
        let hash = Data([8, 9])
        let keyResult: (String?, (any Error)?) = await withCheckedContinuation { done in
            service.generateKey { key, error in done.resume(returning: (key, error)) }
        }
        let key = try #require(keyResult.0)
        #expect(key == "key-1" && keyResult.1 == nil)
        let attestation: (Data?, (any Error)?) = await withCheckedContinuation { done in
            service.attestKey(key, clientDataHash: hash) { data, error in done.resume(returning: (data, error)) }
        }
        #expect(attestation.0 == Data(key.utf8) + hash && attestation.1 == nil)
        let assertion: (Data?, (any Error)?) = await withCheckedContinuation { done in
            service.generateAssertion(key, clientDataHash: hash) { data, error in done.resume(returning: (data, error)) }
        }
        #expect(assertion.0 == nil && (assertion.1 as? DCError)?.code == .invalidKey)

        DCAppAttestService.provider = UnsupportedDeviceCheckProvider()
        do {
            _ = try await service.attestKey(key, clientDataHash: hash)
            Issue.record("Unsupported provider returned an attestation")
        } catch DCError.featureUnsupported {}
        do {
            _ = try await service.generateAssertion(key, clientDataHash: hash)
            Issue.record("Unsupported provider returned an assertion")
        } catch DCError.featureUnsupported {}
    }

    @Test func deviceErrorsKeepTheirDetailsAcrossFoundationBridges() throws {
        let native = DCError(.invalidInput, userInfo: ["field": "key"])
        let source = native._bridgeToObjectiveC()
        #expect(DCError.errorDomain == source.domain && native.errorCode == DCError.invalidInput.rawValue)
        #expect(native.errorUserInfo["field"] as? String == "key")
        var forced: DCError?
        DCError._forceBridgeFromObjectiveC(source, result: &forced)
        let bridged = try #require(forced)
        let roundTrip = DCError._unconditionallyBridgeFromObjectiveC(source)
        #expect(bridged.userInfo["field"] as? String == "key")
        #expect(bridged == native && Set([native, bridged, roundTrip]).count == 1)
        let failure: any Error = source
        switch failure {
        case DCError.invalidInput: break
        default: Issue.record("The input error lost its code")
        }
        let future = NSError(domain: DCErrorDomain, code: 999)
        let unknown = DCError._unconditionallyBridgeFromObjectiveC(future)
        #expect(unknown.code == DCError.unknownSystemFailure && unknown.errorCode == 999)
        #expect(DCError._unconditionallyBridgeFromObjectiveC(nil).code == .unknownSystemFailure)
        let unrelated = NSError(domain: "example.invalid", code: DCError.invalidInput.rawValue)
        #expect(DCError._unconditionallyBridgeFromObjectiveC(unrelated).code == .unknownSystemFailure)
    }
}

extension TrackingTests {
    @Test func legacyTrackingFlagFollowsIdentifierChanges() {
        let original = ASIdentifierManager.provider
        defer { ASIdentifierManager.provider = original }
        let manager = ASIdentifierManager.shared()
        ASIdentifierManager.provider = FixedAdvertisingIdentifier()
        #expect(manager.isAdvertisingTrackingEnabled)
        ASIdentifierManager.provider = ZeroAdvertisingIdentifierProvider()
        #expect(!manager.isAdvertisingTrackingEnabled)
    }
}

extension AgeRangeFeatureTests {
    @Test func environmentUsesThePresentedControllerAndItsSceneForAcknowledgment() async throws {
        @MainActor final class Recorder: AgeRangeProvider {
            weak var presenter: UIViewController?
            weak var scene: UIWindowScene?
            var updates: [String] = []

            func requestAgeRange(ageGates: [Int], in viewController: UIViewController) async throws -> AgeRangeService.Response {
                presenter = viewController
                return .declinedSharing
            }

            func showSignificantUpdateAcknowledgment(in windowScene: UIWindowScene, updateDescription: String) async throws {
                scene = windowScene
                updates.append(updateDescription)
            }
        }

        let previous = UIApplication._shared
        let original = AgeRangeService.provider
        let application = UIApplication()
        UIApplication._shared = application
        defer {
            AgeRangeService.provider = original
            UIApplication._shared = previous
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: .windowApplication)
        let session = UISceneSession(role: .windowApplication, configuration: configuration)
        let scene = UIWindowScene(session: session, connectionOptions: UIScene.ConnectionOptions())
        application._scenes = [scene]
        let window = UIWindow(windowScene: scene)
        let root = UIViewController(), modal = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        let recorder = Recorder()
        AgeRangeService.provider = recorder
        let actions = EnvironmentValues()
        _ = try await actions.requestAgeRange(ageGates: 13)
        #expect(recorder.presenter === root)

        scene.activationState = .foregroundActive
        window.makeKey()
        root.present(modal, animated: false)
        _ = try await actions.requestAgeRange(ageGates: 13, 16)
        #expect(recorder.presenter === modal)
        try await actions.showSignificantUpdateAcknowledgment(updateDescription: "Group invitations")
        #expect(recorder.scene === scene && recorder.updates == ["Group invitations"])
        modal.dismiss(animated: false)
        AgeRangeService.provider = MinimalAgeRange()
        await #expect(throws: AgeRangeService.Error.notAvailable) {
            try await AgeRangeService.shared.showSignificantUpdateAcknowledgment(in: scene, updateDescription: "Comments")
        }
    }
}
