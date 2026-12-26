import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
/// What laying out a screen of many hosting views costs once nothing changes, and when one of them does.
@MainActor @Suite struct HostedLayoutCostTests {
    private final class Screen: UIViewController {
        let scrollView = UIScrollView(), stack = UIStackView()
        var hosts: [UIHostingController<Text>] = []

        override func viewDidLoad() {
            super.viewDidLoad()
            stack.axis = .vertical
            stack.spacing = 4
            scrollView.translatesAutoresizingMaskIntoConstraints = false
            stack.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(scrollView)
            scrollView.addSubview(stack)
            for i in 0..<300 {
                let host = UIHostingController(rootView: Text("Row \(i)"))
                host.sizingOptions = .intrinsicContentSize
                addChild(host)
                stack.addArrangedSubview(host.view)
                host.didMove(toParent: self)
                hosts.append(host)
            }
            let content = scrollView.contentLayoutGuide
            NSLayoutConstraint.activate([
                scrollView.topAnchor.constraint(equalTo: view.topAnchor),
                scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
                stack.topAnchor.constraint(equalTo: content.topAnchor),
                stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
                stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
                stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            ])
        }
    }

    private func show() -> (UIWindow, Screen) {
        Platforms.current = HeadlessPlatform()
        UITheme.current = .iOSCompatible
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let screen = Screen()
        window.rootViewController = screen
        window.isHidden = false
        window.layoutIfNeeded()
        return (window, screen)
    }

    @Test func unchangedLayoutPassesDoNotSolveTheTreeAgain() {
        let (window, screen) = show()
        defer { window.isHidden = true; window.rootViewController = nil }
        let first = screen.hosts[0].view!, last = screen.hosts[299].view!
        #expect(screen.stack.frame.minX == 16 && first.frame.minX == 0 && first.frame.width == 368)
        #expect(first.frame.height > 0)
        let rowPitch = screen.hosts[1].view.frame.minY - first.frame.minY
        #expect(abs(rowPitch - (first.frame.height + 4)) < 0.001)
        let contentHeight = screen.scrollView.contentSize.height
        #expect(abs(contentHeight - last.frame.maxY) < 0.001)

        let passes = _LayoutEngine.fullPasses
        let elapsed = ContinuousClock().measure {
            for i in 0..<100 {
                // Content updates that leave every size as it was: the same text again, a layout request.
                screen.hosts[i * 3].rootView = Text("Row \(i * 3)")
                screen.hosts[i * 3 + 1].view.invalidateIntrinsicContentSize()
                screen.hosts[i * 3 + 2].view.setNeedsLayout()
                window.setNeedsLayout()
                window.layoutIfNeeded()
            }
        }
        #expect(_LayoutEngine.fullPasses == passes)
        // Generous, for slow machines: solving the whole tree each pass took tens of seconds.
        #expect(elapsed < .seconds(5))
        #expect(screen.scrollView.contentSize.height == contentHeight)
    }

    @Test func oneHostGrowingSolvesOnlyItsSize() {
        let (window, screen) = show()
        defer { window.isHidden = true; window.rootViewController = nil }
        let rowHeight = screen.hosts[0].view.frame.height
        let below = screen.hosts[11].view.frame.minY
        let contentHeight = screen.scrollView.contentSize.height

        let passes = _LayoutEngine.fullPasses
        screen.hosts[10].rootView = Text("Row 10\nsecond line")
        window.layoutIfNeeded()
        #expect(_LayoutEngine.fullPasses == passes)
        let grown = screen.hosts[10].view.frame.height
        #expect(grown > rowHeight * 1.5)
        // The rows below move down by the difference, and the content grows with them.
        #expect(abs(screen.hosts[11].view.frame.minY - (below + grown - rowHeight)) < 0.001)
        #expect(abs(screen.scrollView.contentSize.height - (contentHeight + grown - rowHeight)) < 0.001)

        screen.hosts[10].rootView = Text("Row 10")
        window.layoutIfNeeded()
        #expect(screen.hosts[10].view.frame.height == rowHeight)
        #expect(screen.hosts[11].view.frame.minY == below)
        #expect(screen.scrollView.contentSize.height == contentHeight)
    }
}
}
