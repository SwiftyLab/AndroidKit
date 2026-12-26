@_spi(AndroidKit) import Contacts
import UIKit
import UIKitPlatform

/// Hears when the contact view is done (after the contacts app's editor saved or was cancelled). Optional; not
/// isolated to the main actor, as on iOS, though the view only calls it on the main thread.
public protocol CNContactViewControllerDelegate: NSObjectProtocol {
    func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?)
}

extension CNContactViewControllerDelegate {
    public func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {}
}

/// A contact's card, drawn in the app: its name, organization, phone numbers, email, web and postal addresses.
/// Tapping a value calls, mails or opens it (`allowsActions`). Editing and saving go through the contacts app's
/// editor: the Edit button (`allowsEditing`, for a contact from the provider, such as the picker's) opens `ACTION_EDIT`, a contact made
/// with `init(forUnknownContact:)` offers Create New Contact (`ACTION_INSERT`) and Add to Existing Contact
/// (`ACTION_INSERT_OR_EDIT`), and `init(forNewContact:)` opens the editor for a new contact as it appears. The
/// delegate then gets the saved contact (with all its fields when the app holds `READ_CONTACTS`, else the fields it
/// was given) or nil for a cancel. Without AndroidKit's Java helpers the editor can't open and a new contact ends
/// as cancelled.
@preconcurrency @MainActor open class CNContactViewController: UIViewController {
    enum _Mode { case known, unknown, new }

    /// The keys the card reads from a contact.
    open class func descriptorForRequiredKeys() -> any CNKeyDescriptor {
        _RequiredKeys(keys: [
            CNContactIdentifierKey, CNContactNamePrefixKey, CNContactGivenNameKey, CNContactMiddleNameKey, CNContactFamilyNameKey,
            CNContactNameSuffixKey, CNContactNicknameKey, CNContactOrganizationNameKey, CNContactDepartmentNameKey,
            CNContactJobTitleKey, CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactPostalAddressesKey,
            CNContactUrlAddressesKey,
        ])
    }

    /// The contact shown: the one given, or the one saved by the editor.
    open private(set) var contact: CNContact
    /// The keys (`CNContactPhoneNumbersKey`, …) of the values to show; nil shows them all.
    open var displayedPropertyKeys: [Any]? { didSet { _reload() } }
    open weak var delegate: (any CNContactViewControllerDelegate)?
    /// Kept: saving goes through the contacts app.
    open var contactStore: CNContactStore?
    /// The name shown when the contact has none.
    open var alternateName: String? { didSet { _reload() } }
    /// A line shown under the name.
    open var message: String? { didSet { _reload() } }
    open var allowsEditing = true { didSet { _updateButtons() } }
    open var allowsActions = true { didSet { _reload() } }
    /// Kept: Android's contacts are already joined.
    open var shouldShowLinkedContacts = false

    let _mode: _Mode
    var _rows: _ContactRows?
    private var _tableView: UITableView?
    private var _started = false
    private var _editing = false
    private var _highlighted: (key: String, identifier: String?)?

    public convenience init(for contact: CNContact) {
        self.init(contact: contact, mode: .known)
    }

    public convenience init(forUnknownContact contact: CNContact) {
        self.init(contact: contact, mode: .unknown)
    }

    public convenience init(forNewContact contact: CNContact?) {
        self.init(contact: contact ?? CNContact(), mode: .new)
    }

    init(contact: CNContact, mode: _Mode) {
        self.contact = contact
        _mode = mode
        super.init(nibName: nil, bundle: nil)
        if mode == .new { title = "New Contact" }
    }

    public required init?(coder: NSCoder) {
        contact = CNContact()
        _mode = .known
        super.init(coder: coder)
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        let table = UITableView(frame: view.bounds, style: .insetGrouped)
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let rows = _ContactRows(viewer: self)
        table.dataSource = rows
        table.delegate = rows
        view.addSubview(table)
        _rows = rows
        _tableView = table
        _reload()
        _updateButtons()
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard _mode == .new, !_started else { return }
        _started = true
        if !_edit(.insert) { _complete(nil) }
    }

    /// Shows the value with this key (and, for a labeled value, this identifier) selected.
    open func highlightProperty(withKey key: String, identifier: String?) {
        _highlighted = (key, identifier)
        _applyHighlight()
    }

    private func _applyHighlight() {
        guard let highlighted = _highlighted, let rows = _rows, let table = _tableView,
              let path = rows.indexPath(key: highlighted.key, identifier: highlighted.identifier) else { return }
        table.selectRow(at: path, animated: false, scrollPosition: .middle)
    }

