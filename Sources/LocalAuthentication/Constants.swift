// The C constants of LocalAuthentication, with iOS's values.

public var kLAAccessControlOperationCreateItem: Int32 { 0 }
public var kLAAccessControlOperationCreateKey: Int32 { 2 }
public var kLAAccessControlOperationUseItem: Int32 { 1 }
public var kLAAccessControlOperationUseKeyDecrypt: Int32 { 4 }
public var kLAAccessControlOperationUseKeyKeyExchange: Int32 { 5 }
public var kLAAccessControlOperationUseKeySign: Int32 { 3 }
public var kLABiometryTypeFaceID: Int32 { 1 << 1 }
public var kLABiometryTypeNone: Int32 { 0 }
public var kLABiometryTypeOpticID: Int32 { 1 << 2 }
public var kLABiometryTypeTouchID: Int32 { 1 << 0 }
public var kLACompanionTypeMac: Int32 { 1 << 1 }
public var kLACompanionTypeNone: Int32 { 0 }
public var kLACompanionTypeVision: Int32 { 1 << 2 }
public var kLACompanionTypeWatch: Int32 { 1 << 0 }
public var kLACredentialSmartCardPIN: Int32 { -3 }
public var kLACredentialTypeApplicationPassword: Int32 { 0 }
public var kLAErrorAppCancel: Int32 { -9 }
public var kLAErrorAuthenticationFailed: Int32 { -1 }
public var kLAErrorBiometryDisconnected: Int32 { -13 }
public var kLAErrorBiometryLockout: Int32 { -8 }
public var kLAErrorBiometryNotAvailable: Int32 { -6 }
public var kLAErrorBiometryNotEnrolled: Int32 { -7 }
public var kLAErrorBiometryNotPaired: Int32 { -12 }
public var kLAErrorCompanionNotAvailable: Int32 { -11 }
public var kLAErrorDomain: String { "com.apple.LocalAuthentication" }
public var kLAErrorInvalidContext: Int32 { -10 }
public var kLAErrorInvalidDimensions: Int32 { -14 }
public var kLAErrorNotInteractive: Int32 { -1004 }
public var kLAErrorPasscodeNotSet: Int32 { -5 }
public var kLAErrorSystemCancel: Int32 { -4 }
public var kLAErrorTouchIDLockout: Int32 { -8 }
public var kLAErrorTouchIDNotAvailable: Int32 { -6 }
public var kLAErrorTouchIDNotEnrolled: Int32 { -7 }
public var kLAErrorUserCancel: Int32 { -2 }
public var kLAErrorUserFallback: Int32 { -3 }
public var kLAErrorWatchNotAvailable: Int32 { -11 }
public var kLAPolicyDeviceOwnerAuthentication: Int32 { 2 }
public var kLAPolicyDeviceOwnerAuthenticationWithBiometrics: Int32 { 1 }
public var kLAPolicyDeviceOwnerAuthenticationWithBiometricsOrCompanion: Int32 { 4 }
public var kLAPolicyDeviceOwnerAuthenticationWithBiometricsOrWatch: Int32 { 4 }
public var kLAPolicyDeviceOwnerAuthenticationWithCompanion: Int32 { 3 }
public var kLAPolicyDeviceOwnerAuthenticationWithWatch: Int32 { 3 }
public var kLAPolicyDeviceOwnerAuthenticationWithWristDetection: Int32 { 5 }
