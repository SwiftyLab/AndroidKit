import Testing
@testable import UIKit

extension SharedStateTests {
/// Changed margins or safe area solve the tree again only when its constraints read them, so a first
/// layout pass (where every view's safe area settles) doesn't solve once per view.
@MainActor @Suite struct AutoLayoutInsetsTests {
    @Test func unreadMarginsDontSolveAgain() {
        let root = autoLayoutRoot()
        let a = autoLayoutChild(of: root)
        NSLayoutConstraint.activate([
            a.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            a.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            a.widthAnchor.constraint(equalToConstant: 100),
            a.heightAnchor.constraint(equalToConstant: 40),
        ])
        root.layoutIfNeeded()
        #expect(root._alStorage?.engineDirty == false)
        a.layoutMargins = UIEdgeInsets(top: 3, left: 3, bottom: 3, right: 3)
        root.layoutMargins = UIEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        #expect(root._alStorage?.engineDirty == false)
        root.layoutIfNeeded()
        #expect(a.frame == CGRect(x: 10, y: 10, width: 100, height: 40))
    }

    @Test func readMarginsSolveAgain() {
        let root = autoLayoutRoot()
        let a = autoLayoutChild(of: root), b = autoLayoutChild(of: root)
        for v in [root, a] { v.layoutMargins = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8) }
        NSLayoutConstraint.activate([
            a.leadingAnchor.constraint(equalTo: root.layoutMarginsGuide.leadingAnchor),
            a.topAnchor.constraint(equalTo: root.topAnchor),
            a.widthAnchor.constraint(equalToConstant: 100),
            a.heightAnchor.constraint(equalToConstant: 40),
            NSLayoutConstraint(item: b, attribute: .leading, relatedBy: .equal, toItem: a, attribute: .leadingMargin,
                               multiplier: 1, constant: 0),
            b.topAnchor.constraint(equalTo: a.bottomAnchor),
            b.widthAnchor.constraint(equalToConstant: 10),
            b.heightAnchor.constraint(equalToConstant: 10),
        ])
        root.layoutIfNeeded()
        #expect(a.frame.minX == 8)
        #expect(b.frame.minX == 16)
        root.layoutMargins = UIEdgeInsets(top: 0, left: 30, bottom: 0, right: 0)
        #expect(root._alStorage?.engineDirty == true)
        root.layoutIfNeeded()
        #expect(a.frame.minX == 30)
        a.layoutMargins = UIEdgeInsets(top: 0, left: 5, bottom: 0, right: 0)
        root.layoutIfNeeded()
        #expect(b.frame.minX == 35)
    }
}
}
