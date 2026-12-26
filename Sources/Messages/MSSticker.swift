// Stickers: an image file with a description, the view that shows one, and a browser of them. Android has no
// Messages transcript to drop a sticker into, so the views show and animate stickers but can't send them.

import Foundation
import UIKit

/// An image an app offers as a sticker: a PNG, APNG, GIF or JPEG file of at most 500 KB.
open class MSSticker: NSObject, @unchecked Sendable {
    /// The largest sticker file Messages takes.
    static let maximumFileSize = 500 * 1024
    static let fileExtensions: Set<String> = ["png", "apng", "gif", "jpg", "jpeg"]

    open private(set) var imageFileURL: URL
    open private(set) var localizedDescription: String

    /// Checks the file as Messages does: it must exist, be readable, be one of the image types and be small
    /// enough. Throws an error in `MSStickersErrorDomain` with an `MSMessageErrorCode` otherwise.
    public init(contentsOfFileURL fileURL: URL, localizedDescription: String) throws {
        func failure(_ code: MSMessageErrorCode) -> NSError {
            NSError(domain: MSStickersErrorDomain, code: code.rawValue, userInfo: [NSURLErrorKey: fileURL])
        }
        guard fileURL.isFileURL else { throw failure(.improperFileURL) }
        guard FileManager.default.fileExists(atPath: fileURL.path) else { throw failure(.fileNotFound) }
        guard Self.fileExtensions.contains(fileURL.pathExtension.lowercased()) else { throw failure(.improperFileType) }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              FileManager.default.isReadableFile(atPath: fileURL.path) else { throw failure(.fileUnreadable) }
        if (attributes[.type] as? FileAttributeType) == .typeDirectory { throw failure(.stickerFileImproperFileAttributes) }
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard size <= Self.maximumFileSize else { throw failure(.stickerFileImproperFileSize) }
        imageFileURL = fileURL
        self.localizedDescription = localizedDescription
        super.init()
    }

    /// The decoded image, nil when the file isn't one UIKit can read.
    @MainActor var image: UIImage? { UIImage(contentsOfFile: imageFileURL.path) }
}

/// How big the stickers in a browser are drawn.
public enum MSStickerSize: Int, Sendable {
    case small = 0
    case regular = 1
    case large = 2

    /// The cell's side and how many fit in a row on a phone.
    var cellSide: CGFloat {
        switch self {
        case .small: 67
        case .regular: 100
        case .large: 136
        }
    }
}

/// Shows one sticker, and plays it when the image has frames.
@preconcurrency @MainActor open class MSStickerView: UIView {
    private let imageView = UIImageView()

    open var sticker: MSSticker? {
        didSet { _showSticker() }
    }

    /// How long one play of the sticker's frames takes; 0 for a still image.
    open var animationDuration: TimeInterval { imageView.animationImages == nil ? 0 : imageView.animationDuration }

    public init(frame: CGRect, sticker: MSSticker?) {
        self.sticker = sticker
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFit
        imageView.frame = bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(imageView)
        isAccessibilityElement = true
        _showSticker()
    }

    public override convenience init(frame: CGRect) {
        self.init(frame: frame, sticker: nil)
    }

    public required init?(coder: NSCoder) {
        return nil
    }

    private func _showSticker() {
        imageView.stopAnimating()
        let image = sticker?.image
        imageView.image = image
        if let frames = image?.images, frames.count > 1 {
            imageView.animationImages = frames
            imageView.animationDuration = image?.duration ?? 0
        } else {
            imageView.animationImages = nil
        }
        accessibilityLabel = sticker?.localizedDescription
    }

    open func startAnimating() { imageView.startAnimating() }
    open func stopAnimating() { imageView.stopAnimating() }
    open func isAnimating() -> Bool { imageView.isAnimating }
}

/// Gives a sticker browser its stickers.
@preconcurrency @MainActor public protocol MSStickerBrowserViewDataSource: NSObjectProtocol {
    func numberOfStickers(in stickerBrowserView: MSStickerBrowserView) -> Int
    func stickerBrowserView(_ stickerBrowserView: MSStickerBrowserView, stickerAt index: Int) -> MSSticker
}

