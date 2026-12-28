import PassKit
import UIKit

@MainActor
func showUIKitControls(in window: UIWindow, done: @escaping () -> Void) {
    let controller = WorkshopControls()
    controller.done = done
    window.rootViewController = controller
}

/// Four pages controlled by the emulator. Each Next action checks the changes delivered by earlier touches.
private final class WorkshopControls: UIViewController, UICalendarSelectionSingleDateDelegate,
                                      UIPickerViewDelegate, UIPickerViewDataSource, UISearchBarDelegate {
    var done: (() -> Void)?
    private var lastSearch: String?
    private var selectedDay: Int?
    private var selectedRow: Int?
    private let sessions = ["Morning", "Afternoon", "Evening"]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        studio()
    }

    private func page(_ title: String) {
        view.subviews.forEach { $0.removeFromSuperview() }
        let label = UILabel(frame: CGRect(x: 22, y: 36, width: 316, height: 34))
        label.font = .boldSystemFont(ofSize: 22)
        label.text = title
        view.addSubview(label)
    }

    private func place(_ control: UIView, _ y: CGFloat, height: CGFloat = 44, x: CGFloat = 20, width: CGFloat = 320) {
        control.frame = CGRect(x: x, y: y - height / 2, width: width, height: height)
        view.addSubview(control)
    }

    private func label(_ title: String, _ y: CGFloat) {
        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 16, weight: .medium)
        place(label, y, width: 170)
    }

    private func next(_ screen: String, _ action: @escaping () throws -> Void) {
        var config = UIButton.Configuration.filled()
        config.title = "Continue"
        let button = UIButton(configuration: config)
        button.addAction(UIAction { event in
            do {
                if screen == "studio" {
                    let sender = event.sender as? UIButton
                    try check("UIButton", sender?.configuration?.title == "Continue" && sender?.window != nil)
                }
                try action()
            } catch { report("FAIL \(screen) \(error)") }
        }, for: .primaryActionTriggered)
        place(button, 550, height: 50)
        report("screen \(screen)")
    }

    private func studio() {
        page("Set up the studio")
        label("Include materials", 116)
        let toggle = UISwitch()
        place(toggle, 116, height: 32, x: 268, width: 52)
        let count = UIStepper()
        count.minimumValue = 1
        count.maximumValue = 5
        count.stepValue = 2
        count.autorepeat = false
        label("Places", 180)
        place(count, 180, height: 40, x: 232, width: 100)
        let slider = UISlider()
        slider.value = 0.5
        slider.isContinuous = false
        place(slider, 250)
        let progress = UIProgressView(progressViewStyle: .default)
        progress.progress = slider.value
        place(progress, 280, height: 6)
        let finish = UISegmentedControl(items: ["Clear", "Blue", "Green"])
        finish.selectedSegmentIndex = 0
        place(finish, 315, height: 40)
        let well = UIColorWell()
        well.title = "Glaze"
        well.selectedColor = .clear
        place(well, 390, height: 36, x: 24, width: 36)
        let pages = UIPageControl()
        pages.numberOfPages = 4
        place(pages, 390, x: 92, width: 176)
        let spinner = UIActivityIndicatorView(style: .medium)
        place(spinner, 390, x: 280, width: 44)

        let apply = UIControl()
        apply.backgroundColor = .secondarySystemBackground
        apply.layer.cornerRadius = 12
        place(apply, 456)
        let title = UILabel(frame: apply.bounds)
        title.textAlignment = .center
        title.text = "Apply changes"
        apply.addSubview(title)

        var changes: [String] = []
        toggle.addAction(UIAction { _ in
            changes.append("materials")
            spinner.startAnimating()
        }, for: .valueChanged)
        count.addAction(UIAction { _ in changes.append("places") }, for: .valueChanged)
        slider.addAction(UIAction { action in
            changes.append("slider")
            progress.setProgress((action.sender as? UISlider)?.value ?? 0, animated: false)
        }, for: .valueChanged)
        finish.addAction(UIAction { action in
            changes.append("finish")
            well.selectedColor = (action.sender as? UISegmentedControl)?.selectedSegmentIndex == 2 ? .green : .blue
        }, for: .valueChanged)
        pages.addAction(UIAction { _ in changes.append("page") }, for: .valueChanged)
        var sawSpinner = false
        apply.addAction(UIAction { _ in
            changes.append("apply")
            sawSpinner = spinner.isAnimating && !spinner.isHidden
            spinner.stopAnimating()
            title.text = "Applied"
        }, for: .touchUpInside)
        next("studio") { [weak self] in
            try check("UISwitch", toggle.isOn && changes.contains("materials"))
            try check("UIStepper", count.value == 3 && changes.contains("places"))
            try check("UISlider", slider.value > 0.8 && changes.filter { $0 == "slider" }.count == 1)
            try check("UIProgressView", progress.progress == slider.value)
            try check("UISegmentedControl", finish.selectedSegmentIndex == 2 && changes.contains("finish"))
            try check("UIColorWell", well.selectedColor == .green && well.accessibilityLabel == "Glaze")
            try check("UIPageControl", pages.currentPage == 1 && changes.contains("page"))
            try check("UIActivityIndicatorView", sawSpinner && !spinner.isAnimating && spinner.isHidden)
            try check("UIControl", changes == ["materials", "places", "slider", "finish", "page", "apply"])
            self?.schedule()
        }
    }

    private func schedule() {
        page("Choose a session")
        let calendar = UICalendarView()
        calendar.calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)
        // Keep the system's highlight for today out of the reference month.
        calendar.setVisibleDateComponents(DateComponents(year: 2010, month: 1), animated: false)
        let selection = UICalendarSelectionSingleDate(delegate: self)
        calendar.selectionBehavior = selection
        place(calendar, 248, height: 360)
        let picker = UIPickerView()
        picker.dataSource = self
        picker.delegate = self
        place(picker, 472, height: 106)
        picker.selectRow(0, inComponent: 0, animated: false)
        next("calendar") { [weak self] in
            try check("UICalendarView", self?.selectedDay == 13 && selection.selectedDate?.day == 13
                      && calendar.visibleDateComponents.month == 1)
            try check("UIPickerView", self?.selectedRow == 1 && picker.selectedRow(inComponent: 0) == 1
                      && picker.numberOfRows(inComponent: 0) == 3)
            self?.editor()
        }
    }

    func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
        selectedDay = dateComponents?.day
        report("screen day")
    }

    func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }
    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { sessions.count }
    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? { sessions[row] }

    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
        selectedRow = row
        report("screen wheel")
    }

    private func editor() {
        page("Session details")
        let timer = UIDatePicker()
        timer.datePickerMode = .countDownTimer
        timer.preferredDatePickerStyle = .wheels
        timer.minuteInterval = 5
        timer.countDownDuration = 3600 + 15 * 60
        place(timer, 112, height: 96)
        let search = UISearchBar()
        search.delegate = self
        place(search, 202, height: 64)
        let token = UISearchToken(icon: nil, text: "Studio")
        let field = UITextField()
        field.borderStyle = .roundedRect
        field.placeholder = "Host"
        place(field, 275, height: 52)
        let notes = UITextView()
        notes.font = .systemFont(ofSize: 16)
        notes.text = "Bring an apron\nDesk 2"
        notes.backgroundColor = .secondarySystemBackground
        notes.layer.cornerRadius = 12
        place(notes, 368, height: 90)
        // Exercise the paste control's type filtering without reading or replacing the device clipboard.
        let config = UIPasteControl.Configuration()
        config.displayMode = .labelOnly
        let paste = UIPasteControl(configuration: config)
        field.pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: ["example.workshop-ticket"])
        paste.target = field
        place(paste, 464, x: 118, width: 124)

        // Drive text input from the wheel's value change, without depending on a particular Android IME.
        var edits = 0
        field.addAction(UIAction { _ in edits += 1 }, for: .editingChanged)
        timer.addAction(UIAction { _ in
            search.searchTextField.insertToken(token, at: 0)
            search.searchTextField.insertText("Ceramics")
            field.insertText("Ray")
            field.deleteBackward()
            field.insertText("e")
            notes.selectedRange = NSRange(location: 20, length: 1)
            notes.insertText("3")
            report("screen duration")
        }, for: .valueChanged)
        next("editor") { [weak self] in
            try check("UIDatePicker", timer.countDownDuration == 4800 && timer.datePickerStyle == .wheels)
            try check("UISearchTextField", search.searchTextField.tokens.first === token
                      && search.searchTextField.text(in: search.searchTextField.textualRange) == "Ceramics")
            try check("UISearchBar", self?.lastSearch == "Ceramics" && search.text == "Ceramics")
            try check("UITextField", field.text == "Rae" && edits == 3)
            try check("UITextView", notes.text == "Bring an apron\nDesk 3" && notes.selectedRange.location == 21)
            try check("UIPasteControl", paste.target === field && !paste.isEnabled)
            self?.passes()
        }
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        lastSearch = searchText
    }

    private func passes() {
        page("Workshop passes")
        let identity = PKIdentityButton(label: .verifyAge, style: .blackOutline)
        let payment = PKPaymentButton(paymentButtonType: .book, paymentButtonStyle: .black)
        let wallet = PKAddPassButton(addPassButtonStyle: .black)
        place(identity, 100)
        place(payment, 163)
        place(wallet, 226)
        // Only observe button events. No provider, purchase or identity request is launched.
        var actions: [String] = []
        identity.addAction(UIAction { _ in actions.append("verify") }, for: .touchUpInside)
        payment.addAction(UIAction { _ in actions.append("book") }, for: .touchUpInside)
        wallet.addAction(UIAction { _ in actions.append("add") }, for: .touchUpInside)

        let list = UIScrollView()
        place(list, 430, height: 336)
        list.alwaysBounceVertical = true
        list.contentSize = CGSize(width: 320, height: 450)
        list.backgroundColor = .secondarySystemBackground
        let hint = UILabel(frame: CGRect(x: 0, y: 12, width: 320, height: 48))
        hint.text = "Pull down to refresh"
        hint.textAlignment = .center
        list.addSubview(hint)
        let refresh = UIRefreshControl()
        list.refreshControl = refresh
        var pulled = false
        refresh.addAction(UIAction { action in
            pulled = (action.sender as? UIRefreshControl)?.isRefreshing == true
            hint.text = "Updated"
            report("screen refreshed")
        }, for: .valueChanged)
        next("passes") { [weak self] in
            try check("PKIdentityButton", actions.first == "verify" && identity.accessibilityTraits.contains(.button))
            try check("PKPaymentButton", actions.contains("book") && payment.paymentButtonType == .book)
            try check("PKAddPassButton", actions == ["verify", "book", "add"] && wallet.addPassButtonStyle == .black)
            refresh.endRefreshing()
            try check("UIRefreshControl", pulled && !refresh.isRefreshing && list.refreshControl === refresh)
            self?.done?()
        }
    }
}
