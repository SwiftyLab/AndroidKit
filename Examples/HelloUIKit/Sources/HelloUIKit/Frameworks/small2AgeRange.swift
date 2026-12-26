import DeclaredAgeRange
import SwiftUI
import UIKit

/// Asks for the user's age range against age gates the user picks, and shows the answer or the error, with the
/// regulatory checks.
final class Small2AgeRangeViewController: Small2StackViewController {
    private var gates = [13, 16, 18]
    private let gatesLabel = UILabel()
    private var result: UILabel!
    private var features: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        addLabel("Ask for the user's age range, as they or their guardian declared it. The answer comes from the age "
            + "range service the device has; without one the request fails with notAvailable.", style: .footnote,
            color: .secondaryLabel)

        gatesLabel.font = .preferredFont(forTextStyle: .headline)
        stack.addArrangedSubview(gatesLabel)
        let stepper = UIStepper()
        stepper.minimumValue = 1
        stepper.maximumValue = 3
        stepper.value = 3
        stepper.addAction(UIAction { [weak self] action in
            guard let self, let stepper = action.sender as? UIStepper else { return }
            self.gates = Array([13, 16, 18].prefix(Int(stepper.value)))
            self.updateGates()
        }, for: .valueChanged)
        stack.addArrangedSubview(stepper)
        updateGates()

        addButton("Request age range") { [weak self] in self?.request() }
        result = addLabel("No request yet.", color: .secondaryLabel)
        addSeparator()
        addButton("Check regulatory features") { [weak self] in self?.checkFeatures() }
        features = addLabel("Not checked yet.", color: .secondaryLabel)
        addButton("Show a significant update acknowledgment") { [weak self] in self?.acknowledge() }
    }

    private func updateGates() {
        gatesLabel.text = "Age gates: " + gates.map(String.init).joined(separator: ", ")
    }

    private func request() {
        result.text = "Asking…"
        let gates = gates
        Task { @MainActor in
            do {
                let response = try await AgeRangeService.shared.requestAgeRange(
                    ageGates: gates[0], gates.count > 1 ? gates[1] : nil, gates.count > 2 ? gates[2] : nil, in: self)
                switch response {
                case .sharing(let range):
                    let lower = range.lowerBound.map(String.init) ?? "any"
                    let upper = range.upperBound.map(String.init) ?? "any"
                    let declared = range.ageRangeDeclaration.map { "\($0)" } ?? "unknown"
                    result.text = "Shared: \(lower) to \(upper), declared \(declared). "
                        + "Parental controls: \(range.activeParentalControls.isEmpty ? "none" : "communication limits")"
                case .declinedSharing:
                    result.text = "The user declined to share."
                @unknown default:
                    result.text = "Another answer."
                }
            } catch {
                result.text = "Error: \(error.localizedDescription)"
            }
        }
    }

    private func checkFeatures() {
        Task { @MainActor in
            do {
                let eligible = try await AgeRangeService.shared.isEligibleForAgeFeatures
                let required = try await AgeRangeService.shared.requiredRegulatoryFeatures
                let names = required.map { "\($0)" }.sorted()
                features.text = "Eligible for age features: \(eligible)\nRequired: \(names.isEmpty ? "none" : names.joined(separator: ", "))"
            } catch {
                features.text = "Error: \(error.localizedDescription)"
            }
        }
    }

    private func acknowledge() {
        // HelloUIKit makes its window without a scene, so there may be none to show the acknowledgment in.
        guard let scene = view.window?.windowScene else {
            features.text = "No window scene: this app makes its window without one."
            return
        }
        Task { @MainActor in
            do {
                try await AgeRangeService.shared.showSignificantUpdateAcknowledgment(
                    in: scene, updateDescription: "Group chats are now available.")
                features.text = "Acknowledged."
            } catch {
                features.text = "Acknowledgment error: \(error.localizedDescription)"
            }
        }
    }
}

/// The same request from SwiftUI, through the environment's action.
private struct Small2AgeRangeView: View {
    @Environment(\.requestAgeRange) private var requestAgeRange
    @State private var answer = "No request yet."
    @State private var adultGate = 18

    var body: some View {
        Form {
            Section("Gate") {
                Stepper("Adult from \(adultGate)", value: $adultGate, in: 16...21)
            }
            Section("Answer") {
                Button("Request age range") {
                    Task {
                        do {
                            switch try await requestAgeRange(ageGates: 13, adultGate) {
                            case .sharing(let range):
                                answer = "From \(range.lowerBound.map(String.init) ?? "any") to \(range.upperBound.map(String.init) ?? "any")"
                            case .declinedSharing:
                                answer = "Declined"
                            @unknown default:
                                answer = "Another answer"
                            }
                        } catch {
                            answer = "Error: \(error.localizedDescription)"
                        }
                    }
                }
                Text(answer).foregroundStyle(.secondary)
            }
        }
    }
}

@MainActor func small2AgeRangeSwiftUIDemo() -> UIViewController {
    UIHostingController(rootView: Small2AgeRangeView())
}