/// A scrolling grid of stickers from its data source.
@preconcurrency @MainActor open class MSStickerBrowserView: UIView {
    private let scrollView = UIScrollView()
    private var stickerViews: [MSStickerView] = []

    open private(set) var stickerSize: MSStickerSize
    open weak var dataSource: (any MSStickerBrowserViewDataSource)? {
        didSet { reloadData() }
    }

    open var contentOffset: CGPoint {
        get { scrollView.contentOffset }
        set { scrollView.contentOffset = newValue }
    }

    open var contentInset: UIEdgeInsets {
        get { scrollView.contentInset }
        set { scrollView.contentInset = newValue; setNeedsLayout() }
    }

    public init(frame: CGRect, stickerSize: MSStickerSize) {
        self.stickerSize = stickerSize
        super.init(frame: frame)
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.alwaysBounceVertical = true
        addSubview(scrollView)
    }

    public override convenience init(frame: CGRect) {
        self.init(frame: frame, stickerSize: .regular)
    }

    public required init?(coder: NSCoder) {
        return nil
    }

    open func setContentOffset(_ contentOffset: CGPoint, animated: Bool) {
        scrollView.setContentOffset(contentOffset, animated: animated)
    }

    /// Asks the data source for its stickers again.
    open func reloadData() {
        for view in stickerViews { view.removeFromSuperview() }
        stickerViews = []
        guard let dataSource else { setNeedsLayout(); return }
        let count = max(0, dataSource.numberOfStickers(in: self))
        for index in 0..<count {
            let view = MSStickerView(frame: .zero, sticker: dataSource.stickerBrowserView(self, stickerAt: index))
            scrollView.addSubview(view)
            stickerViews.append(view)
        }
        setNeedsLayout()
    }

    /// The stickers' frames in the scroll view for a width: as many columns of the size's cells as fit.
    func _cellFrames(width: CGFloat, count: Int) -> [CGRect] {
        let inset = contentInset
        let available = max(0, width - inset.left - inset.right)
        let columns = max(1, Int(available / stickerSize.cellSide))
        let side = available / CGFloat(columns)
        return (0..<count).map { index in
            CGRect(x: CGFloat(index % columns) * side, y: CGFloat(index / columns) * side, width: side, height: side)
        }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let frames = _cellFrames(width: bounds.width, count: stickerViews.count)
        for (view, frame) in zip(stickerViews, frames) { view.frame = frame.insetBy(dx: 4, dy: 4) }
        scrollView.contentSize = CGSize(width: bounds.width - contentInset.left - contentInset.right,
                                        height: frames.last?.maxY ?? 0)
    }

    /// The sticker views, in the data source's order.
    var _stickerViews: [MSStickerView] { stickerViews }
}

/// A view controller whose view is a sticker browser and which is its data source: subclass it and override the
/// two data source methods.
@preconcurrency @MainActor open class MSStickerBrowserViewController: UIViewController, MSStickerBrowserViewDataSource {
    open private(set) var stickerSize: MSStickerSize
    private var browserView: MSStickerBrowserView?

    public init(stickerSize: MSStickerSize) {
        self.stickerSize = stickerSize
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) {
        return nil
    }

    open var stickerBrowserView: MSStickerBrowserView {
        if let browserView { return browserView }
        let view = MSStickerBrowserView(frame: UIScreen.main.bounds, stickerSize: stickerSize)
        browserView = view
        view.dataSource = self
        return view
    }

    open override func loadView() {
        view = stickerBrowserView
    }

    /// No stickers: override it.
    open func numberOfStickers(in stickerBrowserView: MSStickerBrowserView) -> Int { 0 }

    /// Subclasses that report stickers must override it, as on iOS.
    open func stickerBrowserView(_ stickerBrowserView: MSStickerBrowserView, stickerAt index: Int) -> MSSticker {
        preconditionFailure("Messages: \(type(of: self)) reports stickers but doesn't override stickerBrowserView(_:stickerAt:)")
    }
}
