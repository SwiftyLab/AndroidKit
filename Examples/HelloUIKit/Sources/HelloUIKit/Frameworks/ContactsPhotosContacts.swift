import UIKit
import Contacts

/// Lists the address book through CNContactStore: search by name, switch the sort order, add a sample contact
/// and swipe to delete one.
final class ContactsListDemoViewController: UITableViewController, UISearchBarDelegate {
    private let store = CNContactStore()
    private var contacts: [CNContact] = []
    private var sortOrder = CNContactSortOrder.givenName
    private var message = "Asking for access to contacts..."
    private let searchBar = UISearchBar()
    private let formatter = CNContactFormatter()
    private var added = 0

    private let keys: [any CNKeyDescriptor] = [
        CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
        CNContactPhoneNumbersKey as any CNKeyDescriptor,
        CNContactEmailAddressesKey as any CNKeyDescriptor,
        CNContactOrganizationNameKey as any CNKeyDescriptor,
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Contacts"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "contact")
        searchBar.placeholder = "Search by name"
        searchBar.delegate = self
        searchBar.sizeToFit()
        tableView.tableHeaderView = searchBar
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(systemItem: .add, primaryAction: UIAction { [weak self] _ in self?.addSample() }),
            UIBarButtonItem(title: "Sort", primaryAction: UIAction { [weak self] _ in self?.toggleSort() }),
        ]
        store.requestAccess(for: .contacts) { granted, _ in
            DispatchQueue.main.async {
                if granted {
                    self.reload()
                } else {
                    self.message = "Access to contacts was denied. Allow it in Settings to see the list."
                    self.tableView.reloadData()
                }
            }
        }
    }

    private func reload() {
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.sortOrder = sortOrder
        let query = searchBar.text ?? ""
        if !query.isEmpty { request.predicate = CNContact.predicateForContacts(matchingName: query) }
        var found: [CNContact] = []
        do {
            try store.enumerateContacts(with: request) { contact, _ in found.append(contact) }
            message = found.isEmpty ? "No contacts" : "\(found.count) contacts, sorted by \(sortOrder == .familyName ? "family" : "given") name"
        } catch {
            message = "Couldn't read contacts: \(error.localizedDescription)"
        }
        contacts = found
        tableView.reloadData()
    }

    private func toggleSort() {
        sortOrder = sortOrder == .givenName ? .familyName : .givenName
        reload()
    }

    private func addSample() {
        added += 1
        let contact = CNMutableContact()
        contact.givenName = "Sample"
        contact.familyName = "Person \(added)"
        contact.organizationName = "Example Co."
        contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+1 555 010\(added % 10)"))]
        contact.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "sample\(added)@example.com" as NSString)]
        let save = CNSaveRequest()
        save.add(contact, toContainerWithIdentifier: nil)
        perform(save)
    }

    private func perform(_ save: CNSaveRequest) {
        do {
            try store.execute(save)
        } catch {
            let alert = UIAlertController(title: "Couldn't save", message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
        reload()
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) { reload() }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { contacts.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { message }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "contact", for: indexPath)
        let contact = contacts[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = formatter.string(from: contact) ?? "No name"
        let phone = contact.phoneNumbers.first.map { "\(CNLabeledValue<CNPhoneNumber>.localizedString(forLabel: $0.label ?? "")): \($0.value.stringValue)" }
        content.secondaryText = phone ?? (contact.emailAddresses.first?.value as String?) ?? contact.organizationName
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, let contact = contacts[indexPath.row].mutableCopy() as? CNMutableContact else { return }
        let save = CNSaveRequest()
        save.delete(contact)
        perform(save)
    }
}

/// Builds a contact in memory and shows it the ways Contacts formats it: names in each style, a postal address and
/// a vCard, read back to check the round trip.
final class ContactCardDemoViewController: UIViewController {
    private let textView = UITextView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Contact cards"
        view.backgroundColor = .systemBackground
        textView.isEditable = false
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.frame = view.bounds
        textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(textView)
        textView.text = report()
    }

    private func report() -> String {
        let contact = CNMutableContact()
        contact.namePrefix = "Dr."
        contact.givenName = "Grace"
        contact.middleName = "Brewster"
        contact.familyName = "Hopper"
        contact.nickname = "Amazing Grace"
        contact.jobTitle = "Rear Admiral"
        contact.organizationName = "Example Navy Lab"
        contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMain, value: CNPhoneNumber(stringValue: "+1 555 0142"))]
        contact.emailAddresses = [CNLabeledValue(label: CNLabelHome, value: "grace@example.com" as NSString)]
        let address = CNMutablePostalAddress()
        address.street = "1 Example Way"
        address.city = "Arlington"
        address.state = "VA"
        address.postalCode = "22201"
        address.country = "United States"
        address.isoCountryCode = "us"
        contact.postalAddresses = [CNLabeledValue(label: CNLabelWork, value: address)]
        var birthday = DateComponents()
        birthday.year = 1906
        birthday.month = 12
        birthday.day = 9
        contact.birthday = birthday

        let east = CNMutableContact()
        east.givenName = "Hanako"
        east.familyName = "山田"

        var lines: [String] = []
        lines.append("Full name: \(CNContactFormatter.string(from: contact, style: .fullName) ?? "-")")
        lines.append("Phonetic: \(CNContactFormatter.string(from: contact, style: .phoneticFullName) ?? "(none)")")
        lines.append("Family name first for 山田: \(CNContactFormatter.string(from: east, style: .fullName) ?? "-")")
        lines.append("Name order: \(CNContactFormatter.nameOrder(for: contact) == .familyNameFirst ? "family first" : "given first")")
        lines.append("Delimiter: \"\(CNContactFormatter.delimiter(for: contact))\"")
        lines.append("")
        lines.append("Address (\(CNLabeledValue<NSString>.localizedString(forLabel: CNLabelWork))):")
        lines.append(CNPostalAddressFormatter.string(from: address, style: .mailingAddress))
        lines.append("")
        do {
            let data = try CNContactVCardSerialization.data(with: [contact])
            let card = String(decoding: data, as: UTF8.self)
            lines.append("vCard (\(data.count) bytes):")
            lines.append(card)
            let back = try CNContactVCardSerialization.contacts(with: data)
            let first = back.first
            lines.append("Read back: \(back.count) contact, \(first.map { "\($0.givenName) \($0.familyName)" } ?? "-"), "
                         + "\(first?.phoneNumbers.first?.value.stringValue ?? "no phone"), born \(first?.birthday?.year.map(String.init) ?? "-")")
        } catch {
            lines.append("vCard failed: \(error.localizedDescription)")
        }
        return lines.joined(separator: "\n")
    }
}
