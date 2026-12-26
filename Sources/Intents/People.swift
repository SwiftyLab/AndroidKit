// The people and pictures intents carry: a person with a handle (an email address or a phone number), and an image
// an extension hands Siri. They hold what they're made with; nothing on Android shows them.

import Foundation

// MARK: Images

/// A picture an intent or response carries, given by name, data or URL. Android shows none of them: the image keeps
/// where it came from and nothing loads it.
open class INImage: NSObject, @unchecked Sendable {
    /// Where the image comes from.
    enum Source: Equatable {
        case named(String)
        case systemImage(String)
        case data(Data)
        case url(URL, width: Double?, height: Double?)
    }

    private(set) var source: Source

    private init(source: Source) {
        self.source = source
        super.init()
    }

    /// An image from the app's bundle, by its name.
    public required convenience init(named name: String) {
        self.init(source: .named(name))
    }

    /// An image from encoded image data.
    public convenience init(imageData: Data) {
        self.init(source: .data(imageData))
    }

    /// An image to be fetched from a URL. Never nil here.
    public convenience init?(url URL: URL) {
        self.init(source: .url(URL, width: nil, height: nil))
    }

    /// An image to be fetched from a URL, with the size it's drawn at. Never nil here.
    public convenience init?(url URL: URL, width: Double, height: Double) {
        self.init(source: .url(URL, width: width, height: height))
    }

    /// A system symbol, by its name.
    open class func systemImageNamed(_ systemImageName: String) -> Self {
        let image = self.init(named: systemImageName)
        image.source = .systemImage(systemImageName)
        return image
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INImage else { return false }
        return source == other.source
    }

    open override var hash: Int { String(describing: source).hashValue }
}

// MARK: Handles

/// What kind of handle reaches a person.
public enum INPersonHandleType: Int, Sendable {
    case unknown = 0
    case emailAddress
    case phoneNumber
}

/// The label of a person's handle, such as home or mobile, with the raw values iOS gives them.
public struct INPersonHandleLabel: RawRepresentable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public static let home = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.Home")
    public static let work = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.Work")
    public static let iPhone = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.iPhone")
    public static let mobile = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.Mobile")
    public static let main = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.Main")
    public static let homeFax = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.Home_Fax")
    public static let workFax = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.Work_Fax")
    public static let pager = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.Pager")
    public static let other = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.Other")
    public static let school = INPersonHandleLabel("com.apple.intents.PersonHandleLabel.School")
}

/// A way to reach a person: an email address or a phone number, with an optional label.
open class INPersonHandle: NSObject, @unchecked Sendable {
    public let value: String?
    public let type: INPersonHandleType
    public let label: INPersonHandleLabel?

    public init(value: String?, type: INPersonHandleType, label: INPersonHandleLabel?) {
        self.value = value
        self.type = type
        self.label = label
        super.init()
    }

    public convenience init(value: String?, type: INPersonHandleType) {
        self.init(value: value, type: type, label: nil)
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INPersonHandle else { return false }
        return value == other.value && type == other.type && label == other.label
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(value)
        hasher.combine(type)
        return hasher.finalize()
    }
}

// MARK: People

/// Which contact field a donated person should be suggested as.
public enum INPersonSuggestionType: Int, Sendable {
    case none = 0
    case socialProfile
    case instantMessageAddress
}

/// A person an intent names, such as a message's recipient or a booking's guest.
open class INPerson: NSObject, @unchecked Sendable {
    public let personHandle: INPersonHandle?
    public let nameComponents: PersonNameComponents?
    private let givenDisplayName: String?
    public let image: INImage?
    public let contactIdentifier: String?
    /// The app's own identifier for the person.
    public let customIdentifier: String?
    public let aliases: [INPersonHandle]?
    public let suggestionType: INPersonSuggestionType
    /// Whether the person is the device's user.
    public let isMe: Bool
    /// How the person is related to the user, such as mother or manager.
    public let relationship: INPersonRelationship?
    /// Whether the person comes from a suggestion rather than the user's contacts.
    public let isContactSuggestion: Bool
    /// The people Siri found that might be this one. Always nil on Android, which has no Siri to match them.
    open var siriMatches: [INPerson]? { nil }

    init(
        handle: INPersonHandle?, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        contactIdentifier: String?, customIdentifier: String?, isMe: Bool, aliases: [INPersonHandle]?,
        suggestionType: INPersonSuggestionType, relationship: INPersonRelationship? = nil,
        isContactSuggestion: Bool = false
    ) {
        personHandle = handle
        self.nameComponents = nameComponents
        givenDisplayName = displayName
        self.image = image
        self.contactIdentifier = contactIdentifier
        self.customIdentifier = customIdentifier
        self.isMe = isMe
        self.aliases = aliases
        self.suggestionType = suggestionType
        self.relationship = relationship
        self.isContactSuggestion = isContactSuggestion
        super.init()
    }

