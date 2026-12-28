import Foundation
import LocalAuthentication
import Testing

@Suite struct AuthenticationErrorJourneyTests {
    @Test func biometricAndCompanionIdentifiersKeepTheirBitAssignments() {
        let context = LAContext()
        #expect(context.biometryType == LABiometryType.LABiometryNone)
        let values: [(LABiometryType, Int32)] = [
            (.none, kLABiometryTypeNone), (.touchID, kLABiometryTypeTouchID),
            (.faceID, kLABiometryTypeFaceID), (.opticID, kLABiometryTypeOpticID),
        ]
        for (type, flag) in values {
            #expect(LABiometryType(rawValue: Int(flag)) == type)
        }
        #expect([kLACompanionTypeNone, kLACompanionTypeWatch, kLACompanionTypeMac, kLACompanionTypeVision] == [0, 1, 2, 4])
    }

    @Test func authenticationErrorsKeepTheirCodeAcrossNSErrorConversion() {
        let codes = [LAError.authenticationFailed, LAError.userCancel, LAError.userFallback, LAError.systemCancel,
                     LAError.passcodeNotSet, LAError.biometryNotAvailable, LAError.biometryNotEnrolled,
                     LAError.biometryLockout, LAError.appCancel, LAError.invalidContext, LAError.companionNotAvailable]
        for (index, code) in codes.enumerated() {
            let error = LAError(code, userInfo: ["attempt": index])
            let bridged = error as NSError
            #expect(bridged.domain == LAErrorDomain && bridged.code == -index - 1)
            #expect(bridged.userInfo["attempt"] as? Int == index)
            #expect(Set([error, LAError(code)]).count == 1)
        }
        #expect(LAError.touchIDNotAvailable == LAError.biometryNotAvailable)
        #expect(LAError.touchIDNotEnrolled == LAError.biometryNotEnrolled)
        #expect(LAError.touchIDLockout == LAError.biometryLockout)
        #expect(LAError.notInteractive.rawValue == Int(kLAErrorNotInteractive))
    }
}
