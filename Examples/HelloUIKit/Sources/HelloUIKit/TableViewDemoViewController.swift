import UIKit

/// A table (grouped or plain): a profile section of subtitle cells, a text field in a cell, settings in
/// value1 cells with disclosure indicators, a single-choice section with checkmarks, and 250 plain rows that
/// scroll through reused cells. The table ends above the keyboard (`keyboardLayoutGuide`). The title counts
/// the cells made so far, which stays near a screenful however far you scroll.
final class TableViewDemoViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let tableView: UITableView
    private var choice = 1
    private var shownCount = -1

    private enum Section: Int, CaseIterable { case profile, nickname, settings, choice, many }
    private var nickname = ""

    private static let profile: [(String, String, UIColor)] = [
        ("Ada Lovelace", "Analyst", .systemPurple), ("Grace Hopper", "Compiler author", .systemBlue),
        ("Alan Turing", "Codebreaker", .systemGreen),
    ]
    private static let settings: [(String, String)] = [("Wi-Fi", "Home"), ("Bluetooth", "On"), ("Language", "English"), ("Storage", "12 GB free")]
    private static let choices = ["Small", "Medium", "Large", "Extra large"]
    private static let manyCount = 250

    init(style: UITableView.Style = .grouped) {
        tableView = UITableView(frame: .zero, style: style)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        // Only one table demo is open at a time, so the count starts again for each.
        CountingCell.made = 0
        tableView.register(CountingCell.self, forCellReuseIdentifier: "row")
        tableView.dataSource = self
        tableView.delegate = self
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        // Rows scroll above the keyboard while it shows.
        view.keyboardLayoutGuide.usesBottomSafeArea = false
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
        ])
        updateTitle()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // The first cells are made in the table's first layout, which may come after this.
        DispatchQueue.main.async { self.updateTitle() }
    }

    private func updateTitle() {
        guard CountingCell.made != shownCount else { return }
        shownCount = CountingCell.made
        title = "Table: \(shownCount) cells"
    }

    // MARK: Data source

    func numberOfSections(in tableView: UITableView) -> Int { Section.allCases.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section)! {
        case .profile: return Self.profile.count
        case .nickname: return 1
        case .settings: return Self.settings.count
        case .choice: return Self.choices.count
        case .many: return Self.manyCount
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch Section(rawValue: section)! {
        case .profile: return "Profile"
        case .nickname: return "Nickname"
        case .settings: return "Settings"
        case .choice: return "Size"
        case .many: return "\(Self.manyCount) rows"
        }
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch Section(rawValue: section)! {
        case .nickname: return nickname.isEmpty ? "Tapping the field edits it without selecting the row." : "Hello, \(nickname)!"
        case .choice: return "Pick one. The checkmark moves to the row you tap."
        case .many: return "Only the rows on screen have cells; the rest are reused as you scroll."
        default: return nil
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch Section(rawValue: indexPath.section)! {
        case .profile:
            let cell = tableView.dequeueReusableCell(withIdentifier: "subtitle") ?? CountingCell(style: .subtitle, reuseIdentifier: "subtitle")
            let (name, role, color) = Self.profile[indexPath.row]
            cell.textLabel?.text = name
            cell.detailTextLabel?.text = role
            cell.imageView?.image = Self.dot(color)
            return cell
        case .nickname:
            let cell = tableView.dequeueReusableCell(withIdentifier: "field") as? FieldCell ?? FieldCell(style: .default, reuseIdentifier: "field")
            cell.field.text = nickname
            cell.onChange = { [weak self, weak tableView] text in
                self?.nickname = text
                // The footer greets the nickname.
                tableView?.footerView(forSection: Section.nickname.rawValue)?.textLabel?.text =
                    text.isEmpty ? "Tapping the field edits it without selecting the row." : "Hello, \(text)!"
            }
            return cell
        case .settings:
            let cell = tableView.dequeueReusableCell(withIdentifier: "value1") ?? CountingCell(style: .value1, reuseIdentifier: "value1")
            cell.textLabel?.text = Self.settings[indexPath.row].0
            cell.detailTextLabel?.text = Self.settings[indexPath.row].1
            cell.accessoryType = .disclosureIndicator
            return cell
        case .choice:
            let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
            var content = cell.defaultContentConfiguration()
            content.text = Self.choices[indexPath.row]
            cell.contentConfiguration = content
            cell.accessoryType = indexPath.row == choice ? .checkmark : .none
            return cell
        case .many:
            let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
            var content = cell.defaultContentConfiguration()
            content.text = "Row \(indexPath.row + 1)"
            content.secondaryText = indexPath.row % 5 == 0 ? "Every fifth row has a second line" : nil
            cell.contentConfiguration = content
            cell.accessoryType = .none
            return cell
        }
    }

    // MARK: Delegate

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard Section(rawValue: indexPath.section) == .choice, indexPath.row != choice else { return }
        let old = IndexPath(row: choice, section: indexPath.section)
        choice = indexPath.row
        tableView.cellForRow(at: old)?.accessoryType = .none
        tableView.cellForRow(at: indexPath)?.accessoryType = .checkmark
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { updateTitle() }

    // MARK: Images

    private static func dot(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { context in
            color.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 32, height: 32))
        }
    }
}

/// A cell holding a text field that fills it.
private final class FieldCell: UITableViewCell, UITextFieldDelegate {
    let field = UITextField()
    var onChange: ((String) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .default, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        field.placeholder = "Your nickname"
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.clearButtonMode = .whileEditing
        field.returnKeyType = .done
        field.delegate = self
        field.addAction(UIAction { [weak self] _ in self?.onChange?(self?.field.text ?? "") }, for: .editingChanged)
        field.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            field.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            field.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            field.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 32),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

/// A cell that counts how many of its kind the open table demo has made.
private final class CountingCell: UITableViewCell {
    static var made = 0

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        Self.made += 1
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
