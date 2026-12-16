import UIKit

/// A tall vertical scroll view: a horizontal paging strip, a button, a text field, forty colored rows and a
/// "Back to top" button that scrolls with animation. The scroll view ends above the keyboard
/// (`keyboardLayoutGuide`), so the field stays reachable while typing.
final class ScrollViewDemoViewController: UIViewController, UIScrollViewDelegate, UITextFieldDelegate {
    private let scrollView = UIScrollView()
    private let header = UILabel()
    private let strip = UIScrollView()
    private let pageLabel = UILabel()
    private let tapButton = UIButton(type: .system)
    private let topButton = UIButton(type: .system)
    private let field = UITextField()
    private var pages: [UIView] = []
    private var rows: [UIView] = []
    private var taps = 0

    private static let pageColors: [UIColor] = [.systemBlue, .systemPink, .systemGreen, .systemOrange, .systemPurple]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Scroll view"
        view.backgroundColor = .systemBackground

        scrollView.alwaysBounceVertical = true
        scrollView.delegate = self
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        view.keyboardLayoutGuide.usesBottomSafeArea = false
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
        ])

        header.text = "Fling, drag past the ends, or tap the button. The strip below pages sideways."
        header.font = .preferredFont(forTextStyle: .body)
        header.adjustsFontForContentSizeCategory = true
        header.textColor = .secondaryLabel
        header.numberOfLines = 0
        scrollView.addSubview(header)

        strip.isPagingEnabled = true
        strip.showsHorizontalScrollIndicator = false
        strip.layer.cornerRadius = 16
        strip.delegate = self
        for (i, color) in Self.pageColors.enumerated() {
            let page = UILabel()
            page.text = "Page \(i + 1)"
            page.textAlignment = .center
            page.textColor = .white
            page.font = .boldSystemFont(ofSize: 28)
            page.backgroundColor = color
            strip.addSubview(page)
            pages.append(page)
        }
        scrollView.addSubview(strip)

        pageLabel.textAlignment = .center
        pageLabel.font = .systemFont(ofSize: 15)
        pageLabel.textColor = .secondaryLabel
        scrollView.addSubview(pageLabel)
        updatePageLabel()

        tapButton.setTitle("Tap me", for: .normal)
        tapButton.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        tapButton.backgroundColor = .systemGray6
        tapButton.layer.cornerRadius = 12
        tapButton.addAction(UIAction { [weak self] _ in self?.buttonTapped() }, for: .touchUpInside)
        scrollView.addSubview(tapButton)

        field.borderStyle = .roundedRect
        field.placeholder = "Type here while the page scrolls"
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.returnKeyType = .done
        field.delegate = self
        scrollView.addSubview(field)

        for i in 0..<40 {
            let row = UILabel()
            row.text = "  Row \(i + 1)"
            row.font = .systemFont(ofSize: 17)
            row.textColor = .white
            row.backgroundColor = UIColor(hue: CGFloat(i) / 40, saturation: 0.55, brightness: 0.85, alpha: 1)
            row.layer.cornerRadius = 8
            row.clipsToBounds = true
            scrollView.addSubview(row)
            rows.append(row)
        }

        topButton.setTitle("Back to top", for: .normal)
        topButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        topButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.scrollView.setContentOffset(CGPoint(x: 0, y: -self.scrollView.adjustedContentInset.top), animated: true)
        }, for: .touchUpInside)
        scrollView.addSubview(topButton)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = view.bounds.width - 32
        var y: CGFloat = 16
        let headerSize = header.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        header.frame = CGRect(x: 16, y: y, width: width, height: headerSize.height)
        y = header.frame.maxY + 16

        strip.frame = CGRect(x: 16, y: y, width: width, height: 160)
        for (i, page) in pages.enumerated() {
            page.frame = CGRect(x: CGFloat(i) * width, y: 0, width: width, height: 160)
        }
        strip.contentSize = CGSize(width: width * CGFloat(pages.count), height: 160)
        y = strip.frame.maxY + 8
        pageLabel.frame = CGRect(x: 16, y: y, width: width, height: 20)
        y = pageLabel.frame.maxY + 16

        tapButton.frame = CGRect(x: 16, y: y, width: width, height: 52)
        y = tapButton.frame.maxY + 16
        field.frame = CGRect(x: 16, y: y, width: width, height: max(44, field.intrinsicContentSize.height))
        y = field.frame.maxY + 16

        for row in rows {
            row.frame = CGRect(x: 16, y: y, width: width, height: 52)
            y += 60
        }
        topButton.frame = CGRect(x: 16, y: y + 8, width: width, height: 44)
        y = topButton.frame.maxY + 24
        scrollView.contentSize = CGSize(width: view.bounds.width, height: y)
    }

    private func buttonTapped() {
        taps += 1
        tapButton.setTitle(taps == 1 ? "Tapped once" : "Tapped \(taps) times", for: .normal)
    }

    private func updatePageLabel() {
        let width = strip.bounds.width
        let page = width > 0 ? Int((strip.contentOffset.x / width).rounded()) : 0
        pageLabel.text = "Page \(page + 1) of \(pages.count)"
    }

    // MARK: UITextFieldDelegate

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    // MARK: UIScrollViewDelegate

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView === strip { updatePageLabel() }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if scrollView === strip, !decelerate { updatePageLabel() }
    }
}
