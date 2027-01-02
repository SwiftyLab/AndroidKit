import Foundation
import LinkPresentation

// LinkPresentation's view is here, as LinkPresentation sits below UIKit (UIKit's API mentions LPLinkMetadata):
// code that makes one imports UIKit anyway.

/// A link preview: the metadata's image above its title and host, with the icon beside them. A simple card,
/// not iOS's layouts; tapping opens the URL.
@preconcurrency @MainActor open class LPLinkView: UIView {
    /// What the view shows. Setting it reloads the icon and image from their providers.
    open var metadata: LPLinkMetadata {
        didSet { reload() }
    }

    private let imageView = UIImageView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let hostLabel = UILabel()
    private var loadGeneration = 0

    /// A preview with only the URL, until metadata is set.
    public convenience init(url: URL) {
        let metadata = LPLinkMetadata()
        metadata.originalURL = url
        metadata.url = url
        self.init(metadata: metadata)
    }

    public init(metadata: LPLinkMetadata) {
        self.metadata = metadata
        super.init(frame: .zero)
        setUp()
    }

    public override init(frame: CGRect) {
        metadata = LPLinkMetadata()
        super.init(frame: frame)
        setUp()
    }

    public required init?(coder: NSCoder) {
        metadata = LPLinkMetadata()
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 12
        clipsToBounds = true
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        iconView.contentMode = .scaleAspectFit
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.numberOfLines = 2
        hostLabel.font = .preferredFont(forTextStyle: .footnote)
        hostLabel.textColor = .secondaryLabel
        for view in [imageView, iconView, titleLabel, hostLabel] { addSubview(view) }
        isAccessibilityElement = true
        accessibilityTraits = .link
        addGestureRecognizer(UITapGestureRecognizer { [weak self] _ in self?.openLink() })
        reload()
    }

    private func openLink() {
        guard let url = metadata.url ?? metadata.originalURL else { return }
        UIApplication.shared.open(url)
    }

    private func reload() {
        let url = metadata.url ?? metadata.originalURL
        titleLabel.text = metadata.title ?? url?.absoluteString
        hostLabel.text = url?.host
        accessibilityLabel = [titleLabel.text, hostLabel.text].compactMap { $0 }.joined(separator: ", ")
        imageView.image = nil
        iconView.image = nil
        loadGeneration += 1
        let generation = loadGeneration
        load(metadata.imageProvider, into: imageView, generation)
        load(metadata.iconProvider, into: iconView, generation)
        setNeedsLayout()
        invalidateIntrinsicContentSize()
    }

    private func load(_ provider: NSItemProvider?, into view: UIImageView, _ generation: Int) {
        guard let provider, provider.canLoadObject(ofClass: UIImage.self) else { return }
        let target = WeakTarget(link: self, view: view)
        _ = provider.loadObject(ofClass: UIImage.self) { object, _ in
            let image = UncheckedImage(value: object as? UIImage)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let link = target.link, let view = target.view, link.loadGeneration == generation,
                          let value = image.value else { return }
                    view.image = value
                    link.setNeedsLayout()
                    link.invalidateIntrinsicContentSize()
                }
            }
        }
    }

    private struct UncheckedImage: @unchecked Sendable { let value: UIImage? }

    /// The view an image loads into, held weakly across threads.
    private struct WeakTarget: @unchecked Sendable {
        weak var link: LPLinkView?
        weak var view: UIImageView?
    }

    private static let padding: CGFloat = 12
    private static let iconSize: CGFloat = 32

    private func imageHeight(forWidth width: CGFloat) -> CGFloat {
        guard let size = imageView.image?.size, size.width > 0 else { return 0 }
        return min(width * size.height / size.width, width)
    }

    private func textHeight(forWidth width: CGFloat) -> CGFloat {
        let textWidth = max(width - Self.padding * 2 - (iconView.image == nil ? 0 : Self.iconSize + 8), 0)
        let title = titleLabel.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height
        let host = hostLabel.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height
        return max(title + 2 + host, iconView.image == nil ? 0 : Self.iconSize) + Self.padding * 2
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let width = size.width > 0 && size.width < .greatestFiniteMagnitude ? size.width : 320
        return CGSize(width: width, height: imageHeight(forWidth: width) + textHeight(forWidth: width))
    }

    open override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: sizeThatFits(CGSize(width: bounds.width, height: 0)).height)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        let imageHeight = imageHeight(forWidth: width)
        imageView.frame = CGRect(x: 0, y: 0, width: width, height: imageHeight)
        var x = Self.padding
        let top = imageHeight + Self.padding
        if iconView.image != nil {
            iconView.frame = CGRect(x: x, y: top, width: Self.iconSize, height: Self.iconSize)
            x += Self.iconSize + 8
        } else {
            iconView.frame = .zero
        }
        let textWidth = max(width - x - Self.padding, 0)
        let titleHeight = titleLabel.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height
        titleLabel.frame = CGRect(x: x, y: top, width: textWidth, height: titleHeight)
        let hostHeight = hostLabel.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height
        hostLabel.frame = CGRect(x: x, y: top + titleHeight + 2, width: textWidth, height: hostHeight)
    }
}
