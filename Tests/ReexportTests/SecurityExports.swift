import Security

// This file imports only Security. iOS's Security brings CoreFoundation, not Foundation: the CoreFoundation names
// its calls use come with it here too. It doesn't import Testing (see ReexportTests.swift).

/// Values built with the CoreFoundation names that come with `import Security`.
func coreFoundationThroughSecurity() -> [String] {
    let allocator: CFAllocator? = kCFAllocatorDefault
    let key: CFString = kSecAttrService
    let index: CFIndex = 3
    let status: OSStatus = errSecItemNotFound
    let flag: CFBoolean = kCFBooleanTrue
    let options: CFOptionFlags = kSecRevocationOCSPMethod
    let typeID: CFTypeID = SecCertificateGetTypeID()
    return [
        String(allocator != nil), key, String(index), String(status), String(flag.boolValue),
        String(options), String(typeID != 0),
    ]
}
