// Previews in a file that imports only UIKit, as iOS's UIKit allows: views and view controllers, named or not,
// with traits, and with bodies of one expression or several statements. They compile and never run
// (UIKitPreviewTests checks). This file imports nothing else on purpose, so not Testing either: with a plain
// `import UIKit`, Swift Testing's cross-import overlay for Apple's CoreGraphics is looked for and not found.
import UIKit

/// Counts preview bodies that ran. Previews expand to nothing, so it stays 0.
nonisolated(unsafe) var previewBodiesRun = 0

final class ChipView: UIView {
    var text = ""
}

final class GreetingViewController: UIViewController {
    static func make(name: String) -> GreetingViewController? {
        let controller = GreetingViewController()
        controller.title = name
        return controller
    }
}

#Preview {
    previewBodiesRun += 1
    return ChipView()
}

#Preview("Badge with text") {
    let badge = ChipView(frame: .zero)
    badge.text = "New"
    previewBodiesRun += 1
    return badge
}

#Preview(traits: .fixedLayout(width: 320, height: 120)) {
    ChipView()
}

#Preview("Landscape", traits: .sizeThatFitsLayout, .landscapeLeft) {
    ChipView()
}

#Preview {
    UINavigationController(rootViewController: GreetingViewController())
}

#Preview("Greeting") {
    GreetingViewController.make(name: "Sample")!
}

#Preview("Either") {
    if previewBodiesRun > 0 {
        UILabel()
    } else {
        UIButton()
    }
}

#Preview("Sizes", arguments: [12, 24]) { size in
    ChipView(frame: CGRect(x: 0, y: 0, width: size, height: size))
}

enum StackPreviews {
    @MainActor static func allBadges() -> UIView {
        let stack = UIStackView(arrangedSubviews: [ChipView(), ChipView()])
        stack.axis = .vertical
        return stack
    }

    #if DEBUG
    #Preview {
        StackPreviews.allBadges()
    }
    #endif
}

/// The older way: a type Xcode finds a preview through.
struct BadgePreviewRegistry: PreviewRegistry {
    static let fileID = #fileID
    static let line = #line
    static let column = 1
    static func makePreview() throws -> Preview { throw PreviewUnavailable() }
}
