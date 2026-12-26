import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// The system font picker: the font families the app can use (the system's and the app's own), each shown in
// its own typeface, with a search field. Picking one sets `selectedFontDescriptor` and tells the delegate; the
// app dismisses the picker. Languages filters can't be applied (Android doesn't say which scripts a font
// covers), so every family is listed whatever `filteredLanguagesPredicate` or `languageFilter` say.

@preconcurrency @MainActor open class UIFontPickerViewController: UIViewController {
    private let _configuration: UIFontPickerViewController.Configuration
    open var configuration: UIFontPickerViewController.Configuration { _configuration }
    open weak var delegate: (any UIFontPickerViewControllerDelegate)?
    open var selectedFontDescriptor: UIFontDescriptor? {
        didSet { if isViewLoaded { table.reloadData() } }
    }

    private let table = UITableView(frame: .zero, style: .plain)
    private let search = UISearchBar()
    private let header = UIView()
    private let titleLabel = UILabel()
    private let cancelButton = UIButton(type: .system)
    /// Rows: a family, or one of its faces when the configuration includes faces.
    private var rows: [(family: String, face: String?)] = []
    private var query = ""

    public init(configuration: UIFontPickerViewController.Configuration) {
        _configuration = configuration.copy() as? UIFontPickerViewController.Configuration ?? configuration
        super.init(nibName: nil, bundle: nil)
        title = "Fonts"
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        _configuration = UIFontPickerViewController.Configuration()
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        title = "Fonts"
    }

    public required init?(coder: NSCoder) {
        _configuration = UIFontPickerViewController.Configuration()
        super.init(coder: coder)
        title = "Fonts"
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        titleLabel.text = title
        titleLabel.font = .boldSystemFont(ofSize: 17)
        titleLabel.textAlignment = .center
        cancelButton.setTitle("Cancel", for: .normal)
        cancelButton.addAction(UIAction { [weak self] _ in self?._cancel() }, for: .touchUpInside)
        header.addSubview(titleLabel)
        header.addSubview(cancelButton)
        view.addSubview(header)
        search.placeholder = "Search"
        search.searchBarStyle = .minimal
        search.delegate = self
        view.addSubview(search)
        table.dataSource = self
        table.delegate = self
        table.rowHeight = 48
        table.register(UITableViewCell.self, forCellReuseIdentifier: "font")
        view.addSubview(table)
        reload()
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        // In a navigation controller its bar has the title; on its own the picker shows its own header.
        let ownHeader = navigationController == nil
        header.isHidden = !ownHeader
        var y = view.safeAreaInsets.top
        if ownHeader {
            header.frame = CGRect(x: 0, y: y, width: b.width, height: 52)
            titleLabel.frame = header.bounds.insetBy(dx: 90, dy: 0)
            let w = cancelButton.sizeThatFits(header.bounds.size).width
            cancelButton.frame = CGRect(x: 16, y: 0, width: w, height: 52)
            y += 52
        }
        let searchHeight = max(44, traitCollection.theme._control(\.searchBar).fieldHeight)
        search.frame = CGRect(x: 8, y: y, width: b.width - 16, height: searchHeight)
        y += searchHeight + 4
        table.frame = CGRect(x: 0, y: y, width: b.width, height: b.height - y)
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if navigationController != nil, navigationItem.leftBarButtonItem == nil {
            navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?._cancel() })
        }
    }

    private func _cancel() {
        delegate?.fontPickerViewControllerDidCancel(self)
    }

    /// The families the configuration lets through, by name.
    static func families(for configuration: UIFontPickerViewController.Configuration) -> [String] {
        let traits = configuration.filteredTraits
        return UIFont.familyNames.filter { family in
            guard !traits.isEmpty else { return true }
            let descriptor = UIFontDescriptor(fontAttributes: [.family: family])
            return descriptor.symbolicTraits.contains(traits)
        }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private func reload() {
        let families = Self.families(for: configuration).filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
        rows = []
        for family in families {
            if configuration.includeFaces {
                for face in UIFont.fontNames(forFamilyName: family) { rows.append((family, face)) }
            } else {
                rows.append((family, nil))
            }
        }
        table.reloadData()
    }

    fileprivate func descriptor(for row: (family: String, face: String?)) -> UIFontDescriptor {
        if let face = row.face { return UIFontDescriptor(fontAttributes: [.family: row.family, .name: face]) }
        return UIFontDescriptor(fontAttributes: [.family: row.family])
    }

    fileprivate func isSelected(_ row: (family: String, face: String?)) -> Bool {
        guard let selected = selectedFontDescriptor else { return false }
        if let face = row.face { return selected.postscriptName == face }
        return (selected.object(forKey: .family) as? String) == row.family
    }

    // MARK: @generated stubs begin UIFontPickerViewController
    // MARK: @generated stubs end
}

