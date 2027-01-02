import Foundation

/// A related person's name, labeled with the relation (`CNLabelContactRelationFather`…).
open class CNContactRelation: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var name: String

    public init(name: String) {
        self.name = name
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool { (object as? CNContactRelation)?.name == name }
    open override var hash: Int { name.hashValue }
    open func copy(with zone: NSZone? = nil) -> Any { self }
    open override var description: String { "<CNContactRelation name=\(name)>" }
}

public let CNInstantMessageAddressUsernameKey = "username"
public let CNInstantMessageAddressServiceKey = "service"

public let CNInstantMessageServiceAIM = "AIM"
public let CNInstantMessageServiceFacebook = "Facebook"
public let CNInstantMessageServiceGaduGadu = "GaduGadu"
public let CNInstantMessageServiceGoogleTalk = "GoogleTalk"
public let CNInstantMessageServiceICQ = "ICQ"
public let CNInstantMessageServiceJabber = "Jabber"
public let CNInstantMessageServiceMSN = "MSN"
public let CNInstantMessageServiceQQ = "QQ"
public let CNInstantMessageServiceSkype = "Skype"
public let CNInstantMessageServiceYahoo = "Yahoo"

/// An instant messaging account.
open class CNInstantMessageAddress: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var username: String
    open private(set) var service: String

    public init(username: String, service: String) {
        self.username = username
        self.service = service
        super.init()
    }

    /// "User name" or "Service".
    open class func localizedString(forKey key: String) -> String {
        switch key {
        case CNInstantMessageAddressUsernameKey: return "User name"
        case CNInstantMessageAddressServiceKey: return "Service"
        default: return key
        }
    }

    /// The service's name for display ("Google Talk" for `CNInstantMessageServiceGoogleTalk`…).
    open class func localizedString(forService service: String) -> String {
        switch service {
        case CNInstantMessageServiceGoogleTalk: return "Google Talk"
        case CNInstantMessageServiceGaduGadu: return "Gadu-Gadu"
        default: return service
        }
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CNInstantMessageAddress else { return false }
        return other.username == username && other.service == service
    }

    open override var hash: Int { username.hashValue ^ service.hashValue }
    open func copy(with zone: NSZone? = nil) -> Any { self }
    open override var description: String { "<CNInstantMessageAddress username=\(username) service=\(service)>" }
}

public let CNSocialProfileURLStringKey = "urlString"
public let CNSocialProfileUsernameKey = "username"
public let CNSocialProfileUserIdentifierKey = "userIdentifier"
public let CNSocialProfileServiceKey = "service"

public let CNSocialProfileServiceFacebook = "Facebook"
public let CNSocialProfileServiceFlickr = "Flickr"
public let CNSocialProfileServiceGameCenter = "Game Center"
public let CNSocialProfileServiceLinkedIn = "LinkedIn"
public let CNSocialProfileServiceMySpace = "MySpace"
public let CNSocialProfileServiceSinaWeibo = "SinaWeibo"
public let CNSocialProfileServiceTencentWeibo = "TencentWeibo"
public let CNSocialProfileServiceTwitter = "Twitter"
public let CNSocialProfileServiceYelp = "Yelp"

/// A social network profile. Android's contacts have no such field: profiles stay on the contact object and
/// in vCards, and aren't saved to the contacts provider.
open class CNSocialProfile: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var urlString: String
    open private(set) var username: String
    open private(set) var userIdentifier: String
    open private(set) var service: String

    public init(urlString: String?, username: String?, userIdentifier: String?, service: String?) {
        self.urlString = urlString ?? ""
        self.username = username ?? ""
        self.userIdentifier = userIdentifier ?? ""
        self.service = service ?? ""
        super.init()
    }

    /// "URL", "User name", "User ID" or "Service".
    open class func localizedString(forKey key: String) -> String {
        switch key {
        case CNSocialProfileURLStringKey: return "URL"
        case CNSocialProfileUsernameKey: return "User name"
        case CNSocialProfileUserIdentifierKey: return "User ID"
        case CNSocialProfileServiceKey: return "Service"
        default: return key
        }
    }

    /// The service's name for display ("Game Center", "Sina Weibo"…).
    open class func localizedString(forService service: String) -> String {
        switch service {
        case CNSocialProfileServiceGameCenter: return "Game Center"
        case CNSocialProfileServiceSinaWeibo: return "Sina Weibo"
        case CNSocialProfileServiceTencentWeibo: return "Tencent Weibo"
        default: return service
        }
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CNSocialProfile else { return false }
        return [other.urlString, other.username, other.userIdentifier, other.service] == [urlString, username, userIdentifier, service]
    }

    open override var hash: Int { urlString.hashValue ^ username.hashValue ^ service.hashValue }
    open func copy(with zone: NSZone? = nil) -> Any { self }
    open override var description: String { "<CNSocialProfile service=\(service) username=\(username) urlString=\(urlString)>" }
}

/// One property of a contact: a key and its value (one item, for a labeled list's key).
open class CNContactProperty: NSObject, NSCopying, @unchecked Sendable {
    open private(set) var contact: CNContact
    open private(set) var key: String
    open private(set) var value: Any?
    /// The labeled value's identifier, for a list's item.
    open private(set) var identifier: String?
    open private(set) var label: String?

    /// A property of a contact. For ContactsUI's property picking.
    @_spi(AndroidKit) public init(contact: CNContact, key: String, value: Any?, identifier: String?, label: String?) {
        self.contact = contact.copy() as! CNContact
        self.key = key
        self.value = value
        self.identifier = identifier
        self.label = label
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
    open override var description: String { "<CNContactProperty key=\(key) label=\(label ?? "") value=\(value.map { "\($0)" } ?? "nil")>" }
}
