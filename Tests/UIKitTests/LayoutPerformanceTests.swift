import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
/// The cost of laying out a long stack of rows in a scroll view again, as popping back to a settings-like
/// screen does: its constraints leave the window's solver on the push and all come back on the pop.
@MainActor @Suite(.serialized) struct LayoutPerformanceTests {
    private final class Row: UIControl {
        init(_ title: String) {
            super.init(frame: .zero)
            let tile = UIView(), a = UILabel(), b = UILabel(), chevron = UIView()
            a.text = title
            a.numberOfLines = 0
            b.text = "A subtitle for \(title)"
            b.numberOfLines = 0
            let labels = UIStackView(arrangedSubviews: [a, b])
            labels.axis = .vertical
            labels.spacing = 2
            for v in [tile, labels, chevron] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
            NSLayoutConstraint.activate([
                tile.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
                tile.centerYAnchor.constraint(equalTo: centerYAnchor),
                tile.widthAnchor.constraint(equalToConstant: 30),
                tile.heightAnchor.constraint(equalToConstant: 30),
                labels.leadingAnchor.constraint(equalTo: tile.trailingAnchor, constant: 14),
                labels.topAnchor.constraint(equalTo: topAnchor, constant: 10),
                labels.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
                chevron.leadingAnchor.constraint(equalTo: labels.trailingAnchor, constant: 8),
                chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
                chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
                chevron.widthAnchor.constraint(equalToConstant: 10),
                heightAnchor.constraint(greaterThanOrEqualToConstant: 56),
            ])
        }
        required init?(coder: NSCoder) { nil }
    }

    private final class Screen: UIViewController {
        let scrollView = UIScrollView(), stack = UIStackView()
        override func viewDidLoad() {
            super.viewDidLoad()
            stack.axis = .vertical
            scrollView.translatesAutoresizingMaskIntoConstraints = false
            stack.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(scrollView)
            scrollView.addSubview(stack)
            for i in 0..<24 {
                let line = UIView()
                line.heightAnchor.constraint(equalToConstant: 1).isActive = true
                stack.addArrangedSubview(line)
                stack.addArrangedSubview(Row("Row \(i)"))
            }
            let content = scrollView.contentLayoutGuide, readable = view.readableContentGuide
            NSLayoutConstraint.activate([
                scrollView.topAnchor.constraint(equalTo: view.topAnchor),
                scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
                stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
                stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -32),
                stack.leadingAnchor.constraint(equalTo: readable.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: readable.trailingAnchor),
            ])
        }
    }

    @Test func poppingToAScrolledStackIsQuick() {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        let screen = Screen()
        let nav = UINavigationController(rootViewController: screen)
        window.rootViewController = nav
        window.layoutIfNeeded()
        let height = screen.scrollView.contentSize.height
        #expect(height > 24 * 57)
        let left = screen.stack.frame.minX
        for offset in [0, 400, 600] as [CGFloat] {
            let passes = _LayoutEngine.fullPasses
            screen.scrollView.contentOffset.y = offset
            window.layoutIfNeeded()
            // The stack's sides are constrained outside the scroll view, so it solves, but not for every row.
            #expect(_LayoutEngine.fullPasses == passes)
            #expect(screen.stack.frame.minX == left)
            nav.pushViewController(UIViewController(), animated: false)
            window.layoutIfNeeded()
            // Took seconds when each constraint left and came back one at a time; generous, for slow machines.
            let pop = ContinuousClock().measure { nav.popViewController(animated: false); window.layoutIfNeeded() }
            #expect(pop < .seconds(3))
            #expect(screen.stack.frame.minX == left)
            #expect(abs(screen.scrollView.contentSize.height - height) < 1)
            #expect(screen.scrollView.contentOffset.y == offset)
        }
    }
}
}