extension UIFontPickerViewController: UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "font", for: indexPath)
        let row = rows[indexPath.row]
        let name = row.face.map { face in
            let style = face.hasPrefix(row.family + "-") ? String(face.dropFirst(row.family.count + 1)) : face
            return row.family + " " + style
        } ?? row.family
        cell.textLabel?.text = name
        cell.textLabel?.font = configuration.displayUsingSystemFont
            ? .systemFont(ofSize: 17)
            : (UIFont(name: row.face ?? row.family, size: 17) ?? .systemFont(ofSize: 17))
        cell.accessoryType = isSelected(row) ? .checkmark : .none
        return cell
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        selectedFontDescriptor = descriptor(for: rows[indexPath.row])
        delegate?.fontPickerViewControllerDidPickFont(self)
    }

    public func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        query = searchText.trimmingCharacters(in: .whitespaces)
        reload()
    }

    /// Picks the row at an index, as a tap would (for tests).
    func _pick(row: Int) {
        guard rows.indices.contains(row) else { return }
        selectedFontDescriptor = descriptor(for: rows[row])
        delegate?.fontPickerViewControllerDidPickFont(self)
    }

    var _rowTitles: [String] { rows.map { $0.face ?? $0.family } }
    func _search(_ text: String) { query = text; reload() }
}

extension UIFontPickerViewController {
    /// What the font picker lists and how.
    @preconcurrency @MainActor open class Configuration: NSObject, NSCopying {
        /// Shows every name in the system font rather than in its own typeface.
        open var displayUsingSystemFont = false
        /// Lists each family's faces rather than just the families.
        open var includeFaces = false
        /// Lists only the families with these traits (e.g. `.traitMonoSpace`).
        open var filteredTraits: UIFontDescriptor.SymbolicTraits = []
        /// Not applied: Android doesn't say which languages a font supports.
        open var filteredLanguagesPredicate: NSPredicate?
        /// Not applied: Android doesn't say which languages a font supports.
        @preconcurrency @MainActor public var languageFilter: Predicate<[String]>?

        public override init() { super.init() }

        /// A predicate over a font's languages that passes fonts supporting any of these languages.
        @discardableResult open class func filterPredicate(forFilteredLanguages filteredLanguages: [String]) -> NSPredicate? {
            guard !filteredLanguages.isEmpty else { return nil }
            return NSPredicate { object, _ in
                guard let languages = object as? [String] else { return false }
                return languages.contains { filteredLanguages.contains($0) }
            }
        }

        nonisolated public func copy(with zone: NSZone? = nil) -> Any {
            MainActor.assumeIsolated {
                let copy = Configuration()
                copy.displayUsingSystemFont = displayUsingSystemFont
                copy.includeFaces = includeFaces
                copy.filteredTraits = filteredTraits
                copy.filteredLanguagesPredicate = filteredLanguagesPredicate
                copy.languageFilter = languageFilter
                return copy
            }
        }

        // MARK: @generated stubs begin UIFontPickerViewController.Configuration
        // MARK: @generated stubs end
    }
}
