import Intents
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var intents: [FrameworkDemo] {
        [
            FrameworkDemo(
                title: "Send a message intent",
                subtitle: "INSendMessageIntent through a handler: resolve, handle, parameters",
                make: { IntentsMessageDemoViewController() }
            ),
            FrameworkDemo(
                title: "Ride and payment values",
                subtitle: "INRideCompletionStatus, INPriceRange, INCurrencyAmount equality",
                make: { IntentsRideDemoViewController() }
            ),
            FrameworkDemo(
                title: "Workouts, shortcuts and Siri",
                subtitle: "INStartWorkoutIntent, INShortcut, Siri authorization request",
                make: { IntentsWorkoutDemoViewController() }
            ),
            FrameworkDemo(
                title: "Focus status",
                subtitle: "INFocusStatusCenter: authorization and whether notifications are silenced",
                make: { IntentsFocusDemoViewController() }
            ),
        ]
    }
}

/// A screen of controls above a monospaced log, shared by the Intents demos.
class IntentsDemoBaseViewController: UIViewController {
    let stack = UIStackView()
    let output = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        output.numberOfLines = 0
        output.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        output.textColor = .label
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    func addField(_ placeholder: String, text: String) -> UITextField {
        let field = UITextField()
        field.borderStyle = .roundedRect
        field.placeholder = placeholder
        field.text = text
        stack.addArrangedSubview(field)
        return field
    }

    func addButton(_ title: String, action: @escaping () -> Void) {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        stack.addArrangedSubview(button)
    }

    func show(_ lines: [String]) {
        output.text = lines.joined(separator: "\n")
    }
}

// MARK: Messages

/// Lines collected from a handler's callbacks.
final class DemoLog: @unchecked Sendable {
    private(set) var lines: [String]

    init(_ lines: [String]) { self.lines = lines }

    func append(_ line: String) { lines.append(line) }
}

/// The kind of handler an app's intents code writes for sending messages.
final class DemoMessageHandler: NSObject, INSendMessageIntentHandling {
    func resolveRecipients(
        for intent: INSendMessageIntent,
        with completion: @escaping @Sendable ([INSendMessageRecipientResolutionResult]) -> Void
    ) {
        let recipients = intent.recipients ?? []
        if recipients.isEmpty {
            completion([INSendMessageRecipientResolutionResult.needsValue()])
        } else {
            completion(recipients.map { INSendMessageRecipientResolutionResult.success(with: $0) })
        }
    }

    func handle(intent: INSendMessageIntent, completion: @escaping @Sendable (INSendMessageIntentResponse) -> Void) {
        let code: INSendMessageIntentResponseCode = (intent.content ?? "").isEmpty ? .failure : .success
        let response = INSendMessageIntentResponse(code: code, userActivity: nil)
        if code == .success {
            response.sentMessages = [
                INMessage(
                    identifier: UUID().uuidString, content: intent.content, dateSent: Date(), sender: intent.sender,
                    recipients: intent.recipients
                )
            ]
        }
        completion(response)
    }
}

final class IntentsMessageDemoViewController: IntentsDemoBaseViewController {
    private let handler = DemoMessageHandler()
    private var recipientField: UITextField!
    private var messageField: UITextField!

    override func viewDidLoad() {
        super.viewDidLoad()
        recipientField = addField("Recipients, comma separated", text: "Sam, Kim")
        messageField = addField("Message (empty fails)", text: "Running ten minutes late")
        addButton("Resolve and handle") { [weak self] in self?.send() }
        stack.addArrangedSubview(output)
        send()
    }

    private func person(_ name: String) -> INPerson {
        var components = PersonNameComponents()
        components.givenName = name
        let handle = INPersonHandle(value: name.lowercased() + "@example.com", type: .emailAddress)
        return INPerson(
            personHandle: handle, nameComponents: components, displayName: nil, image: nil, contactIdentifier: nil,
            customIdentifier: name.lowercased()
        )
    }

