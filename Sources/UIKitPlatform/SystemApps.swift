// Other apps' screens that the MessageUI, ContactsUI and EventKitUI controllers hand off to (the mail and SMS
// composers, the contact picker, the calendar's event editor), the calendar provider EventKit saves to, and
// runtime permissions. Additive: a platform that has them conforms to `SystemAppServicesProviding` (NDKPlatform
// does, through AndroidJNIServices' `JNISystemApps`, which needs AndroidKit's Java helpers in the APK).

/// A file to attach to a message.
public struct MessageAttachment: Equatable, Sendable {
    /// Where the file is, in the app's storage (the helper hands it out through AndroidKit's file provider).
    public var path: String
    public var mimeType: String
    public var fileName: String

    public init(path: String, mimeType: String, fileName: String) {
        self.path = path
        self.mimeType = mimeType
        self.fileName = fileName
    }
}

/// An email for the user's mail app to finish and send.
public struct MailDraft: Equatable, Sendable {
    public var to: [String]
    public var cc: [String]
    public var bcc: [String]
    public var subject: String
    public var body: String
    /// The body is HTML (sent as `EXTRA_HTML_TEXT` too; most mail apps show it as plain text).
    public var isHTML: Bool
    public var attachments: [MessageAttachment]

    public init(to: [String] = [], cc: [String] = [], bcc: [String] = [], subject: String = "", body: String = "",
                isHTML: Bool = false, attachments: [MessageAttachment] = []) {
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.subject = subject
        self.body = body
        self.isHTML = isHTML
        self.attachments = attachments
    }
}

/// A text message for the user's SMS app to finish and send.
public struct TextMessageDraft: Equatable, Sendable {
    public var recipients: [String]
    public var body: String

    public init(recipients: [String] = [], body: String = "") {
        self.recipients = recipients
        self.body = body
    }
}

/// Whether the app holds a runtime permission.
public enum RuntimePermissionState: Equatable, Sendable {
    /// Not granted, and the app may still ask (it hasn't, or Android will show the request again).
    case notDetermined
    /// The user declined it.
    case denied
    case granted
}

/// A labeled value of a contact (a phone number, an email address), its label as the contacts provider names its
/// type: "home", "work", "mobile", "main", "homeFax", "workFax", "pager", "homePage" (web addresses), "other", or
/// the user's own label.
public struct LabeledContactValue<Value: Equatable & Sendable>: Equatable, Sendable {
    public var label: String?
    public var value: Value

    public init(label: String?, value: Value) {
        self.label = label
        self.value = value
    }
}

/// A postal address of a contact (`ContactsContract.CommonDataKinds.StructuredPostal`).
public struct ContactPostalAddress: Equatable, Sendable {
    public var street: String
    public var subLocality: String
    public var city: String
    public var state: String
    public var postalCode: String
    public var country: String

    public init(street: String = "", subLocality: String = "", city: String = "", state: String = "", postalCode: String = "",
                country: String = "") {
        self.street = street
        self.subLocality = subLocality
        self.city = city
        self.state = state
        self.postalCode = postalCode
        self.country = country
    }
}

/// A contact the user picked.
public struct PickedContact: Equatable, Sendable {
    /// The contacts provider's lookup key.
    public var identifier: String
    public var displayName: String
    public var namePrefix: String
    public var givenName: String
    public var middleName: String
    public var familyName: String
    public var nameSuffix: String
    public var nickname: String
    public var organizationName: String
    public var departmentName: String
    public var jobTitle: String
    public var phoneNumbers: [LabeledContactValue<String>]
    public var emailAddresses: [LabeledContactValue<String>]
    public var postalAddresses: [LabeledContactValue<ContactPostalAddress>]
    public var urlAddresses: [LabeledContactValue<String>]
    /// The details beyond the name could be read (the app holds `READ_CONTACTS`). Without it the picker grants
    /// the contact's name only.
    public var hasDetails: Bool