    private func _updateButtons() {
        // Only a contact from the provider (the picker's or the editor's) can be opened in the editor: one the app made
        // has a UUID for its identifier rather than a lookup key.
        let canEdit = allowsEditing && _mode == .known && !contact.identifier.isEmpty && UUID(uuidString: contact.identifier) == nil
        navigationItem.rightBarButtonItem = canEdit
            ? UIBarButtonItem(systemItem: .edit, primaryAction: UIAction { [weak self] _ in _ = self?._edit(.edit) }) : nil
    }

    func _reload() {
        _rows?.reload()
        _tableView?.reloadData()
        _applyHighlight()
    }

    /// Opens the contacts app's editor; false when it can't.
    @discardableResult
    func _edit(_ mode: ContactEditMode) -> Bool {
        guard !_editing, let services = SystemAppServicesOverride.current else { return false }
        let draft = _PickedContactDraft.make(contact)
        _editing = services.editContact(draft, mode: mode) { [weak self] outcome in
            MainActor.assumeIsolated {
                guard let self else { return }
                self._editing = false
                switch outcome {
                case .saved(let saved):
                    self.contact = saved.map { CNContact(picked: $0) } ?? self.contact
                    self._reload()
                    self._updateButtons()
                    self._complete(self.contact)
                case .cancelled:
                    if self._mode == .new { self._complete(nil) }
                }
            }
        }
        return _editing
    }

    func _complete(_ contact: CNContact?) {
        if let delegate {
            delegate.contactViewController(self, didCompleteWith: contact)
        } else if _mode == .new {
            if let navigation = navigationController, navigation.viewControllers.count > 1 {
                navigation.popViewController(animated: true)
            } else if presentingViewController != nil {
                dismiss(animated: true)
            }
        }
    }

    /// Calls, mails or opens a value, as a tap on its row does.
    func _perform(_ url: URL) {
        guard allowsActions else { return }
        UIApplication._running?.open(url, options: [:], completionHandler: nil)
    }
}

/// The key list `descriptorForRequiredKeys()` hands back.
private final class _RequiredKeys: NSObject, CNKeyDescriptor {
    let keys: [String]
    init(keys: [String]) { self.keys = keys }
    override var description: String { keys.joined(separator: ", ") }
}

/// The card's rows: the name, then a section per kind of value, then the unknown contact's actions.
@MainActor final class _ContactRows: NSObject, UITableViewDataSource, UITableViewDelegate {
    struct Row {
        var title: String
        var detail: String?
        var key: String?
        var identifier: String?
        var action: Action?
    }

    enum Action {
        case open(URL)
        case create
        case addToExisting
    }

    weak var viewer: CNContactViewController?
    var sections: [[Row]] = []

    init(viewer: CNContactViewController) { self.viewer = viewer }

    func reload() {
        guard let viewer else { return }
        let contact = viewer.contact
        let shown = viewer.displayedPropertyKeys?.compactMap { $0 as? String }
        func shows(_ key: String) -> Bool { shown?.contains(key) ?? true }
        func label(_ label: String?) -> String {
            label.map { CNLabeledValue<NSString>.localizedString(forLabel: $0) } ?? "other"
        }

        var head: [Row] = []
        let name = [contact.namePrefix, contact.givenName, contact.middleName, contact.familyName, contact.nameSuffix]
            .filter { !$0.isEmpty }.joined(separator: " ")
        let organization = [contact.jobTitle, contact.departmentName, contact.organizationName].filter { !$0.isEmpty }
        let title = !name.isEmpty ? name : viewer.alternateName ?? (organization.last ?? (viewer._mode == .new ? "New Contact" : "No Name"))
        head.append(Row(title: title, detail: viewer.message))
        if !contact.nickname.isEmpty, shows(CNContactNicknameKey) { head.append(Row(title: "nickname", detail: contact.nickname)) }
        if !organization.isEmpty, !name.isEmpty, shows(CNContactOrganizationNameKey) {
            head.append(Row(title: "organization", detail: organization.joined(separator: ", ")))
        }
        var result = [head]

        if shows(CNContactPhoneNumbersKey) {
            let rows = contact.phoneNumbers.map { item in
                let digits = item.value.stringValue.filter { $0.isNumber || $0 == "+" }
                return Row(title: label(item.label), detail: item.value.stringValue, key: CNContactPhoneNumbersKey, identifier: item.identifier,
                           action: URL(string: "tel:" + digits).map(Action.open))
            }
            if !rows.isEmpty { result.append(rows) }
        }
        if shows(CNContactEmailAddressesKey) {
            let rows = contact.emailAddresses.map { item in
                Row(title: label(item.label), detail: item.value as String, key: CNContactEmailAddressesKey, identifier: item.identifier,
                    action: URL(string: "mailto:" + (item.value as String)).map(Action.open))
            }
            if !rows.isEmpty { result.append(rows) }
        }
        if shows(CNContactUrlAddressesKey) {
            let rows = contact.urlAddresses.map { item in
                Row(title: label(item.label), detail: item.value as String, key: CNContactUrlAddressesKey, identifier: item.identifier,
                    action: URL(string: item.value as String).map(Action.open))
            }
            if !rows.isEmpty { result.append(rows) }
        }
        if shows(CNContactPostalAddressesKey) {
            let formatter = CNPostalAddressFormatter()
            let rows = contact.postalAddresses.map { item in
                let text = formatter.string(from: item.value)
                let query = text.replacingOccurrences(of: "\n", with: ", ").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                return Row(title: label(item.label), detail: text, key: CNContactPostalAddressesKey, identifier: item.identifier,
                           action: URL(string: "geo:0,0?q=" + query).map(Action.open))
            }
            if !rows.isEmpty { result.append(rows) }
        }
        if viewer._mode == .unknown, viewer.allowsActions {
            result.append([Row(title: "Create New Contact", action: .create), Row(title: "Add to Existing Contact", action: .addToExisting)])
        }
        sections = result
    }

