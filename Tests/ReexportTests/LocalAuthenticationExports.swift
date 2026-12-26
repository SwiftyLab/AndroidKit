import LocalAuthentication

// This file imports only LocalAuthentication. iOS's LocalAuthentication brings Foundation: its names come with it
// here too. It doesn't import Testing (see ReexportTests.swift).

/// Values built with Foundation's names, through `import LocalAuthentication`.
func foundationThroughLocalAuthentication() -> [String] {
    let error = NSError(domain: LAErrorDomain, code: LAError.Code.passcodeNotSet.rawValue)
    let date = Date(timeIntervalSince1970: 0)
    let reuse: TimeInterval = LATouchIDAuthenticationMaximumAllowableReuseDuration
    return [error.domain, String(error.code), String(date.timeIntervalSince1970), String(reuse)]
}