    private func send() {
        let names = (recipientField.text ?? "").split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let intent = INSendMessageIntent(
            recipients: names.map { person($0) }, outgoingMessageType: .outgoingMessageText,
            content: messageField.text, speakableGroupName: INSpeakableString(spokenPhrase: "Team"),
            conversationIdentifier: "demo-chat", serviceName: nil, sender: person("Me"), attachments: nil
        )
        let log = DemoLog(["Intent for \(intent.recipients?.count ?? 0) recipient(s)"])
        handler.resolveRecipients(for: intent) { results in
            log.append("resolved \(results.count) recipient result(s)")
        }
        handler.handle(intent: intent) { [weak self] response in
            let success = response.code == .success
            log.append("response code: \(response.code.rawValue) (\(success ? "success" : "failure"))")
            if let sent = response.sentMessages?.first {
                let to = sent.recipients?.map { $0.displayName }.joined(separator: ", ") ?? "-"
                log.append("sent: \"\(sent.content ?? "")\" to \(to)")
            }
            let interaction = INInteraction(intent: intent, response: response)
            interaction.direction = .outgoing
            if let parameter = INParameter(keyPath: \INSendMessageIntent.content) {
                let value = interaction.parameterValue(for: parameter).map { "\($0)" } ?? "nil"
                log.append("content parameter of the interaction: \(value)")
            }
            log.append("group: \(intent.speakableGroupName?.spokenPhrase ?? "-")")
            log.append("intent identifier: \(intent.identifier ?? "-")")
            let lines = log.lines
            DispatchQueue.main.async { self?.show(lines) }
        }
    }
}

// MARK: Rides and payments

final class IntentsRideDemoViewController: IntentsDemoBaseViewController {
    private let outcome = UISegmentedControl(items: ["Settled", "Outstanding", "Canceled", "Missed"])
    private let fare = UISlider()

    override func viewDidLoad() {
        super.viewDidLoad()
        outcome.selectedSegmentIndex = 0
        outcome.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        fare.minimumValue = 5
        fare.maximumValue = 80
        fare.value = 24
        fare.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        stack.addArrangedSubview(outcome)
        stack.addArrangedSubview(fare)
        stack.addArrangedSubview(output)
        update()
    }

    private func update() {
        let dollars = Int(fare.value)
        let amount = NSDecimalNumber(value: dollars)
        let money = INCurrencyAmount(amount: amount, currencyCode: "USD")
        let status: INRideCompletionStatus
        switch outcome.selectedSegmentIndex {
        case 0: status = .completed(settled: money)
        case 1: status = .completed(outstanding: money)
        case 2: status = .canceledByUser()
        default: status = .canceledMissedPickup()
        }
        let driver = INRideDriver(
            phoneNumber: "+1 555 0100", nameComponents: nil, displayName: "Jordan", image: nil, rating: "4.9"
        )
        let ride = INRideStatus()
        ride.rideIdentifier = "ride-42"
        ride.phase = status.isCompleted ? .completed : .unknown
        ride.driver = driver
        ride.completionStatus = status
        let range = INPriceRange(
            firstPrice: NSDecimalNumber(value: dollars + 10), secondPrice: amount, currencyCode: "USD"
        )
        let sameMoney = INCurrencyAmount(amount: amount, currencyCode: "USD")
        let paid = status.paymentAmount.map { "\($0.amount?.stringValue ?? "-") \($0.currencyCode ?? "")" } ?? "-"
        show([
            "ride \(ride.rideIdentifier ?? "-"), phase \(ride.phase.rawValue)",
            "driver \(driver.displayName), rating \(driver.rating ?? "-")",
            "completed \(status.isCompleted), canceled \(status.isCanceled), missed \(status.isMissedPickup)",
            "payment \(paid), outstanding \(status.isOutstanding)",
            "estimate \(range.minimumPrice?.stringValue ?? "-") to \(range.maximumPrice?.stringValue ?? "-")",
            "equal amounts equal: \(money == sameMoney), set count \(Set([money, sameMoney]).count)",
        ])
    }
}

// MARK: Workouts, shortcuts and Siri

final class DemoWorkoutHandler: NSObject, INStartWorkoutIntentHandling {
    func handle(intent: INStartWorkoutIntent, completion: @escaping @Sendable (INStartWorkoutIntentResponse) -> Void) {
        let code: INStartWorkoutIntentResponseCode = intent.workoutName == nil ? .failureNoMatchingWorkout : .continueInApp
        completion(INStartWorkoutIntentResponse(code: code, userActivity: nil))
    }
}

