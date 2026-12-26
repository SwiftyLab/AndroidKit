import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// A step counter widget's entry.
struct StepsEntry: TimelineEntry {
    let date: Date
    let steps: Int
    let goal: Int

    var relevance: TimelineEntryRelevance? {
        TimelineEntryRelevance(score: Float(steps) / Float(goal), duration: 15 * 60)
    }
}

/// Gives a step count every 15 minutes, as a widget extension's provider would.
struct StepsProvider: TimelineProvider {
    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: Date(), steps: 0, goal: 8000) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (StepsEntry) -> Void) {
        completion(StepsEntry(date: Date(), steps: 4200, goal: 8000))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<StepsEntry>) -> Void) {
        let start = Date()
        let entries = (0..<6).map { i in
            StepsEntry(date: start.addingTimeInterval(Double(i) * 15 * 60), steps: 3000 + i * 900, goal: 8000)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    func relevance() async -> WidgetRelevance<Void> {
        WidgetRelevance([WidgetRelevanceAttribute(group: .named("fitness"))])
    }
}

/// The step goal the user configures the widget with, as an App Intent.
struct StepsGoalIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Step goal"
    static let goals = [8000, 12000]
    var goal = 8000
    init() {}
    init(goal: Int) { self.goal = goal }
}

/// The same step count for a configured goal, as an App Intent widget's provider gives it.
struct StepsGoalProvider: AppIntentTimelineProvider {
    func recommendations() -> [AppIntentRecommendation<StepsGoalIntent>] {
        StepsGoalIntent.goals.map { AppIntentRecommendation(intent: StepsGoalIntent(goal: $0), description: "\($0) steps") }
    }

    func placeholder(in context: Context) -> StepsEntry { StepsEntry(date: Date(), steps: 0, goal: 8000) }

    func snapshot(for configuration: StepsGoalIntent, in context: Context) async -> StepsEntry {
        StepsEntry(date: Date(), steps: 4200, goal: configuration.goal)
    }

    func timeline(for configuration: StepsGoalIntent, in context: Context) async -> Timeline<StepsEntry> {
        let start = Date()
        let entries = (0..<6).map { i in
            StepsEntry(date: start.addingTimeInterval(Double(i) * 15 * 60), steps: 3000 + i * 900, goal: configuration.goal)
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

/// The widget's view, for the family it's drawn in.
struct StepsWidgetView: View {
    let entry: StepsEntry
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Text("\(entry.steps / 1000)k").font(.headline)
            }
            .frame(width: 64, height: 64)
            .clipShape(Circle())
            .widgetLabel("Steps")
        case .systemMedium:
            HStack(spacing: 16) {
                VStack(alignment: .leading) {
                    Text("Steps").font(.caption).foregroundColor(.secondary)
                    Text("\(entry.steps)").font(.title).bold().widgetAccentable()
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("Goal \(entry.goal)").font(.caption)
                    Text(entry.date, style: .time).font(.caption2)
                }
            }
            .padding()
            .frame(width: 320, height: 150)
            .background(Color.green.opacity(0.15))
            .cornerRadius(20)
        default:
            VStack {
                Text("\(entry.steps)").font(.title2).bold().widgetAccentable()
                Text("of \(entry.goal)").font(.caption)
                Text(entry.date, style: .time).font(.caption2)
            }
            .padding()
            .frame(width: 150, height: 150)
            .background(Color.green.opacity(0.15))
            .cornerRadius(20)
        }
    }
}

