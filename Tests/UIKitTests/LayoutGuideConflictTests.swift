import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct LayoutGuideConflictTests {
        @Test func requiredGuideConflictsIdentifyTheOwnerAndRecoverAfterDeactivation() {
            let oldMessages = _AutoLayout.messages
            let oldKeys = _AutoLayout.reportedBroken
            defer {
                _AutoLayout.messages = oldMessages
                _AutoLayout.reportedBroken = oldKeys
            }
            let root = autoLayoutRoot(410, 600)
            root.layoutMargins = UIEdgeInsets(top: 12, left: 24, bottom: 30, right: 24)
            let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 360, height: 480))
            scroll.contentSize = CGSize(width: 380, height: 810)
            root.addSubview(scroll)
            let bounds = root.bounds
            let guides: [(String, UILayoutGuide)] = [
                ("Margin", root.layoutMarginsGuide), ("Reading", root.readableContentGuide),
                ("Keyboard", root.keyboardLayoutGuide), ("Viewport", scroll.frameLayoutGuide),
                ("Document", scroll.contentLayoutGuide)
            ]
            // Conflicting storyboard constraints must not override the built-in guide geometry.
            for (name, guide) in guides {
                let errors = [
                    // The readable guide has a required upper bound and only a preferred width.
                    guide.widthAnchor.constraint(equalToConstant: guide === root.readableContentGuide ? 2000 : -37),
                    guide.heightAnchor.constraint(equalToConstant: -39)
                ]
                for (index, constraint) in errors.enumerated() { constraint.identifier = "\(name)-\(index)" }
                NSLayoutConstraint.activate(errors)
                root.layoutIfNeeded()
                #expect(guide.layoutFrame.width >= 0 && guide.layoutFrame.height >= 0)
                #expect(_AutoLayout.messages.contains { $0.contains("\(name)-0") && $0.contains("Unable to simultaneously") })
                let messages = _AutoLayout.messages
                root.setNeedsLayout()
                root.layoutIfNeeded()
                #expect(_AutoLayout.messages == messages)
                NSLayoutConstraint.deactivate(errors)
                root.layoutIfNeeded()
            }
            let panel = autoLayoutChild(of: root)
            NSLayoutConstraint.activate([
                panel.topAnchor.constraint(equalTo: root.layoutMarginsGuide.topAnchor),
                panel.bottomAnchor.constraint(equalTo: root.layoutMarginsGuide.bottomAnchor),
                panel.leadingAnchor.constraint(equalTo: root.layoutMarginsGuide.leadingAnchor),
                panel.trailingAnchor.constraint(equalTo: root.layoutMarginsGuide.trailingAnchor)
            ])
            root.layoutIfNeeded()
            #expect(root.bounds == bounds)
            #expect(panel.frame == root.bounds.inset(by: root.layoutMargins))
        }
    }
}