    func indexPath(key: String, identifier: String?) -> IndexPath? {
        for (s, rows) in sections.enumerated() {
            if let r = rows.firstIndex(where: { $0.key == key && (identifier == nil || $0.identifier == identifier) }) {
                return IndexPath(row: r, section: s)
            }
        }
        return nil
    }

    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = sections[indexPath.section][indexPath.row]
        let isHeader = indexPath.section == 0 && indexPath.row == 0
        let cell = UITableViewCell(style: row.detail == nil ? .default : .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = row.title
        cell.detailTextLabel?.text = row.detail
        cell.detailTextLabel?.numberOfLines = 0
        if isHeader {
            cell.textLabel?.font = .preferredFont(forTextStyle: .title2)
        } else if row.key != nil {
            // The label above its value, as a contact card shows them.
            cell.textLabel?.font = .preferredFont(forTextStyle: .footnote)
        }
        switch row.action {
        case .create?, .addToExisting?:
            cell.textLabel?.textColor = .tintColor
        case .open?:
            cell.detailTextLabel?.textColor = (viewer?.allowsActions ?? false) ? .tintColor : .label
        case nil:
            cell.selectionStyle = .none
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let viewer else { return }
        switch sections[indexPath.section][indexPath.row].action {
        case .open(let url)?: viewer._perform(url)
        case .create?: viewer._edit(.insert)
        case .addToExisting?: viewer._edit(.insertOrEdit)
        case nil: break
        }
    }
}

/// A contact as the contacts app's editor takes it: Contacts' labels mapped back to the provider's.
enum _PickedContactDraft {
    static func make(_ contact: CNContact) -> PickedContact {
        func labeled(_ values: [CNLabeledValue<NSString>]) -> [LabeledContactValue<String>] {
            values.map { LabeledContactValue(label: label($0.label), value: $0.value as String) }
        }
        return PickedContact(
            identifier: contact.identifier, namePrefix: contact.namePrefix, givenName: contact.givenName, middleName: contact.middleName,
            familyName: contact.familyName, nameSuffix: contact.nameSuffix, nickname: contact.nickname,
            organizationName: contact.organizationName, departmentName: contact.departmentName, jobTitle: contact.jobTitle,
            phoneNumbers: contact.phoneNumbers.map { LabeledContactValue(label: label($0.label), value: $0.value.stringValue) },
            emailAddresses: labeled(contact.emailAddresses),
            postalAddresses: contact.postalAddresses.map { item in
                let a = item.value
                return LabeledContactValue(label: label(item.label),
                                           value: ContactPostalAddress(street: a.street, subLocality: a.subLocality, city: a.city, state: a.state,
                                                                       postalCode: a.postalCode, country: a.country))
            },
            urlAddresses: labeled(contact.urlAddresses))
    }

    /// The provider's label for one of Contacts' ("mobile" for `CNLabelPhoneNumberMobile`, …); a custom one as it is.
    static func label(_ label: String?) -> String? {
        switch label {
        case nil: return nil
        case CNLabelHome?: return "home"
        case CNLabelWork?: return "work"
        case CNLabelOther?: return "other"
        case CNLabelPhoneNumberMobile?, CNLabelPhoneNumberiPhone?: return "mobile"
        case CNLabelPhoneNumberMain?: return "main"
        case CNLabelPhoneNumberHomeFax?: return "homeFax"
        case CNLabelPhoneNumberWorkFax?: return "workFax"
        case CNLabelPhoneNumberPager?: return "pager"
        case CNLabelURLAddressHomePage?: return "homePage"
        case CNLabelSchool?: return "School"
        default: return label
        }
    }
}

extension UIApplicationShortcutIcon {
    /// The contact icon. Android's launcher draws the app's own icon for shortcuts, so the contact's picture isn't
    /// used.
    public convenience init(contact: CNContact) {
        self.init(type: .contact)
    }
}