    public init(identifier: String, displayName: String = "", namePrefix: String = "", givenName: String = "", middleName: String = "",
                familyName: String = "", nameSuffix: String = "", nickname: String = "", organizationName: String = "",
                departmentName: String = "", jobTitle: String = "", phoneNumbers: [LabeledContactValue<String>] = [],
                emailAddresses: [LabeledContactValue<String>] = [], postalAddresses: [LabeledContactValue<ContactPostalAddress>] = [],
                urlAddresses: [LabeledContactValue<String>] = [], hasDetails: Bool = true) {
        self.identifier = identifier
        self.displayName = displayName
        self.namePrefix = namePrefix
        self.givenName = givenName
        self.middleName = middleName
        self.familyName = familyName
        self.nameSuffix = nameSuffix
        self.nickname = nickname
        self.organizationName = organizationName
        self.departmentName = departmentName
        self.jobTitle = jobTitle
        self.phoneNumbers = phoneNumbers
        self.emailAddresses = emailAddresses
        self.postalAddresses = postalAddresses
        self.urlAddresses = urlAddresses
        self.hasDetails = hasDetails
    }
}

/// A calendar of the calendar provider (`CalendarContract.Calendars`).
public struct CalendarInfo: Equatable, Sendable {
    public var identifier: String
    public var title: String
    /// The account it syncs with.
    public var accountName: String
    /// 0xAARRGGBB.
    public var color: UInt32
    /// The app may add events to it (its access level is contributor or above).
    public var allowsModifications: Bool
    /// The account's primary calendar.
    public var isPrimary: Bool
    /// The kind of account (`ACCOUNT_TYPE`), e.g. "com.google" or "LOCAL".
    public var accountType: String
    /// Whose calendar it is (`OWNER_ACCOUNT`), usually an email.
    public var ownerAccount: String

    public init(identifier: String, title: String, accountName: String = "", color: UInt32 = 0xFF_3F_51_B5,
                allowsModifications: Bool = true, isPrimary: Bool = false, accountType: String = "",
                ownerAccount: String = "") {
        self.identifier = identifier
        self.title = title
        self.accountName = accountName
        self.color = color
        self.allowsModifications = allowsModifications
        self.isPrimary = isPrimary
        self.accountType = accountType
        self.ownerAccount = ownerAccount
    }
}

/// An event to put in the calendar.
public struct CalendarEventDraft: Equatable, Sendable {
    public var title: String
    /// Seconds since 1970.
    public var start: Double
    public var end: Double
    public var isAllDay: Bool
    /// A time zone identifier, e.g. "Europe/Paris"; nil for the device's.
    public var timeZone: String?
    public var location: String?
    public var notes: String?
    public var url: String?
    /// The calendar's identifier; nil for the default one.
    public var calendarIdentifier: String?

    public init(title: String, start: Double, end: Double, isAllDay: Bool = false, timeZone: String? = nil, location: String? = nil,
                notes: String? = nil, url: String? = nil, calendarIdentifier: String? = nil) {
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.timeZone = timeZone
        self.location = location
        self.notes = notes
        self.url = url
        self.calendarIdentifier = calendarIdentifier
    }
}

/// How the calendar app's event editor ended.
public enum CalendarEditOutcome: Equatable, Sendable {
    /// The event is in the calendar, with this identifier.
    case saved(identifier: String)
    /// No such event was added.
    case cancelled
    /// The app can't read the calendar (`READ_CALENDAR`), so it can't tell.
    case unknown
}

/// Which of the contacts app's editors to open.
public enum ContactEditMode: String, Sendable {
    /// A new contact, filled in with the fields given (`ACTION_INSERT`).
    case insert
    /// The user picks a contact to add the fields to, or makes a new one (`ACTION_INSERT_OR_EDIT`).
    case insertOrEdit
    /// The contact with the identifier given (`ACTION_EDIT` on its lookup key).
    case edit
}

/// How the contacts app's editor ended.
public enum ContactEditOutcome: Equatable, Sendable {
    /// The contact was saved: as the provider has it, or nil when the app can't read it back (`READ_CONTACTS`).
    case saved(PickedContact?)
    case cancelled
}

/// The Android permissions the services ask for.
public enum RuntimePermission {
    public static let readContacts = "android.permission.READ_CONTACTS"
    public static let readCalendar = "android.permission.READ_CALENDAR"
    public static let writeCalendar = "android.permission.WRITE_CALENDAR"
}

