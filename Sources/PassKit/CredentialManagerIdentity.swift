import Foundation
import UIKitPlatform

/// Identity documents from Android's Credential Manager, through AndroidKit's Credentials bridge. It's the default
/// when the app's Gradle dependencies have `androidx.credentials:credentials` (with
/// `androidx.credentials:credentials-play-services-auth`).
///
/// A request becomes an unsigned OpenID4VP request for the Digital Credentials API, asking for ISO mdoc documents: a
/// driver's license is an mDL (ISO 18013-5), a photo ID an ISO 23220 photo ID, and a national ID card an EU
/// personal ID. The system's picker lets the user choose a wallet app's document and the elements to share. The
/// document's `encryptedData` is the wallet's response JSON, whose `vp_token` holds the mdoc device response, for
/// the app's server to verify against the nonce. Without the bridge, nothing can be requested, as with
/// `UnavailableIdentityDocumentProvider`.
public final class CredentialManagerIdentityProvider: IdentityDocumentProvider, @unchecked Sendable {
    private let libraries: @Sendable () -> (any PlayLibraryService)?

    public convenience init() {
        self.init(libraries: { PlayLibraries.current })
    }

    package init(libraries: @escaping @Sendable () -> (any PlayLibraryService)?) {
        self.libraries = libraries
    }

    private var credentials: (any PlayLibraryService)? {
        guard let service = libraries(), service.isAvailable("Credentials") else { return nil }
        return service
    }

    public func canRequestDocument(_ descriptor: any PKIdentityDocumentDescriptor) async -> Bool {
        credentials != nil && !Self.documents(descriptor).isEmpty
    }

    public func requestDocument(_ request: PKIdentityRequest) async throws -> PKIdentityDocument {
        guard let service = credentials, let descriptor = request.descriptor else { throw PKIdentityError(.notSupported) }
        guard let nonce = request.nonce, !nonce.isEmpty else { throw PKIdentityError(.invalidNonce) }
        guard let query = Self.request(descriptor, nonce: nonce) else { throw PKIdentityError(.notSupported) }
        switch await service.call("Credentials", "request", arguments: ["request": .string(query.text)]) {
        case .succeeded(let answer):
            guard let response = answer["response"]?.string else { throw PKIdentityError(.unknown) }
            return PKIdentityDocument(encryptedData: Data(response.utf8))
        case .cancelled:
            throw PKIdentityError(.cancelled)
        case .failed(let code, let message):
            Platforms.current?.log(.info, "PassKit: Credential Manager didn't share a document (\(code)): \(message)")
            throw PKIdentityError(code == 1 || code == 2 ? .notSupported : .unknown,
                                  userInfo: [NSLocalizedDescriptionKey: message])
        case .unavailable:
            throw PKIdentityError(.notSupported)
        }
    }

    public func cancelRequest() {
        credentials?.call("Credentials", "cancel", arguments: [:]) { _ in }
    }

    // MARK: The Digital Credentials API's JSON

    /// An mdoc document type, and the namespace its elements are in.
    struct Document: Equatable {
        let docType: String
        let namespace: String
        let elements: [(name: String, retain: Bool)]

        static func == (lhs: Document, rhs: Document) -> Bool {
            lhs.docType == rhs.docType && lhs.namespace == rhs.namespace
                && lhs.elements.map(\.name) == rhs.elements.map(\.name) && lhs.elements.map(\.retain) == rhs.elements.map(\.retain)
        }
    }

    /// The mdoc documents a descriptor asks for: one, or one per kind for `PKIdentityAnyOfDescriptor`.
    static func documents(_ descriptor: any PKIdentityDocumentDescriptor) -> [Document] {
        let kind: (docType: String, namespace: String)
        switch descriptor {
        case let any as PKIdentityAnyOfDescriptor: return any.descriptors.flatMap(documents)
        case is PKIdentityDriversLicenseDescriptor: kind = ("org.iso.18013.5.1.mDL", "org.iso.18013.5.1")
        case is PKIdentityPhotoIDDescriptor: kind = ("org.iso.23220.photoid.1", "org.iso.23220.1")
        case is PKIdentityNationalIDCardDescriptor: kind = ("eu.europa.ec.eudi.pid.1", "eu.europa.ec.eudi.pid.1")
        default: return []
        }
        let elements = descriptor.elements.map { element in
            (name: element._identifier, retain: descriptor.intentToStore(element: element).map { $0._days != 0 } ?? false)
        }
        return [Document(docType: kind.docType, namespace: kind.namespace, elements: elements)]
    }

    /// AAMVA's elements, which mDLs keep in a namespace of their own.
    static let aamvaElements: Set<String> = ["DHS_compliance", "DHS_temporary_lawful_status", "organ_donor", "veteran"]

    /// The request: OpenID4VP over the Digital Credentials API, with a DCQL query for the documents.
    static func request(_ descriptor: any PKIdentityDocumentDescriptor, nonce: Data) -> PlayJSON? {
        let documents = documents(descriptor)
        guard !documents.isEmpty else { return nil }
        let credentials: [PlayJSON] = documents.enumerated().map { index, document in
            let claims: [PlayJSON] = document.elements.map { element in
                let namespace = document.docType.hasSuffix(".mDL") && aamvaElements.contains(element.name)
                    ? "org.iso.18013.5.1.aamva" : document.namespace
                return ["path": [.string(namespace), .string(element.name)], "intent_to_retain": .bool(element.retain)]
            }
            return ["id": .string("document\(index)"), "format": "mso_mdoc",
                    "meta": ["doctype_value": .string(document.docType)], "claims": .array(claims)]
        }
        var query: [String: PlayJSON] = ["credentials": .array(credentials)]
        if documents.count > 1 {
            query["credential_sets"] = [["options": .array(credentials.map { .array([$0["id"] ?? .null]) })]]
        }
        let data: [String: PlayJSON] = ["response_type": "vp_token", "response_mode": "dc_api",
                                        "nonce": .string(base64URL(nonce)), "dcql_query": .object(query)]
        return ["requests": [["protocol": "openid4vp-v1-unsigned", "data": .object(data)]]]
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
