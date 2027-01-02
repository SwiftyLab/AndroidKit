import CoreTelephony
import UIKit

/// The SIM's carrier, the data network's technology and the eSIM, with changes as they come.
final class Small3TelephonyDemoViewController: Small3StackViewController {
    private let info = CTTelephonyNetworkInfo()
    private var values: UILabel!
    private var events: UILabel!
    private var log: [String] = []
    private var observer: (any NSObjectProtocol)?

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("The radio technology needs the READ_PHONE_STATE permission on Android; without it, it reads as unknown.",
                 style: .footnote)
        values = addLabel("", style: .body)
        addButton("Refresh") { [weak self] in self?.refresh() }
        addLabel("Network slicing", style: .headline)
        let slicing = addLabel("Asking CTSlicingManager…", style: .callout)
        Task { @MainActor in
            let categories = (try? await CTSlicingManager.shared.availableSliceAppCategories) ?? []
            var text = "Categories offered: " + (categories.isEmpty ? "none" : categories.map(\.description).joined(separator: ", "))
            do {
                try await CTSlicingManager.shared.activatePreferredSliceForCategory(.streaming)
                let slices = (try? await CTSlicingManager.shared.activeSlices) ?? []
                text += "\nStreaming slice active on " + slices.map(\.networkInterfaceName).joined(separator: ", ")
            } catch {
                text += "\nStreaming slice: \(error.localizedDescription)"
            }
            slicing.text = text
        }
        addButton("Disable slicing") {
            Task { @MainActor in
                try? await CTSlicingManager.shared.disableSlicing()
                slicing.text = "Slicing disabled: traffic goes over the default network"
            }
        }
        addLabel("Changes", style: .headline)
        events = addLabel("None yet: switch between Wi-Fi and cellular, or turn on airplane mode.", style: .callout)
        info.serviceSubscriberCellularProvidersDidUpdateNotifier = { [weak self] service in
            DispatchQueue.main.async { self?.record("Carrier changed for \(service)") }
        }
        observer = NotificationCenter.default.addObserver(forName: .CTServiceRadioAccessTechnologyDidChange, object: nil, queue: .main) { [weak self] note in
            let service = note.object as? String ?? "?"
            MainActor.assumeIsolated {
                guard let self else { return }
                self.record("Technology changed for \(service): \(self.info.serviceCurrentRadioAccessTechnology?[service] ?? "unknown")")
                self.refresh()
            }
        }
        refresh()
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private func record(_ event: String) {
        log.append(event)
        events.text = log.suffix(6).joined(separator: "\n")
    }

    private func refresh() {
        var lines: [String] = []
        let service = info.dataServiceIdentifier
        lines.append("Data service: \(service ?? "none (no SIM)")")
        if let carriers = info.serviceSubscriberCellularProviders, !carriers.isEmpty {
            for (key, carrier) in carriers.sorted(by: { $0.key < $1.key }) {
                lines.append("\(key): \(carrier.carrierName ?? "unnamed") — MCC \(carrier.mobileCountryCode ?? "-"), MNC \(carrier.mobileNetworkCode ?? "-"), \(carrier.isoCountryCode ?? "-")")
            }
        } else {
            lines.append("Carrier: none")
        }
        let technology = info.serviceCurrentRadioAccessTechnology?.values.first
        lines.append("Radio: \(technology.map { $0.replacingOccurrences(of: "CTRadioAccessTechnology", with: "") } ?? "unknown")")
        for subscriber in CTSubscriberInfo.subscribers() {
            lines.append("Subscriber \(subscriber.identifier): SIM \(subscriber.isSIMInserted ? "inserted" : "not inserted"), carrier token \(subscriber.carrierToken == nil ? "none" : "present")")
        }
        lines.append("eSIM: \(CTCellularPlanProvisioning().supportsEmbeddedSIM ? "supported" : "not supported")")
        values.text = lines.joined(separator: "\n")
    }
}

/// Whether the app may use cellular data, with every change the system reports.
final class Small3CellularDataDemoViewController: Small3StackViewController {
    private let cellularData = CTCellularData()
    private var state: UILabel!
    private var changes: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("On Android the state follows Data Saver: turn it on in Settings (with this app not exempt) and come back.",
                 style: .footnote)
        state = addLabel(Self.text(cellularData.restrictedState), style: .title2)
        let log = addLabel("", style: .callout)
        cellularData.cellularDataRestrictionDidUpdateNotifier = { [weak self] newState in
            DispatchQueue.main.async {
                guard let self else { return }
                self.state.text = Self.text(newState)
                self.changes.append("\(Date().formatted(date: .omitted, time: .standard)): \(Self.text(newState))")
                log.text = self.changes.suffix(6).joined(separator: "\n")
            }
        }
        addButton("Read again") { [weak self] in
            guard let self else { return }
            self.state.text = Self.text(self.cellularData.restrictedState)
        }
    }

    private static func text(_ state: CTCellularDataRestrictedState) -> String {
        switch state {
        case .restricted: "Restricted"
        case .notRestricted: "Not restricted"
        case .restrictedStateUnknown: "Unknown"
        @unknown default: "Unknown"
        }
    }
}

/// The phone's calls as CTCallCenter reports them: each call's events and the calls going on.
final class Small3CallCenterDemoViewController: Small3StackViewController {
    private let center = CTCallCenter()
    private var current: UILabel!
    private var events: UILabel!
    private var log: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("On Android 12 and later the call state needs the READ_PHONE_STATE permission: grant it in the app's settings, then come back. Make or take a call to see its events.",
                 style: .footnote)
        current = addLabel("", style: .body)
        addButton("Refresh") { [weak self] in self?.refresh() }
        addLabel("Events", style: .headline)
        events = addLabel("None yet", style: .callout)
        center.callEventHandler = { [weak self] call in
            let line = "\(call.callState.replacingOccurrences(of: "CTCallState", with: "")) \(call.callID.prefix(8))"
            DispatchQueue.main.async {
                guard let self else { return }
                self.log.append(line)
                self.events.text = self.log.suffix(8).joined(separator: "\n")
                self.refresh()
            }
        }
        refresh()
    }

    private func refresh() {
        guard let calls = center.currentCalls, !calls.isEmpty else {
            current.text = "No calls"
            return
        }
        current.text = calls.map { "\($0.callID.prefix(8)): \($0.callState.replacingOccurrences(of: "CTCallState", with: ""))" }
            .sorted().joined(separator: "\n")
    }
}