/// Asks the provider for its timeline, as the system would, and shows each entry in the chosen family.
final class WidgetTimelineDemoViewController: UIViewController {
    private let families: [WidgetFamily] = [.systemSmall, .systemMedium, .accessoryCircular]
    private let familyControl = UISegmentedControl(items: ["Small", "Medium", "Circular"])
    private let stepper = UIStepper()
    private let goalControl = UISegmentedControl(items: StepsGoalIntent.goals.map { "Goal \($0)" })
    private let info = UILabel()
    private var host: UIHostingController<AnyView>?
    private var entries: [StepsEntry] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        familyControl.selectedSegmentIndex = 0
        familyControl.addAction(UIAction { [weak self] _ in self?.render() }, for: .valueChanged)
        goalControl.selectedSegmentIndex = 0
        goalControl.addAction(UIAction { [weak self] _ in self?.loadTimeline() }, for: .valueChanged)
        stepper.minimumValue = 0
        stepper.addAction(UIAction { [weak self] _ in self?.render() }, for: .valueChanged)
        info.numberOfLines = 0
        info.font = .preferredFont(forTextStyle: .footnote)

        let reload = UIButton(type: .system)
        reload.setTitle("Get timeline", for: .normal)
        reload.addAction(UIAction { [weak self] _ in self?.loadTimeline() }, for: .touchUpInside)

        let host = UIHostingController(rootView: AnyView(EmptyView()))
        self.host = host
        addChild(host)
        host.view.backgroundColor = .clear

        let stack = UIStackView(arrangedSubviews: [familyControl, goalControl, host.view, stepper, reload, info])
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            host.view.heightAnchor.constraint(equalToConstant: 170),
            host.view.widthAnchor.constraint(equalTo: stack.widthAnchor),
            info.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        host.didMove(toParent: self)
        loadTimeline()
    }

    private func loadTimeline() {
        let family = families[familyControl.selectedSegmentIndex]
        let context = TimelineProviderContext(family: family, isPreview: false, displaySize: CGSize(width: 150, height: 150))
        // The App Intent provider, with the goal picked as the configuration the user would have set up.
        let intent = StepsGoalIntent(goal: StepsGoalIntent.goals[max(0, goalControl.selectedSegmentIndex)])
        Task { @MainActor in
            let timeline = await StepsGoalProvider().timeline(for: intent, in: context)
            self.entries = timeline.entries
            self.stepper.maximumValue = Double(max(timeline.entries.count - 1, 0))
            self.stepper.value = 0
            self.render()
        }
    }

    private func render() {
        guard !entries.isEmpty else { return }
        let family = families[familyControl.selectedSegmentIndex]
        let index = Int(stepper.value)
        let entry = entries[index]
        host?.rootView = AnyView(StepsWidgetView(entry: entry, family: family))
        let relevance = entry.relevance.map { String(format: "%.2f", $0.score) } ?? "none"
        info.text = """
        Family: \(family) · entry \(index + 1) of \(entries.count) (use the stepper)
        Entry date: \(DateFormatter.localizedString(from: entry.date, dateStyle: .none, timeStyle: .short))
        Relevance score: \(relevance)
        Reload policy: at end of timeline
        """
    }
}

/// Reloads timelines and controls and lists what the system reports about installed widgets.
final class WidgetCenterDemoViewController: UIViewController {
    private let output = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        output.numberOfLines = 0
        output.font = .preferredFont(forTextStyle: .body)

        let reload = UIButton(type: .system)
        reload.setTitle("Reload all timelines and controls", for: .normal)
        reload.addAction(UIAction { [weak self] _ in self?.refresh(reloading: true) }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [reload, output])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])
        refresh(reloading: false)
    }

    private func refresh(reloading: Bool) {
        if reloading {
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
        Task { @MainActor in
            let widgets = (try? await WidgetCenter.shared.currentConfigurations()) ?? []
            let controls = (try? await ControlCenter.shared.currentControls()) ?? []
            let push = await WidgetCenter.shared.currentPushInfo
            let renderingModes: [WidgetRenderingMode] = [.fullColor, .accented, .vibrant]
            output.text = """
            \(reloading ? "Reloaded at \(DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium))\n" : "")\
            Installed widgets: \(widgets.count)
            Installed controls: \(controls.count)
            Push token: \(push.map { "\($0.token.count) bytes" } ?? "none")
            Rendering modes: \(renderingModes.map(\.description).joined(separator: ", "))
            Live Activity sizes: \(ActivityFamily.small), \(ActivityFamily.medium)
            """
        }
    }
}