/// Other apps' compose and edit screens, the contact picker and the calendar provider. Every method that starts an
/// activity returns false when it couldn't (no Java helper, no app for it), and then never calls its completion;
/// otherwise the completion runs once, on the main thread, when the user comes back.
public protocol SystemAppServices: AnyObject {
    /// An app handles `mailto:` (`ACTION_SENDTO`).
    var canComposeMail: Bool { get }
    /// The mail app's compose screen: `ACTION_SENDTO` on a `mailto:` URI, or `ACTION_SEND` (`ACTION_SEND_MULTIPLE`)
    /// limited to mail apps when there are attachments. Android doesn't say whether the mail was sent.
    func composeMail(_ draft: MailDraft, completion: @escaping () -> Void) -> Bool
    /// An app handles `smsto:`.
    var canComposeTextMessage: Bool { get }
    /// The SMS app's compose screen (`ACTION_SENDTO` on an `smsto:` URI, the body as `sms_body`). Android doesn't
    /// say whether the message was sent.
    func composeTextMessage(_ draft: TextMessageDraft, completion: @escaping () -> Void) -> Bool

    /// The state of the permissions together: granted only when all are.
    func permissionState(_ permissions: [String]) -> RuntimePermissionState
    /// Asks for the permissions (one system dialog per permission group); the completion gets whether all were
    /// granted. Permissions the manifest doesn't declare are always denied.
    func requestPermissions(_ permissions: [String], completion: @escaping (Bool) -> Void) -> Bool

    /// The contacts app's picker (`ACTION_PICK` on `ContactsContract.Contacts`); nil when the user backed out.
    func pickContact(completion: @escaping (PickedContact?) -> Void) -> Bool
    /// The contacts app's editor, starting with the contact's fields (its identifier for `.edit`). False when it
    /// can't be opened; services without one keep the default, which is false.
    func editContact(_ contact: PickedContact, mode: ContactEditMode, completion: @escaping (ContactEditOutcome) -> Void) -> Bool

    /// The calendars on the device (needs `READ_CALENDAR`; empty without it).
    func calendars() -> [CalendarInfo]
    /// Adds an event (needs `READ_CALENDAR` and `WRITE_CALENDAR`), to the calendar named or else the first
    /// writable primary one. Returns the new event's identifier, or why it failed.
    func insertEvent(_ event: CalendarEventDraft) -> Result<String, CalendarProviderError>
    /// Changes an event added before.
    func updateEvent(identifier: String, _ event: CalendarEventDraft) -> Result<Void, CalendarProviderError>
    /// Deletes an event (needs `WRITE_CALENDAR`).
    func removeEvent(identifier: String) -> Result<Void, CalendarProviderError>
    /// The calendar app's editor for a new event (`ACTION_INSERT` on `CalendarContract.Events`).
    func editEvent(_ event: CalendarEventDraft, completion: @escaping (CalendarEditOutcome) -> Void) -> Bool
}

/// Why the calendar provider refused a change.
public enum CalendarProviderError: Error, Equatable, Sendable {
    /// The app lacks `READ_CALENDAR` or `WRITE_CALENDAR`.
    case notAuthorized
    /// No calendar takes new events (or the one named doesn't exist).
    case noCalendar
    case noSuchEvent
    case failed(String)
}

extension SystemAppServices {
    public func editContact(_ contact: PickedContact, mode: ContactEditMode, completion: @escaping (ContactEditOutcome) -> Void) -> Bool {
        false
    }
}

/// A platform with these services.
public protocol SystemAppServicesProviding: AnyObject {
    var systemApps: (any SystemAppServices)? { get }
}

public enum SystemAppServicesOverride {
    /// Services that take precedence over the platform's, e.g. a fake in tests.
    nonisolated(unsafe) public static var services: (any SystemAppServices)?

    /// The services in use: the override, else the current platform's; nil when there are none.
    public static var current: (any SystemAppServices)? {
        services ?? (Platforms.current as? any SystemAppServicesProviding)?.systemApps
    }
}
