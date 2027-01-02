import LocalAuthentication
import Testing

/// Pin the raw numbers a client sees, including aliases and gaps between successive identifiers.
@Suite struct LocalAuthenticationPublicConstantTests {
    @Test func authenticationOperations() {
        let aliases0: [Int32] = [
            kLAAccessControlOperationCreateItem, kLABiometryTypeNone, kLACompanionTypeNone,
            kLACredentialTypeApplicationPassword,
        ]
        #expect(aliases0.allSatisfy { $0 == 0 })
        let values0: [(Int32, Int32)] = [
            (kLAErrorNotInteractive, -1004), (kLAErrorInvalidDimensions, -14), (kLAErrorBiometryDisconnected, -13),
            (kLAErrorBiometryNotPaired, -12), (kLAErrorCompanionNotAvailable, -11), (kLAErrorWatchNotAvailable, -11),
            (kLAErrorInvalidContext, -10), (kLAErrorAppCancel, -9), (kLAErrorBiometryLockout, -8),
            (kLAErrorTouchIDLockout, -8), (kLAErrorBiometryNotEnrolled, -7), (kLAErrorTouchIDNotEnrolled, -7),
            (kLAErrorBiometryNotAvailable, -6), (kLAErrorTouchIDNotAvailable, -6), (kLAErrorPasscodeNotSet, -5),
            (kLAErrorSystemCancel, -4), (kLACredentialSmartCardPIN, -3), (kLAErrorUserFallback, -3),
            (kLAErrorUserCancel, -2), (kLAErrorAuthenticationFailed, -1), (kLAAccessControlOperationUseItem, 1),
            (kLAPolicyDeviceOwnerAuthenticationWithBiometrics, 1), (kLAAccessControlOperationCreateKey, 2),
            (kLAPolicyDeviceOwnerAuthentication, 2),
        ]
        for (actual, expected) in values0 { #expect(actual == expected) }
        let values24: [(Int32, Int32)] = [
            (kLAAccessControlOperationUseKeySign, 3), (kLAPolicyDeviceOwnerAuthenticationWithCompanion, 3),
            (kLAPolicyDeviceOwnerAuthenticationWithWatch, 3), (kLAAccessControlOperationUseKeyDecrypt, 4),
            (kLAPolicyDeviceOwnerAuthenticationWithBiometricsOrCompanion, 4),
            (kLAPolicyDeviceOwnerAuthenticationWithBiometricsOrWatch, 4),
            (kLAAccessControlOperationUseKeyKeyExchange, 5),
            (kLAPolicyDeviceOwnerAuthenticationWithWristDetection, 5),
        ]
        for (actual, expected) in values24 { #expect(actual == expected) }
    }
}
