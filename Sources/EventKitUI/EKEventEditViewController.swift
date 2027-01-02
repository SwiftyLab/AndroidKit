@_spi(AndroidKit) import EventKit
import UIKit
import UIKitPlatform

/// How the event editor ended.
public enum EKEventEditViewAction: Int, Sendable {
    case canceled = 0
    case saved = 1
    case deleted = 2

    /// The same as `canceled`.
    public static var cancelled: EKEventEditViewAction { .canceled }
}

/// Hears how the event editor ended; dismiss the editor from it. Not isolated to the main actor, as on iOS, though
/// the editor only calls it on the main thread: main-actor delegates conform with `@preconcurrency`.
public protocol EKEventEditViewDelegate: NSObjectProtocol {
    func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction)
    /// The calendar a new event goes to when it has none. Optional: without it the event gets the store's default.
    func eventEditViewControllerDefaultCalendar(forNewEvents controller: EKEventEditViewController) -> EKCalendar
}

extension EKEventEditViewDelegate {
    public func eventEditViewControllerDefaultCalendar(forNewEvents controller: EKEventEditViewController) -> EKCalendar {
        _DefaultCalendarProbe.missing = true
        return EKCalendar(_info: CalendarInfo(identifier: "", title: ""), eventStore: controller.eventStore ?? EKEventStore())
    }
}

/// Notes whether a delegate left out `eventEditViewControllerDefaultCalendar(forNewEvents:)`. Only the main thread
/// touches it.
enum _DefaultCalendarProbe {
    nonisolated(unsafe) static var missing = false
}

/// Edits a new event in the calendar app's editor (`ACTION_INSERT` on `CalendarContract.Events`, with the event's
/// title, times, location, and notes and URL as the description). Present it as on iOS: it stands, transparent,
/// over the presenter while the editor is up, and tells its delegate when the user comes back; the delegate
/// dismisses it. Calendar apps don't report whether they saved, so with `READ_CALENDAR` granted the controller
/// looks for an event the editor added: `.saved` when there is one (the event then has its identifier), else
/// `.canceled`. Without the permission it can't tell and reports `.saved`. A new event without a calendar gets the
/// delegate's `eventEditViewControllerDefaultCalendar(forNewEvents:)`, which goes to the editor as its calendar. An event the editor saved is in the
/// calendar already, so `EKEventStore.save` does nothing for it. Without AndroidKit's Java helpers it reports
/// `.canceled`. Existing events can't be edited, or deleted from here.
@preconcurrency @MainActor open class EKEventEditViewController: UINavigationController {
    open weak var editViewDelegate: (any EKEventEditViewDelegate)?
    /// The store the event is saved with.
    open var eventStore: EKEventStore! = EKEventStore()
    /// The event to edit; a new one when nil as the editor appears.
    open var event: EKEvent?

    private var _started = false
    private var _finished = false

    public init() {
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    public required init?(coder aDecoder: NSCoder) { super.init(coder: aDecoder) }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.2)
        setNavigationBarHidden(true, animated: false)
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_started else { return }
        _started = true
        let isNew = self.event == nil || self.event?.eventIdentifier == nil
        let event = self.event ?? EKEvent(eventStore: eventStore ?? EKEventStore())
        self.event = event
        if isNew, event.calendar == nil, let delegate = editViewDelegate {
            _DefaultCalendarProbe.missing = false
            let calendar = delegate.eventEditViewControllerDefaultCalendar(forNewEvents: self)
            if !_DefaultCalendarProbe.missing { event.calendar = calendar }
            _DefaultCalendarProbe.missing = false
        }
        if event.startDate == nil { event.startDate = Date() }
        if event.endDate == nil { event.endDate = event.startDate.addingTimeInterval(60 * 60) }
        let started = SystemAppServicesOverride.current?.editEvent(event._draft) { [weak self] outcome in
            MainActor.assumeIsolated { self?._finish(outcome) }
        } ?? false
        if !started { _finish(.cancelled) }
    }

    /// Ends editing as a cancel. The calendar app's editor stays up if it is; the delegate hears `.canceled`.
    open func cancelEditing() {
        _finish(.cancelled)
    }

    private func _finish(_ outcome: CalendarEditOutcome) {
        guard !_finished else { return }
        _finished = true
        let action: EKEventEditViewAction
        switch outcome {
        case .saved(let identifier):
            event?._savedInSystemEditor(identifier: identifier)
            action = .saved
        case .unknown:
            event?._savedInSystemEditor(identifier: nil)
            action = .saved
        case .cancelled:
            action = .canceled
        }
        if let delegate = editViewDelegate {
            delegate.eventEditViewController(self, didCompleteWith: action)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        }
    }
}