final class IntentsWorkoutDemoViewController: IntentsDemoBaseViewController {
    private let handler = DemoWorkoutHandler()
    private let goal = UIStepper()
    private let goalLabel = UILabel()
    private var siriLine = "Siri: not asked yet"

    override func viewDidLoad() {
        super.viewDidLoad()
        goal.minimumValue = 1
        goal.maximumValue = 42
        goal.value = 5
        goal.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [goalLabel, goal])
        row.spacing = 12
        stack.addArrangedSubview(row)
        addButton("Ask for Siri authorization") { [weak self] in self?.askSiri() }
        stack.addArrangedSubview(output)
        update()
    }

    private func askSiri() {
        siriLine = "Siri: asking..."
        update()
        INPreferences.requestSiriAuthorization { [weak self] status in
            let name: String
            switch status {
            case .notDetermined: name = "not determined"
            case .restricted: name = "restricted"
            case .denied: name = "denied"
            case .authorized: name = "authorized"
            @unknown default: name = "\(status.rawValue)"
            }
            DispatchQueue.main.async {
                self?.siriLine = "Siri: the request answered \(name)"
                self?.update()
            }
        }
    }

    private func update() {
        goalLabel.text = "Goal: \(Int(goal.value)) mi"
        let intent = INStartWorkoutIntent(
            workoutName: INSpeakableString(spokenPhrase: "Run"), goalValue: goal.value, workoutGoalUnitType: .mile,
            workoutLocationType: .outdoor, isOpenEnded: false
        )
        let activity = NSUserActivity(activityType: "example.workout.start")
        activity.title = "Start a \(Int(goal.value)) mile run"
        activity.suggestedInvocationPhrase = "Start my run"
        let shortcut = INShortcut(userActivity: activity)
        let relevant = INRelevantShortcut(shortcut: shortcut)
        relevant.relevanceProviders = [INDailyRoutineRelevanceProvider(situation: .morning)]
        let intentShortcut = INShortcut(intent: intent)
        let siri = "Siri language \(INPreferences.siriLanguageCode()), status \(INPreferences.siriAuthorizationStatus().rawValue)"
        handler.handle(intent: intent) { [weak self] response in
            DispatchQueue.main.async {
                guard let self else { return }
                self.show([
                    "workout \(intent.workoutName?.spokenPhrase ?? "-"), goal \(intent.goalValue ?? 0)",
                    "handler code \(response.code.rawValue), continue in app: \(response.code == .continueInApp)",
                    "activity shortcut: \(shortcut.userActivity?.title ?? "-")",
                    "suggested phrase: \(activity.suggestedInvocationPhrase ?? "-")",
                    "intent shortcut wraps the intent: \(intentShortcut?.intent === intent)",
                    "relevant shortcut providers: \(relevant.relevanceProviders.count)",
                    siri,
                    self.siriLine,
                ])
            }
        }
    }
}

// MARK: Focus

/// Whether the user's Focus (on Android, Do Not Disturb) silences notifications, once the app may know.
final class IntentsFocusDemoViewController: IntentsDemoBaseViewController {
    private let center = INFocusStatusCenter.default

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Focus status"
        let note = UILabel()
        note.text = "Turn Do Not Disturb on or off from the quick settings, then refresh."
        note.numberOfLines = 0
        note.font = .preferredFont(forTextStyle: .footnote)
        stack.addArrangedSubview(note)
        addButton("Request authorization") { [weak self] in
            self?.center.requestAuthorization { _ in
                DispatchQueue.main.async { self?.refresh() }
            }
        }
        addButton("Refresh") { [weak self] in self?.refresh() }
        stack.addArrangedSubview(output)
        refresh()
    }

    private func refresh() {
        let status: String = switch center.authorizationStatus {
        case .notDetermined: "not determined"
        case .restricted: "restricted"
        case .denied: "denied"
        case .authorized: "authorized"
        }
        let focused = center.focusStatus.isFocused.map { $0 ? "yes, notifications are silenced" : "no" } ?? "unknown"
        show(["Authorization: \(status)", "Focused: \(focused)"])
    }
}
