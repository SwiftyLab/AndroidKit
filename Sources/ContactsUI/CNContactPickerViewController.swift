@_spi(AndroidKit) import Contacts
import UIKit
import UIKitPlatform

/// Hears what the user picked. Each method is optional; the picker dismisses itself before calling it, as on iOS.
/// Not isolated to the main actor, as on iOS, though the picker only calls it on the main thread: main-actor
/// delegates conform with `@preconcurrency`.
public protocol CNContactPickerDelegate: NSObjectProtocol {
    func contactPickerDidCancel(_ picker: CNContactPickerViewController)
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact)
    /// Called with the one contact picked when the delegate doesn't have `contactPicker(_:didSelect:)` for one
    /// contact: Android's picker picks one at a time.
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact])
    /// Called, when the delegate has neither contact method, with a property of the contact picked: the first value
    /// of the first of `displayedPropertyKeys` (phone numbers, email, postal and web addresses by default) that it has.
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty)
    /// Called with that one property when the delegate doesn't have the method for one property.
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperties: [CNContactProperty])
}

extension CNContactPickerDelegate {
    public func contactPickerDidCancel(_ picker: CNContactPickerViewController) {}
    public func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) { _PickerProbe.missing = true }
    public func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) { _PickerProbe.missing = true }
    public func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) { _PickerProbe.missing = true }
    public func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperties: [CNContactProperty]) {}
}

/// Notes whether a delegate left out `contactPicker(_:didSelect:)`. Only the main thread touches it.
enum _PickerProbe {
    nonisolated(unsafe) static var missing = false
}

/// Picks a contact with the contacts app's picker (`ACTION_PICK` on `ContactsContract.Contacts`). Present it; it
/// starts the picker, dismisses itself when the user is done, then tells its delegate. The picker lets the app read
/// the contact it hands back without a permission, but only its name: with `READ_CONTACTS` granted (see
/// `CNContactStore.requestAccess(for:completionHandler:)`) the contact also has its phone numbers, email and postal
/// addresses, web addresses, nickname and organization. Without AndroidKit's Java helpers it reports a cancel.
@preconcurrency @MainActor open class CNContactPickerViewController: UIViewController {
    open weak var delegate: (any CNContactPickerDelegate)?
    /// Kept; Android's picker shows the contacts app's own fields.
    open var displayedPropertyKeys: [String]?
    /// Kept; Android's picker can't disable contacts.
    open var predicateForEnablingContact: NSPredicate?
    /// Kept; Android's picker always picks a contact.
    open var predicateForSelectionOfContact: NSPredicate?
    open var predicateForSelectionOfProperty: NSPredicate?

    private var _started = false
    private var _finished = false

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.2)
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_started else { return }
        _started = true
        let started = SystemAppServicesOverride.current?.pickContact { [weak self] picked in
            MainActor.assumeIsolated { self?._finish(picked.map { CNContact(picked: $0) }) }
        } ?? false
        if !started { _finish(nil) }
    }

    private func _finish(_ contact: CNContact?) {
        guard !_finished else { return }
        _finished = true
        let report = { [weak self] in
            guard let self, let delegate = self.delegate else { return }
            guard let contact else {
                delegate.contactPickerDidCancel(self)
                return
            }
            _PickerProbe.missing = false
            delegate.contactPicker(self, didSelect: contact)
            guard _PickerProbe.missing else { return }
            _PickerProbe.missing = false
            delegate.contactPicker(self, didSelect: [contact])
            guard _PickerProbe.missing else { return }
            // Neither contact method: the delegate picks properties.
            _PickerProbe.missing = false
            guard let property = self._property(of: contact) else {
                delegate.contactPickerDidCancel(self)
                return
            }
            delegate.contactPicker(self, didSelect: property)
            if _PickerProbe.missing {
                _PickerProbe.missing = false
                delegate.contactPicker(self, didSelect: [property])
            }
        }
        if presentingViewController != nil {
            dismiss(animated: false, completion: report)
        } else {
            report()
        }
    }
    /// The property a property-picking delegate gets: Android's picker picks a whole contact, so the first value of
    /// the first shown key it has that `predicateForSelectionOfProperty` (when set) accepts.
    func _property(of contact: CNContact) -> CNContactProperty? {
        let keys = displayedPropertyKeys ?? [CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactPostalAddressesKey, CNContactUrlAddressesKey]
        for key in keys {
            let items: [(Any, String, String?)]
            switch key {
            case CNContactPhoneNumbersKey: items = contact.phoneNumbers.map { ($0.value, $0.identifier, $0.label) }
            case CNContactEmailAddressesKey: items = contact.emailAddresses.map { ($0.value, $0.identifier, $0.label) }
            case CNContactPostalAddressesKey: items = contact.postalAddresses.map { ($0.value, $0.identifier, $0.label) }
            case CNContactUrlAddressesKey: items = contact.urlAddresses.map { ($0.value, $0.identifier, $0.label) }
            default: continue
            }
            for (value, identifier, label) in items {
                let property = CNContactProperty(contact: contact, key: key, value: value, identifier: identifier, label: label)
                if predicateForSelectionOfProperty?.evaluate(with: property) ?? true { return property }
            }
        }
        return nil
    }
}
