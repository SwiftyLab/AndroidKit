import OSLog
import UIKit
import os

private let demoLogger = Logger(subsystem: "com.example.hellouikit", category: "demo")
private let demoSignposter = OSSignposter(subsystem: "com.example.hellouikit", category: "demo")

/// Writes messages at the level the user picks, then reads the process's log store back.
final class Small2LogStoreViewController: Small2StackViewController {
    private let levels: [(String, OSLogType)] = [("debug", .debug), ("info", .info), ("default", .default), ("error", .error), ("fault", .fault)]
    private let levelPicker = UISegmentedControl(items: ["debug", "info", "default", "error", "fault"])
    private var message: UITextField!
    private var entries: UILabel!
    private var count = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("Messages go to the system log (logcat on Android, tagged with the subsystem). The log store reads "
            + "this process's entries back.", style: .footnote, color: .secondaryLabel)
        message = addField("Message", text: "Button tapped")
        levelPicker.selectedSegmentIndex = 1
        stack.addArrangedSubview(levelPicker)
        addButton("Log it") { [weak self] in self?.log() }
        addButton("Log with a private value") { [weak self] in
            guard let self else { return }
            self.count += 1
            let item = self.count
            demoLogger.notice("User \("someone@example.com", privacy: .private) opened item \(item, privacy: .public)")
            self.refresh()
        }
        addButton("Read the log store") { [weak self] in self?.refresh() }
        addSeparator()
        entries = addLabel("No entries read yet.", style: .footnote)
    }

    private func log() {
        count += 1
        let number = count
        let level = levels[max(levelPicker.selectedSegmentIndex, 0)].1
        let text = message.text ?? ""
        demoLogger.log(level: level, "\(text, privacy: .public) #\(number)")
        refresh()
    }

    private func refresh() {
        do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let since = store.position(timeIntervalSinceEnd: -300)
            let ours = try store.getEntries(at: since).compactMap { $0 as? OSLogEntryLog }
                .filter { $0.subsystem == "com.example.hellouikit" }
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss"
            let lines = ours.suffix(12).map { entry in
                "\(formatter.string(from: entry.date)) [\(name(of: entry.level))] \(entry.composedMessage)\n    format: \(entry.formatString)"
            }
            entries.text = lines.isEmpty ? "No entries yet: log something." : "\(ours.count) entries in the last 5 minutes:\n\n"
                + lines.joined(separator: "\n")
        } catch {
            entries.text = "The store couldn't be opened: \(error.localizedDescription)"
        }
    }

    private func name(of level: OSLogEntryLog.Level) -> String {
        switch level {
        case .debug: "debug"
        case .info: "info"
        case .notice: "notice"
        case .error: "error"
        case .fault: "fault"
        default: "undefined"
        }
    }
}

/// Measures work with signpost intervals (shown in a system trace, and in the log store), and counts across threads
/// with an `OSAllocatedUnfairLock`.
final class Small2SignpostViewController: Small2StackViewController {
    private var intervals: UILabel!
    private var lockResult: UILabel!
    private let counter = OSAllocatedUnfairLock(initialState: 0)

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("Each run is a signpost interval named \"sort\" around sorting random numbers. While a system trace "
            + "records (Perfetto, or the profiler), the intervals show up there too.", style: .footnote, color: .secondaryLabel)
        addButton("Sort 100,000 numbers") { [weak self] in self?.measure(count: 100_000) }
        addButton("Sort 500,000 numbers") { [weak self] in self?.measure(count: 500_000) }
        addButton("Emit an event") { [weak self] in
            demoSignposter.emitEvent("tap", "from the demo")
            self?.showIntervals()
        }
        intervals = addLabel("No intervals yet.", style: .footnote)
        addSeparator()
        addButton("Count to 40,000 on 4 threads") { [weak self] in self?.countConcurrently() }
        lockResult = addLabel("Not counted yet.", color: .secondaryLabel)
    }

    private func measure(count: Int) {
        let id = demoSignposter.makeSignpostID()
        let sorted = demoSignposter.withIntervalSignpost("sort", id: id, "\(count) numbers") {
            (0..<count).map { _ in Int.random(in: 0..<1_000_000) }.sorted()
        }
        demoLogger.info("Sorted \(sorted.count) numbers")
        showIntervals()
    }

    private func showIntervals() {
        guard let store = try? OSLogStore(scope: .currentProcessIdentifier),
              let entries = try? store.getEntries(at: store.position(timeIntervalSinceEnd: -600)) else { return }
        let signposts = entries.compactMap { $0 as? OSLogEntrySignpost }.filter { $0.subsystem == "com.example.hellouikit" }
        var begins: [UInt64: Date] = [:]
        var lines: [String] = []
        for signpost in signposts {
            switch signpost.signpostType {
            case .intervalBegin: begins[signpost.signpostIdentifier] = signpost.date
            case .intervalEnd:
                if let start = begins[signpost.signpostIdentifier] {
                    let ms = signpost.date.timeIntervalSince(start) * 1000
                    lines.append("\(signpost.signpostName): \(String(format: "%.1f", ms)) ms")
                }
            case .event: lines.append("event \(signpost.signpostName): \(signpost.composedMessage)")
            default: break
            }
        }
        intervals.text = lines.isEmpty ? "No intervals yet." : lines.suffix(8).joined(separator: "\n")
    }

    private func countConcurrently() {
        counter.withLock { $0 = 0 }
        let counter = counter
        let label = lockResult
        DispatchQueue.global().async {
            DispatchQueue.concurrentPerform(iterations: 4) { _ in
                for _ in 0..<10_000 { counter.withLock { $0 += 1 } }
            }
            let total = counter.withLock { $0 }
            DispatchQueue.main.async { label?.text = "Counted \(total) (expected 40000)" }
        }
    }
}
