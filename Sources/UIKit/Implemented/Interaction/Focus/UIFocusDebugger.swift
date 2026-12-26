import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// Text reports about the focus system, for the debugger console (`po UIFocusDebugger.status()`) or logging:
/// each returns an object whose `description` is the report.
@preconcurrency @MainActor open class UIFocusDebugger: NSObject {
    @discardableResult open class func help() -> any UIFocusDebuggerOutput {
        _FocusDebuggerOutput("""
        UIFocusDebugger reports:
          UIFocusDebugger.status()                                  The focused item and the focus system's state.
          UIFocusDebugger.checkFocusability(for: item)              Why an item can or can't be focused.
          UIFocusDebugger.simulateFocusUpdateRequest(from: env)     Which item a focus update from the environment would focus.
          UIFocusDebugger.preferredFocusEnvironments(for: env)      The preferred focus environments, searched in order.
          UIFocusDebugger.focusGroups(for: env)                     The focus groups in the environment and their items.
        """)
    }

    @discardableResult open class func status() -> any UIFocusDebuggerOutput {
        var lines = ["Focus system: \(_FocusEngine.isEngaged ? "active" : "waiting for the keyboard (Tab or an arrow key)")"]
        if let item = _FocusEngine.focusedItem {
            lines.append("Focused item: \(_FocusEngine.describe(item))")
            if let group = _FocusEngine.groupIdentifier(of: item) { lines.append("Focus group: \(group)") }
        } else {
            lines.append("Focused item: none")
        }
        return _FocusDebuggerOutput(lines.joined(separator: "\n"))
    }

    @discardableResult open class func checkFocusability(for item: any UIFocusItem) -> any UIFocusDebuggerOutput {
        let problems = _FocusEngine.focusabilityProblems(item)
        let name = _FocusEngine.describe(item)
        if problems.isEmpty { return _FocusDebuggerOutput("\(name) can become focused.") }
        return _FocusDebuggerOutput("\(name) can't become focused:\n" + problems.map { "  - \($0)" }.joined(separator: "\n"))
    }

    @discardableResult open class func simulateFocusUpdateRequest(from environment: any UIFocusEnvironment) -> any UIFocusDebuggerOutput {
        var trace: [String] = []
        let item = _FocusEngine.preferredItem(from: environment, trace: &trace)
        var lines = ["Simulated focus update from \(_FocusEngine.describe(environment)):"]
        lines += trace.map { "  " + $0 }
        lines.append(item.map { "Result: \(_FocusEngine.describe($0))" } ?? "Result: nothing to focus")
        return _FocusDebuggerOutput(lines.joined(separator: "\n"))
    }

    @discardableResult open class func preferredFocusEnvironments(for environment: any UIFocusEnvironment) -> any UIFocusDebuggerOutput {
        var lines = ["Preferred focus environments of \(_FocusEngine.describe(environment)):"]
        func walk(_ env: any UIFocusEnvironment, depth: Int) {
            guard depth < 12 else { return }
            for (i, p) in _FocusEngine.preferredEnvironments(of: env).enumerated() {
                lines.append(String(repeating: "  ", count: depth + 1) + "\(i + 1). \(_FocusEngine.describe(p))")
                if p !== env { walk(p, depth: depth + 1) }
            }
        }
        walk(environment, depth: 0)
        if lines.count == 1 { lines.append("  (none)") }
        return _FocusDebuggerOutput(lines.joined(separator: "\n"))
    }

    @discardableResult open class func focusGroups(for environment: any UIFocusEnvironment) -> any UIFocusDebuggerOutput {
        let groups = _FocusEngine.groups(in: environment)
        guard !groups.isEmpty else { return _FocusDebuggerOutput("No focusable items in \(_FocusEngine.describe(environment)).") }
        var lines = ["Focus groups in \(_FocusEngine.describe(environment)):"]
        for group in groups {
            lines.append("  \(group.identifier)")
            for item in group.items { lines.append("    - \(_FocusEngine.describe(item))") }
        }
        return _FocusDebuggerOutput(lines.joined(separator: "\n"))
    }

    // MARK: @generated stubs begin UIFocusDebugger
    // MARK: @generated stubs end
}

/// A focus debugger report.
final class _FocusDebuggerOutput: NSObject, UIFocusDebuggerOutput {
    let text: String
    init(_ text: String) { self.text = text }
    override var description: String { text }
    override var debugDescription: String { text }
}