    public init(
        personHandle: INPersonHandle, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        contactIdentifier: String?, customIdentifier: String?, isMe: Bool
    ) {
        self.personHandle = personHandle
        self.nameComponents = nameComponents
        givenDisplayName = displayName
        self.image = image
        self.contactIdentifier = contactIdentifier
        self.customIdentifier = customIdentifier
        self.isMe = isMe
        aliases = nil
        suggestionType = .none
        relationship = nil
        isContactSuggestion = false
        super.init()
    }

    public convenience init(
        personHandle: INPersonHandle, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        contactIdentifier: String?, customIdentifier: String?
    ) {
        self.init(
            personHandle: personHandle, nameComponents: nameComponents, displayName: displayName, image: image,
            contactIdentifier: contactIdentifier, customIdentifier: customIdentifier, isMe: false
        )
    }

    public convenience init(
        personHandle: INPersonHandle, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        contactIdentifier: String?, customIdentifier: String?, relationship: INPersonRelationship?
    ) {
        self.init(
            handle: personHandle, nameComponents: nameComponents, displayName: displayName, image: image,
            contactIdentifier: contactIdentifier, customIdentifier: customIdentifier, isMe: false, aliases: nil,
            suggestionType: .none, relationship: relationship
        )
    }

    public convenience init(
        personHandle: INPersonHandle, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        contactIdentifier: String?, customIdentifier: String?, isMe: Bool, suggestionType: INPersonSuggestionType
    ) {
        self.init(
            handle: personHandle, nameComponents: nameComponents, displayName: displayName, image: image,
            contactIdentifier: contactIdentifier, customIdentifier: customIdentifier, isMe: isMe, aliases: nil,
            suggestionType: suggestionType
        )
    }

    public convenience init(
        personHandle: INPersonHandle, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        contactIdentifier: String?, customIdentifier: String?, isContactSuggestion: Bool,
        suggestionType: INPersonSuggestionType
    ) {
        self.init(
            handle: personHandle, nameComponents: nameComponents, displayName: displayName, image: image,
            contactIdentifier: contactIdentifier, customIdentifier: customIdentifier, isMe: false, aliases: nil,
            suggestionType: suggestionType, isContactSuggestion: isContactSuggestion
        )
    }

    public convenience init(
        personHandle: INPersonHandle, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        contactIdentifier: String?, customIdentifier: String?, aliases: [INPersonHandle]?,
        suggestionType: INPersonSuggestionType
    ) {
        self.init(
            handle: personHandle, nameComponents: nameComponents, displayName: displayName, image: image,
            contactIdentifier: contactIdentifier, customIdentifier: customIdentifier, isMe: false, aliases: aliases,
            suggestionType: suggestionType
        )
    }

    /// The handle's value.
    @available(*, deprecated)
    open var handle: String? { personHandle?.value }

    @available(*, deprecated)
    public convenience init(handle: String, nameComponents: PersonNameComponents, contactIdentifier: String?) {
        self.init(
            handle: INPersonHandle(value: handle, type: .unknown), nameComponents: nameComponents, displayName: nil,
            image: nil, contactIdentifier: contactIdentifier, customIdentifier: nil, isMe: false, aliases: nil,
            suggestionType: .none
        )
    }

    @available(*, deprecated)
    public convenience init(handle: String, displayName: String?, contactIdentifier: String?) {
        self.init(
            handle: INPersonHandle(value: handle, type: .unknown), nameComponents: nil, displayName: displayName,
            image: nil, contactIdentifier: contactIdentifier, customIdentifier: nil, isMe: false, aliases: nil,
            suggestionType: .none
        )
    }

    @available(*, deprecated)
    public convenience init(
        handle: String, nameComponents: PersonNameComponents?, displayName: String?, image: INImage?,
        contactIdentifier: String?
    ) {
        self.init(
            handle: INPersonHandle(value: handle, type: .unknown), nameComponents: nameComponents,
            displayName: displayName, image: image, contactIdentifier: contactIdentifier, customIdentifier: nil,
            isMe: false, aliases: nil, suggestionType: .none
        )
    }

    /// The name given, or else the name's parts joined with spaces, or else the handle's value.
    open var displayName: String {
        if let givenDisplayName { return givenDisplayName }
        let parts = [nameComponents?.givenName, nameComponents?.middleName, nameComponents?.familyName]
            .compactMap { $0 }.filter { !$0.isEmpty }
        if !parts.isEmpty { return parts.joined(separator: " ") }
        return personHandle?.value ?? ""
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? INPerson else { return false }
        return personHandle == other.personHandle && nameComponents == other.nameComponents
            && displayName == other.displayName && contactIdentifier == other.contactIdentifier
            && customIdentifier == other.customIdentifier
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(personHandle?.value)
        hasher.combine(displayName)
        hasher.combine(customIdentifier)
        return hasher.finalize()
    }

    open override var description: String { displayName }
}
