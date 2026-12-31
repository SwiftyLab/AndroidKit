import UIKit

struct Booking {
    var guests: Int
    var day: String
    var time: String
}

/// A booking sheet with one detent sized to its content and a grabber. It opens on the time chosen on the studio's
/// page; guest chips and a day and time picker change the booking, and dragging the sheet down drops the changes.
final class BookingSheetViewController: UIViewController, UIPickerViewDataSource, UIPickerViewDelegate {
    static let contentHeight: CGFloat = 380
    static let detent = UISheetPresentationController.Detent.Identifier("content")

    private let studio: String
    private let times: [String]
    private let days = ["Fri 17 May", "Sat 18 May", "Sun 19 May"]
    private let confirm: (Booking) -> Void
    private var booking: Booking
    private let picker = UIPickerView()
    private var chips: [UIButton] = []

    init(studio: String, times: [String], time: String, confirm: @escaping (Booking) -> Void) {
        self.studio = studio
        self.times = times
        self.confirm = confirm
        booking = Booking(guests: 2, day: "Sat 18 May", time: time)
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
        if let sheet = sheetPresentationController {
            sheet.detents = [.custom(identifier: Self.detent) { _ in Self.contentHeight }]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 24
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        let title = WorkshopStyle.label("Book \(studio)", size: 20, weight: .bold)
        title.frame = CGRect(x: 20, y: 24, width: 320, height: 28)
        view.addSubview(title)
        let guests = WorkshopStyle.label("GUESTS", size: 13, weight: .bold, color: WorkshopStyle.muted)
        guests.frame = CGRect(x: 20, y: 60, width: 320, height: 18)
        view.addSubview(guests)
        for count in 1...6 {
            let chip = WorkshopStyle.chip("\(count)", selected: count == booking.guests)
            chip.frame = CGRect(x: 20 + CGFloat(count - 1) * 52, y: 84, width: 44, height: 36)
            chip.addAction(UIAction { [weak self] _ in self?.choose(guests: count) }, for: .touchUpInside)
            chips.append(chip)
            view.addSubview(chip)
        }
        picker.frame = CGRect(x: 10, y: 132, width: 340, height: 160)
        picker.dataSource = self
        picker.delegate = self
        view.addSubview(picker)
        picker.selectRow(days.firstIndex(of: booking.day)!, inComponent: 0, animated: false)
        picker.selectRow(times.firstIndex(of: booking.time)!, inComponent: 1, animated: false)
        let done = WorkshopStyle.primary("Confirm")
        done.frame = CGRect(x: 20, y: 308, width: 320, height: 52)
        done.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            confirm(booking)
        }, for: .touchUpInside)
        view.addSubview(done)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let window = view.window
        screen("booking-sheet") {
            let sheet = try unwrapped(sheetPresentationController)
            let bottomInset = window?.safeAreaInsets.bottom ?? 0
            // No detent chosen means the smallest; a custom detent's height leaves out the bottom safe area.
            let shown = view.convert(view.bounds, to: window)
            try check("UISheetPresentationController", sheet.selectedDetentIdentifier == nil && sheet.detents.count == 1
                      && sheet.detents[0].identifier == Self.detent && sheet.prefersGrabberVisible
                      && abs(shown.height - Self.contentHeight - bottomInset) < 1
                      && abs(shown.maxY - (window?.bounds.maxY ?? 0)) < 1)
            try check("Booking.OpensOnChosenTime", picker.selectedRow(inComponent: 1) == times.firstIndex(of: booking.time)
                      && picker.selectedRow(inComponent: 0) == 1 && booking.guests == 2 && chips[1].isSelected)
        }
    }

    private func choose(guests: Int) {
        booking.guests = guests
        for (index, chip) in chips.enumerated() { WorkshopStyle.style(chip, selected: index + 1 == guests) }
        screen("booking-guests") {
            try check("Booking.GuestChips", booking.guests == 4 && chips[3].isSelected && chips.filter(\.isSelected).count == 1)
        }
    }

    func numberOfComponents(in pickerView: UIPickerView) -> Int { 2 }

    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        component == 0 ? days.count : times.count
    }

    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        component == 0 ? days[row] : times[row]
    }

    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
        if component == 0 { booking.day = days[row] } else { booking.time = times[row] }
        screen("booking-time") {
            try check("Booking.PickerRow", component == 1 && booking.time == "16:00"
                      && pickerView.selectedRow(inComponent: 1) == row)
        }
    }
}
