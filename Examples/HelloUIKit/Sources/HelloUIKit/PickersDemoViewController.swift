import UIKit

/// Pickers and search: a search bar filtering a list of fruit (with scopes), a two-component picker view,
/// date pickers in each style and mode, and a calendar view with decorations and single-date selection,
/// in a scroll view laid out with stack views.
final class PickersDemoViewController: UIViewController, UIPickerViewDataSource, UIPickerViewDelegate,
    UISearchBarDelegate, UICalendarViewDelegate, UICalendarSelectionSingleDateDelegate {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()

    private let searchBar = UISearchBar()
    private let resultsStack = UIStackView()
    private static let fruit: [(name: String, kind: String)] = [
        ("Apple", "Tree"), ("Apricot", "Tree"), ("Banana", "Herb"), ("Blueberry", "Bush"), ("Cherry", "Tree"),
        ("Grape", "Vine"), ("Kiwi", "Vine"), ("Lemon", "Tree"), ("Mango", "Tree"), ("Raspberry", "Bush"),
        ("Strawberry", "Herb"), ("Watermelon", "Vine"),
    ]
    private static let scopes = ["All", "Tree", "Bush", "Vine"]

    private let picker = UIPickerView()
    private let pickerLabel = UILabel()
    private static let sizes = ["Small", "Medium", "Large", "Extra large"]
    private static let colors = ["Red", "Orange", "Yellow", "Green", "Blue", "Indigo", "Violet"]

    private let calendarView = UICalendarView()
    private let calendarLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Pickers"
        view.backgroundColor = .systemGroupedBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
        ])

        addSearchSection()
        addPickerSection()
        addDatePickerSection()
        addCalendarSection()
    }

    // MARK: Sections

    private func header(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text.uppercased()
        // Read (and found by search) as written, not spelled out in capitals.
        label.accessibilityLabel = text
        label.accessibilityTraits = .header
        label.font = .systemFont(ofSize: 13)
        label.textColor = .secondaryLabel
        return label
    }

    /// A rounded card holding views stacked vertically.
    private func card(_ views: [UIView], spacing: CGFloat = 8) -> UIView {
        let card = UIView()
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 10
        let inner = UIStackView(arrangedSubviews: views)
        inner.axis = .vertical
        inner.spacing = spacing
        inner.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
            inner.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8),
            inner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
            inner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
        ])
        return card
    }

    private func addSearchSection() {
        searchBar.placeholder = "Search fruit"
        searchBar.searchBarStyle = .minimal
        searchBar.scopeButtonTitles = Self.scopes
        searchBar.showsScopeBar = true
        searchBar.delegate = self
        resultsStack.axis = .vertical
        resultsStack.spacing = 6
        stack.addArrangedSubview(header("Search bar"))
        stack.addArrangedSubview(card([searchBar, resultsStack]))
        updateResults()
    }

    private func addPickerSection() {
        picker.dataSource = self
        picker.delegate = self
        picker.selectRow(1, inComponent: 0, animated: false)
        picker.selectRow(4, inComponent: 1, animated: false)
        pickerLabel.font = .systemFont(ofSize: 15)
        pickerLabel.textColor = .secondaryLabel
        pickerLabel.textAlignment = .center
        stack.addArrangedSubview(header("Picker view"))
        stack.addArrangedSubview(card([picker, pickerLabel]))
        updatePickerLabel()
    }

    private func addDatePickerSection() {
        stack.addArrangedSubview(header("Date pickers"))
        let examples: [(String, UIDatePicker.Mode, UIDatePickerStyle)] = [
            ("Compact date and time", .dateAndTime, .compact),
            ("Compact date", .date, .compact),
            ("Compact time", .time, .compact),
            ("Inline date and time", .dateAndTime, .inline),
            ("Wheels: time", .time, .wheels),
            ("Wheels: date", .date, .wheels),
            ("Wheels: date and time", .dateAndTime, .wheels),
            ("Wheels: year and month", .yearAndMonth, .wheels),
            ("Countdown timer", .countDownTimer, .wheels),
        ]
        for (title, mode, style) in examples {
            let datePicker = UIDatePicker()
            datePicker.datePickerMode = mode
            datePicker.preferredDatePickerStyle = style
            if mode == .countDownTimer { datePicker.countDownDuration = 90 * 60 }
            if mode == .time && style == .wheels { datePicker.minuteInterval = 5 }
            let titleLabel = UILabel()
            titleLabel.text = title
            titleLabel.font = .systemFont(ofSize: 17)
            let valueLabel = UILabel()
            valueLabel.font = .systemFont(ofSize: 13)
            valueLabel.textColor = .secondaryLabel
            valueLabel.numberOfLines = 0
            let update = { [weak datePicker, weak valueLabel] in
                guard let datePicker else { return }
                if datePicker.datePickerMode == .countDownTimer {
                    valueLabel?.text = "countDownDuration: \(Int(datePicker.countDownDuration / 60)) min"
                } else {
                    valueLabel?.text = "date: " + DateFormatter.localizedString(from: datePicker.date, dateStyle: .medium, timeStyle: .short)
                }
            }
            datePicker.addAction(UIAction { _ in update() }, for: .valueChanged)
            update()
            if style == .compact {
                // Compact pickers sit at the end of a row, as in Settings.
                let row = UIStackView(arrangedSubviews: [titleLabel, datePicker])
                row.alignment = .center
                row.spacing = 8
                titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
                // The title wraps rather than pushing the pills off the card.
                titleLabel.numberOfLines = 0
                titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                datePicker.setContentHuggingPriority(.required, for: .horizontal)
                stack.addArrangedSubview(card([row, valueLabel]))
            } else {
                stack.addArrangedSubview(card([titleLabel, datePicker, valueLabel]))
            }
        }
    }

    private func addCalendarSection() {
        calendarView.delegate = self
        calendarView.selectionBehavior = UICalendarSelectionSingleDate(delegate: self)
        calendarView.tintColor = .systemPink
        calendarLabel.font = .systemFont(ofSize: 15)
        calendarLabel.textColor = .secondaryLabel
        calendarLabel.text = "Days with a dot have events; the 1st, 15th and weekends of next month have a custom badge."
        calendarLabel.numberOfLines = 0
        stack.addArrangedSubview(header("Calendar view"))
        stack.addArrangedSubview(card([calendarView, calendarLabel]))
    }

    // MARK: Search

    private func updateResults() {
        let query = (searchBar.text ?? "").lowercased()
        let scope = Self.scopes[max(0, min(searchBar.selectedScopeButtonIndex, Self.scopes.count - 1))]
        let matches = Self.fruit.filter { item in
            (scope == "All" || item.kind == scope) && (query.isEmpty || item.name.lowercased().contains(query))
        }
        for v in resultsStack.arrangedSubviews { v.removeFromSuperview() }
        for item in matches {
            let label = UILabel()
            label.text = "\(item.name)  ·  \(item.kind)"
            label.font = .systemFont(ofSize: 17)
            resultsStack.addArrangedSubview(label)
        }
        if matches.isEmpty {
            let label = UILabel()
            label.text = "No results"
            label.textColor = .secondaryLabel
            resultsStack.addArrangedSubview(label)
        }
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) { updateResults() }

    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) { searchBar.setShowsCancelButton(true, animated: true) }

    func searchBarTextDidEndEditing(_ searchBar: UISearchBar) { searchBar.setShowsCancelButton(false, animated: true) }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) { searchBar.resignFirstResponder() }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        searchBar.text = nil
        searchBar.resignFirstResponder()
        updateResults()
    }

    func searchBar(_ searchBar: UISearchBar, selectedScopeButtonIndexDidChange selectedScope: Int) { updateResults() }

    // MARK: Picker view

    func numberOfComponents(in pickerView: UIPickerView) -> Int { 2 }

    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        component == 0 ? Self.sizes.count : Self.colors.count
    }

    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        component == 0 ? Self.sizes[row] : Self.colors[row]
    }

    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) { updatePickerLabel() }

    private func updatePickerLabel() {
        let size = Self.sizes[picker.selectedRow(inComponent: 0)]
        let color = Self.colors[picker.selectedRow(inComponent: 1)]
        pickerLabel.text = "Selected: \(size), \(color)"
    }

    // MARK: Calendar view

    func calendarView(_ calendarView: UICalendarView, decorationFor dateComponents: DateComponents) -> UICalendarView.Decoration? {
        guard let day = dateComponents.day, let month = dateComponents.month else { return nil }
        let current = Calendar.current.component(.month, from: Date())
        if month == current, day % 4 == 0 { return .default(color: .systemPink) }
        if month == current % 12 + 1 {
            let date = dateComponents.date ?? Calendar.current.date(from: dateComponents)
            let weekend = date.map { Calendar.current.isDateInWeekend($0) } ?? false
            if day == 1 || day == 15 || weekend {
                return .customView {
                    let badge = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 5))
                    badge.backgroundColor = .systemOrange
                    badge.layer.cornerRadius = 2.5
                    return badge
                }
            }
        }
        return nil
    }

    func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
        guard let dateComponents, let date = Calendar.current.date(from: dateComponents) else { return }
        calendarLabel.text = "Selected: " + DateFormatter.localizedString(from: date, dateStyle: .full, timeStyle: .none)
    }
}
