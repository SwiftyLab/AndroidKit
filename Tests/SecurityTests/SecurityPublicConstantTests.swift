import Security
import Testing

/// Pin the raw numbers a client sees, including aliases and gaps between successive identifiers.
@Suite struct SecurityPublicConstantTests {
    @Test func platformFlags() {
        let values0: [(Int32, Int32)] = [
            (SEC_OS_OSX, 0), (SECURITY_TYPE_UNIFICATION, 1), (SEC_OS_IPHONE, 1),
        ]
        for (actual, expected) in values0 { #expect(actual == expected) }
    }

    @Test func securityResultCodes() {
        let codes67904: [OSStatus] = [
            errSecMissingQualifiedCertStatement, errSecCertificateDuplicateExtension, errSecCertificateIsCA,
            errSecCertificateValidityPeriodTooLong, errSecCertificateNameNotAllowed,
            errSecCertificatePolicyNotAllowed, errSecTimestampRevocationNotification,
            errSecTimestampRevocationWarning, errSecTimestampWaiting, errSecTimestampRejection,
            errSecSigningTimeMissing, errSecTimestampSystemFailure, errSecTimestampAddInfoNotAvailable,
            errSecTimestampUnacceptedExtension, errSecTimestampUnacceptedPolicy, errSecTimestampTimeNotAvailable,
            errSecTimestampBadDataFormat, errSecTimestampBadRequest, errSecTimestampBadAlg,
            errSecTimestampServiceNotAvailable, errSecTimestampNotTrusted, errSecTimestampInvalid,
            errSecTimestampMissing, errSecExtendedKeyUsageNotCritical, errSecMissingRequiredExtension,
            errSecInvalidModifyMode, errSecInvalidNewOwner, errSecInvalidIndexInfo, errSecInvalidAccessRequest,
            errSecInvalidDBLocation, errSecUnsupportedOperator, errSecUnsupportedNumSelectionPreds,
            errSecUnsupportedQueryLimits, errSecMissingValue, errSecDatastoreIsOpen, errSecDatabaseLocked,
            errSecInvalidParsingModule, errSecIncompatibleFieldFormat, errSecFieldSpecifiedMultiple,
            errSecUnsupportedNumRecordTypes, errSecUnsupportedNumIndexes, errSecUnsupportedNumAttributes,
            errSecUnsupportedLocality, errSecUnsupportedIndexInfo, errSecUnsupportedFieldFormat, errSecNoFieldValues,
            errSecInvalidCRLIndex, errSecInvalidBundleInfo, errSecRequestDescriptor, errSecInvalidRequestor,
            errSecInvalidValidityPeriod, errSecInvalidEncoding, errSecInvalidTupleCredendtials,
        ]
        #expect(codes67904 == Array(-67904 ... -67852))
        let codes67852: [OSStatus] = [
            errSecInvalidTupleCredentials, errSecInvalidBaseACLs, errSecInvalidTupleGroup, errSecUnsupportedService,
            errSecUnsupportedAddressType, errSecRequestRejected, errSecRequestLost, errSecRejectedForm,
            errSecNoDefaultAuthority, errSecNotTrusted, errSecMultipleValuesUnsupported, errSecInvalidTuple,
            errSecInvalidStopOnPolicy, errSecInvalidResponseVector, errSecInvalidRequestInputs, errSecInvalidReason,
            errSecInvalidTimeString, errSecInvalidPolicyIdentifiers, errSecInvalidIndex, errSecInvalidIdentifier,
            errSecInvalidID, errSecInvalidFormType, errSecInvalidCRL, errSecInvalidCRLType, errSecInvalidCRLEncoding,
            errSecInvaldCRLAuthority,
        ]
        #expect(codes67852 == Array(-67852 ... -67827))
        let codes67827: [OSStatus] = [
            errSecInvalidCRLAuthority, errSecInvalidCertAuthority, errSecVerifyActionFailed, errSecInvalidAuthority,
            errSecInvalidAction, errSecInsufficientCredentials, errSecCertificateSuspended, errSecCertificateRevoked,
            errSecCertificateNotValidYet, errSecCertificateExpired, errSecCertificateCannotOperate,
            errSecInvalidCRLGroup, errSecInvalidDigestAlgorithm, errSecAlreadyLoggedIn, errSecInvalidLoginName,
            errSecDeviceVerifyFailed, errSecPublicKeyInconsistent, errSecBlockSizeMismatch, errSecQuerySizeUnknown,
            errSecVerifyFailed, errSecStagedOperationNotStarted, errSecStagedOperationInProgress,
            errSecMissingAttributeWrappedKeyFormat, errSecInvalidAttributeWrappedKeyFormat,
            errSecMissingAttributeSymmetricKeyFormat, errSecInvalidAttributeSymmetricKeyFormat,
            errSecMissingAttributePrivateKeyFormat, errSecInvalidAttributePrivateKeyFormat,
            errSecMissingAttributePublicKeyFormat, errSecInvalidAttributePublicKeyFormat,
            errSecMissingAttributeAccessCredentials, errSecInvalidAttributeAccessCredentials,
            errSecMissingAttributeDLDBHandle, errSecInvalidAttributeDLDBHandle, errSecMissingAttributeIterationCount,
            errSecInvalidAttributeIterationCount, errSecMissingAttributeSubprime, errSecInvalidAttributeSubprime,
            errSecMissingAttributeBase, errSecInvalidAttributeBase, errSecMissingAttributePrime,
            errSecInvalidAttributePrime, errSecMissingAttributeVersion, errSecInvalidAttributeVersion,
            errSecMissingAttributeEndDate, errSecInvalidAttributeEndDate, errSecMissingAttributeStartDate,
            errSecInvalidAttributeStartDate, errSecMissingAttributeEffectiveBits, errSecInvalidAttributeEffectiveBits,
            errSecMissingAttributeMode, errSecInvalidAttributeMode, errSecMissingAttributeKeyType,
            errSecInvalidAttributeKeyType, errSecMissingAttributeLabel, errSecInvalidAttributeLabel,
            errSecMissingAlgorithmParms, errSecInvalidAlgorithmParms, errSecMissingAttributeRounds,
            errSecInvalidAttributeRounds, errSecMissingAttributeOutputSize, errSecInvalidAttributeOutputSize,
            errSecMissingAttributeBlockSize, errSecInvalidAttributeBlockSize, errSecMissingAttributeKeyLength,
            errSecInvalidAttributeKeyLength, errSecMissingAttributePassphrase, errSecInvalidAttributePassphrase,
            errSecMissingAttributeSeed, errSecInvalidAttributeSeed, errSecMissingAttributeRandom,
            errSecInvalidAttributeRandom, errSecMissingAttributePadding, errSecInvalidAttributePadding,
            errSecMissingAttributeSalt, errSecInvalidAttributeSalt, errSecMissingAttributeInitVector,
            errSecInvalidAttributeInitVector, errSecMissingAttributeKey, errSecInvalidAttributeKey,
            errSecInvalidAlgorithm, errSecInvalidContext, errSecInvalidOutputVector, errSecInvalidInputVector,
            errSecUnsupportedVectorOfBuffers, errSecInvalidKeyFormat, errSecUnsupportedKeyLabel,
            errSecInvalidKeyLabel, errSecUnsupportedKeyAttributeMask, errSecInvalidKeyAttributeMask,
            errSecUnsupportedKeyUsageMask, errSecInvalidKeyUsageMask, errSecUnsupportedKeySize,
            errSecUnsupportedKeyFormat, errSecKeyHeaderInconsistent, errSecKeyBlobTypeIncorrect,
            errSecKeyUsageIncorrect, errSecAlgorithmMismatch, errSecNotLoggedIn, errSecAttachHandleBusy,
            errSecDeviceError, errSecPrivilegeNotSupported, errSecOutputLengthError, errSecInputLengthError,
            errSecEventNotificationCallbackNotFound, errSecModuleManagerNotFound, errSecModuleManagerInitializeFailed,
            errSecAttributeNotInContext, errSecInvalidSubServiceID, errSecModuleNotLoaded, errSecInvalidServiceMask,
            errSecInvalidAddinFunctionTable, errSecLibraryReferenceNotFound, errSecAddinUnloadFailed,
            errSecInvalidKeyHierarchy, errSecInvalidKeyRef, errSecAddinLoadFailed, errSecEMMUnloadFailed,
            errSecEMMLoadFailed, errSecInvalidPVC, errSecPVCAlreadyConfigured, errSecInvalidScope,
            errSecPrivilegeNotGranted, errSecIncompatibleVersion, errSecInvalidSampleValue, errSecInvalidACL,
            errSecInvalidRecord, errSecInvalidAccessCredentials, errSecACLChangeFailed, errSecACLAddFailed,
            errSecACLReplaceFailed, errSecACLDeleteFailed, errSecCallbackFailed, errSecInvalidValue,
            errSecInvalidQuery, errSecTagNotFound, errSecInvalidCertificateGroup, errSecInvalidCertificateRef,
            errSecInvalidName, errSecInvalidSignature, errSecUnknownTag, errSecVerificationFailure,
            errSecInvalidNumberOfFields, errSecCRLAlreadySigned, errSecInvalidNetworkAddress,
            errSecInvalidPassthroughID, errSecInvalidDBList, errSecInvalidHandle, errSecInvalidGUID,
            errSecModuleManifestVerifyFailed, errSecFunctionFailed, errSecSelfCheckFailed, errSecInvalidPointer,
            errSecMDSError, errSecInvalidData, errSecMemoryError, errSecInternalError, errSecFunctionIntegrityFail,
            errSecPVCReferentNotFound, errSecInvalidHandleUsage, errSecNotInitialized,
            errSecMobileMeFailedConsistencyCheck, errSecMobileMeCSRVerifyFailure, errSecMobileMeNoRequestPending,
            errSecMobileMeRequestAlreadyPending, errSecMobileMeServerServiceErr, errSecMobileMeServerAlreadyExists,
            errSecMobileMeServerNotAvailable, errSecMobileMeServerError, errSecMobileMeRequestRedirected,
            errSecMobileMeRequestQueued, errSecUnknownQualifiedCertStatement, errSecInvalidSubjectName,
            errSecTrustSettingDeny, errSecResourceSignBadExtKeyUsage, errSecResourceSignBadCertChainLength,
            errSecCodeSigningDevelopment, errSecCodeSigningNoExtendedKeyUsage,
            errSecCodeSigningBadPathLengthConstraint, errSecCodeSigningNoBasicConstraints,
            errSecCodeSigningBadCertChainLength, errSecOCSPResponseNonceMismatch, errSecOCSPResponderUnauthorized,
            errSecOCSPResponderSignatureRequired, errSecOCSPResponderTryLater, errSecOCSPResponderInternalError,
            errSecOCSPResponderMalformedReq, errSecOCSPNoSigner, errSecOCSPSignatureError, errSecRecordModified,
            errSecOCSPNotTrustedToAnchor, errSecNetworkFailure, errSecIncompleteCertRevocationCheck, errSecEndOfData,
            errSecOCSPStatusUnrecognized, errSecOCSPUnavailable, errSecOCSPBadRequest, errSecOCSPBadResponse,
            errSecSSLBadExtendedKeyUsage, errSecSMIMESubjAltNameNotCritical, errSecSMIMENoEmailAddress,
            errSecSMIMEKeyUsageNotCritical, errSecSMIMEBadKeyUsage, errSecSMIMEBadExtendedKeyUsage,
            errSecSMIMEEmailAddressesNotFound, errSecIDPFailure, errSecCRLPolicyFailed, errSecCRLNotTrusted,
            errSecUnknownCRLExtension, errSecUnknownCertExtension, errSecCRLBadURI, errSecCRLServerDown,
            errSecCRLNotFound, errSecCRLNotValidYet, errSecCRLExpired, errSecInvalidRoot,
            errSecPathLengthConstraintExceeded, errSecInvalidIDLinkage, errSecInvalidExtendedKeyUsage,
            errSecInvalidKeyUsageForPolicy, errSecInvalidSubjectKeyID, errSecInvalidAuthorityKeyID,
            errSecNoBasicConstraintsCA, errSecNoBasicConstraints, errSecUnknownCriticalExtensionFlag,
            errSecHostNameMismatch, errSecIncompatibleKeyBlob, errSecIncompatibleDatabaseBlob, errSecInvalidKeyBlob,
            errSecInvalidDatabaseBlob, errSecFileTooBig, errSecQuotaExceeded, errSecAppleSSLv2Rollback,
            errSecConversionError, errSecAppleInvalidKeyEndDate, errSecAppleInvalidKeyStartDate,
            errSecAppleSignatureMismatch, errSecApplePublicKeyIncomplete, errSecAppleAddAppACLSubject,
            errSecDeviceFailed, errSecDeviceReset, errSecInsufficientClientID, errSecServiceNotAvailable,
        ]
        #expect(codes67827 == Array(-67827 ... -67585))
        let codes25320: [OSStatus] = [
            errSecInDarkWake, errSecInvalidPrefsDomain, errSecCreateChainFailed, errSecDataNotModifiable,
            errSecDataNotAvailable, errSecInteractionRequired, errSecNoPolicyModule, errSecNoCertificateModule,
            errSecNoStorageModule, errSecKeySizeNotAllowed, errSecWrongSecVersion,
        ]
        #expect(codes25320 == Array(-25320 ... -25310))
        let codes25264: [OSStatus] = [
            errSecPkcs12VerifyFailure, errSecNoTrustSettings, errSecInvalidTrustSettings, errSecInvalidPasswordRef,
            errSecPassphraseRequired, errSecMultiplePrivKeys, errSecKeyIsSensitive, errSecUnknownFormat,
            errSecUnsupportedFormat,
        ]
        #expect(codes25264 == Array(-25264 ... -25256))
        let codes9886: [OSStatus] = [
            errSSLATSCertificateTrustViolation, errSSLATSCertificateHashAlgorithmViolation,
            errSSLATSLeafCertificateHashAlgorithmViolation, errSSLATSMinimumKeySizeViolation,
            errSSLATSCiphersuiteViolation, errSSLATSMinimumVersionViolation, errSSLATSViolation,
        ]
        #expect(codes9886 == Array(-9886 ... -9880))
        let codes9865: [OSStatus] = [
            errSSLUnrecognizedName, errSSLUnknownPSKIdentity, errSSLCertificateRequired,
            errSSLBadCertificateStatusResponse, errSSLMissingExtension, errSSLInappropriateFallback,
            errSSLDecodeError, errSSLHandshakeFail, errSSLDecompressFail, errSSLUnexpectedMessage,
            errSSLUnsupportedExtension, errSSLConfigurationFailed, errSSLNetworkTimeout, errSSLTransportReset,
            errSSLClientHelloReceived, errSSLWeakPeerEphemeralDHKey, errSSLUnexpectedRecord, errSSLBadConfiguration,
            errSSLRecordOverflow, errSSLBadRecordMac, errSSLDecryptionFail, errSSLConnectionRefused,
            errSSLHostNameMismatch, errSSLClientCertRequested, errSSLPeerAuthCompleted, errSSLPeerNoRenegotiation,
            errSSLPeerUserCancelled, errSSLPeerInternalError, errSSLPeerInsufficientSecurity,
            errSSLPeerProtocolVersion, errSSLPeerExportRestriction, errSSLPeerDecryptError, errSSLPeerDecodeError,
            errSSLPeerAccessDenied, errSSLPeerUnknownCA, errSSLIllegalParam, errSSLPeerCertUnknown,
            errSSLPeerCertExpired, errSSLPeerCertRevoked, errSSLPeerUnsupportedCert, errSSLPeerBadCert,
            errSSLPeerHandshakeFail, errSSLPeerDecompressFail, errSSLPeerRecordOverflow, errSSLPeerDecryptionFail,
            errSSLPeerBadRecordMac, errSSLPeerUnexpectedMsg, errSSLBadCipherSuite, errSSLBufferOverflow,
            errSSLClosedNoNotify, errSSLCertNotYetValid, errSSLCertExpired, errSSLNoRootCert, errSSLUnknownRootCert,
            errSSLModuleAttach, errSSLInternal, errSSLCrypto, errSSLBadCert, errSSLXCertChainInvalid,
            errSSLClosedAbort, errSSLClosedGraceful, errSSLSessionNotFound, errSSLWouldBlock, errSSLFatalAlert,
            errSSLNegotiation, errSSLProtocol,
        ]
        #expect(codes9865 == Array(-9865 ... -9800))
        let values0: [(OSStatus, OSStatus)] = [
            (errSecRestrictedAPI, -34020), (errSecNotSigner, -26267), (errSecInvalidCallback, -25298),
            (errSecDuplicateCallback, -25297), (errSecDuplicateKeychain, -25296), (errSecTrustNotAvailable, -25245),
            (errSecNoAccessForItem, -25243), (errSecInvalidTrustSetting, -25242), (errSecPolicyNotFound, -25241),
            (errSecACLNotSimple, -25240), (errSSLEarlyDataRejected, -9890), (errSecDskFull, -34),
        ]
        for (actual, expected) in values0 { #expect(actual == expected) }
    }
}
