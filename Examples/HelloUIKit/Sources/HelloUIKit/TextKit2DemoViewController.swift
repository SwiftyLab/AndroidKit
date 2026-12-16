import UIKit

/// A custom text view built on TextKit 2, the way Apple's TextKit 2 sample builds its document view: an
/// `NSTextLayoutManager` lays out a long document, its `NSTextViewportLayoutController` lays out and shows
/// only the paragraphs in view (one view per layout fragment, drawing with `NSTextLayoutFragment.draw`),
/// and the selection is drawn from `enumerateTextSegments`. Tap to place the caret, double-tap for a word,
/// long-press and drag to select. The button highlights every "TextKit" with rendering attributes.
final class TextKit2DemoViewController: UIViewController {
    private let documentView = TextKit2DocumentView()
    private var highlighted = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "TextKit 2"
        view.backgroundColor = .systemBackground
        documentView.frame = view.bounds
        documentView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        documentView.contentInsetAdjustmentBehavior = .always
        view.addSubview(documentView)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Highlight", primaryAction: UIAction { [weak self] _ in
            guard let self else { return }
            highlighted.toggle()
            documentView.highlight("TextKit", on: highlighted)
        })
    }
}

/// The document view: a scroll view whose content is the text container.
final class TextKit2DocumentView: UIScrollView, NSTextViewportLayoutControllerDelegate {
    let textContentStorage = NSTextContentStorage()
    let textLayoutManager = NSTextLayoutManager()
    private let textContainer = NSTextContainer(size: .zero)
    private let inset = UIEdgeInsets(top: 12, left: 12, bottom: 24, right: 12)
    /// Selection highlights under the text, the caret above it.
    private let selectionLayer = UIView()
    private let contentLayer = UIView()
    private let caretView = UIView()
    /// One view per layout fragment on screen, reused while its fragment stays.
    private var fragmentViews: [ObjectIdentifier: TextKit2FragmentView] = [:]
    private var unusedViews: Set<ObjectIdentifier> = []
    private var dragAnchor: NSTextSelection?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemBackground
        alwaysBounceVertical = true
        textContentStorage.addTextLayoutManager(textLayoutManager)
        textContentStorage.primaryTextLayoutManager = textLayoutManager
        textLayoutManager.textContainer = textContainer
        textLayoutManager.textViewportLayoutController.delegate = self
        textContentStorage.performEditingTransaction {
            textContentStorage.attributedString = TextKit2DocumentView.document()
        }
        addSubview(selectionLayer)
        addSubview(contentLayer)
        caretView.backgroundColor = tintColor
        caretView.isHidden = true
        addSubview(caretView)
        for v in [selectionLayer, contentLayer, caretView] { v.isUserInteractionEnabled = false }
        installGestures()
        textLayoutManager.textSelections = [NSTextSelection(textContentStorage.documentRange.location, affinity: .downstream)]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = max(bounds.width - inset.left - inset.right, 50)
        if textContainer.size.width != width { textContainer.size = CGSize(width: width, height: 0) }
        textLayoutManager.textViewportLayoutController.layoutViewport()
    }

    /// The visible part of the container, with a screen's height more below so short flings don't show blanks.
    func viewportBounds(for textViewportLayoutController: NSTextViewportLayoutController) -> CGRect {
        CGRect(x: 0, y: contentOffset.y - inset.top, width: bounds.width, height: bounds.height * 1.5)
    }

    func textViewportLayoutControllerWillLayout(_ textViewportLayoutController: NSTextViewportLayoutController) {
        unusedViews = Set(fragmentViews.keys)
    }

    func textViewportLayoutController(_ textViewportLayoutController: NSTextViewportLayoutController,
                                      configureRenderingSurfaceFor textLayoutFragment: NSTextLayoutFragment) {
        let key = ObjectIdentifier(textLayoutFragment)
        unusedViews.remove(key)
        let view = fragmentViews[key] ?? {
            let v = TextKit2FragmentView(fragment: textLayoutFragment)
            fragmentViews[key] = v
            contentLayer.addSubview(v)
            return v
        }()
        let frame = textLayoutFragment.layoutFragmentFrame.offsetBy(dx: inset.left, dy: inset.top)
        let surface = textLayoutFragment.renderingSurfaceBounds
        let target = CGRect(x: frame.minX + surface.minX, y: frame.minY + surface.minY, width: surface.width, height: surface.height)
        if view.frame != target { view.frame = target }
        view.surfaceOrigin = surface.origin
        if view.drawnVersion != view.fragmentVersion(of: textLayoutManager) { view.setNeedsDisplay() }
    }

    func textViewportLayoutControllerDidLayout(_ textViewportLayoutController: NSTextViewportLayoutController) {
        for key in unusedViews {
            fragmentViews[key]?.removeFromSuperview()
            fragmentViews[key] = nil
        }
        unusedViews = []
        let usage = textLayoutManager.usageBoundsForTextContainer
        let size = CGSize(width: bounds.width, height: usage.height + inset.top + inset.bottom)
        if contentSize != size { contentSize = size }
        updateSelection()
    }

    func textViewportLayoutControllerReceivedSetNeedsLayout(_ textViewportLayoutController: NSTextViewportLayoutController) {
        setNeedsLayout()
    }

    // MARK: Selection

    private func installGestures() {
        let tap = UITapGestureRecognizer { [weak self] g in self?.select(at: g.location(in: self), granularity: nil) }
        let double = UITapGestureRecognizer { [weak self] g in self?.select(at: g.location(in: self), granularity: .word) }
        double.numberOfTapsRequired = 2
        tap.require(toFail: double)
        let press = UILongPressGestureRecognizer { [weak self] g in self?.drag(g) }
        for g in [tap, double, press] { addGestureRecognizer(g) }
    }

    private func containerPoint(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - inset.left, y: p.y - inset.top) }

    private func select(at point: CGPoint, granularity: NSTextSelection.Granularity?) {
        let navigation = textLayoutManager.textSelectionNavigation
        let p = containerPoint(point)
        let start = textContentStorage.documentRange.location
        if let granularity {
            if let s = navigation.textSelection(for: granularity, enclosing: p, inContainerAt: start) { textLayoutManager.textSelections = [s] }
        } else {
            textLayoutManager.textSelections = navigation.textSelections(interactingAt: p, inContainerAt: start, anchors: [],
                                                                         modifiers: [], selecting: false, bounds: bounds)
        }
        updateSelection()
    }

    private func drag(_ g: UIGestureRecognizer) {
        let navigation = textLayoutManager.textSelectionNavigation
        let p = containerPoint(g.location(in: self))
        let start = textContentStorage.documentRange.location
        switch g.state {
        case .began:
            dragAnchor = navigation.textSelection(for: .word, enclosing: p, inContainerAt: start)
            if let dragAnchor { textLayoutManager.textSelections = [dragAnchor] }
        case .changed:
            guard let dragAnchor else { return }
            textLayoutManager.textSelections = navigation.textSelections(interactingAt: p, inContainerAt: start, anchors: [dragAnchor],
                                                                         modifiers: [], selecting: true, bounds: bounds)
        default:
            dragAnchor = nil
        }
        updateSelection()
    }

    /// Highlights from the selection's segments, and the caret for an empty selection.
    private func updateSelection() {
        selectionLayer.subviews.forEach { $0.removeFromSuperview() }
        caretView.isHidden = true
        for selection in textLayoutManager.textSelections {
            for range in selection.textRanges {
                textLayoutManager.enumerateTextSegments(in: range, type: .selection, options: .rangeNotRequired) { _, rect, _, _ in
                    let frame = rect.offsetBy(dx: inset.left, dy: inset.top)
                    if range.isEmpty {
                        caretView.frame = CGRect(x: frame.minX - 1, y: frame.minY, width: 2, height: frame.height)
                        caretView.isHidden = false
                    } else {
                        let highlight = UIView(frame: frame)
                        highlight.backgroundColor = tintColor.withAlphaComponent(0.25)
                        selectionLayer.addSubview(highlight)
                    }
                    return true
                }
            }
        }
    }

    // MARK: Rendering attributes

    /// Gives every `word` a yellow background with rendering attributes, which change the drawing but not
    /// the text or its layout.
    func highlight(_ word: String, on: Bool) {
        let range = textContentStorage.documentRange
        textLayoutManager.removeRenderingAttribute(.backgroundColor, for: range)
        if on {
            let text = (textContentStorage.attributedString?.string ?? "") as NSString
            var search = NSRange(location: 0, length: text.length)
            while true {
                let found = text.range(of: word, options: [], range: search)
                guard found.location != NSNotFound else { break }
                if let s = textLayoutManager.location(range.location, offsetBy: found.location),
                   let e = textLayoutManager.location(s, offsetBy: found.length), let r = NSTextRange(location: s, end: e) {
                    textLayoutManager.addRenderingAttribute(.backgroundColor, value: UIColor.systemYellow.withAlphaComponent(0.6), for: r)
                }
                search = NSRange(location: NSMaxRange(found), length: text.length - NSMaxRange(found))
            }
        }
        setNeedsLayout()
    }

    // MARK: The document

    /// A long document: chapters of paragraphs in several styles, with numbered lists.
    static func document() -> NSAttributedString {
        let doc = NSMutableAttributedString(string: "")
        let body = UIFont.systemFont(ofSize: 17)
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = 8
        let heading = NSMutableParagraphStyle()
        heading.paragraphSpacing = 6
        heading.paragraphSpacingBefore = 14
        let item = NSMutableParagraphStyle()
        item.headIndent = 28
        item.firstLineHeadIndent = 0
        let list = NSTextList(markerFormat: NSTextList.MarkerFormat("{decimal}."), options: 0)
        let sentences = [
            "TextKit 2 lays out text one paragraph at a time, in layout fragments.",
            "The viewport layout controller asks only for the fragments that are on screen, so a long document scrolls without laying out everything first.",
            "Fragments that haven't been laid out yet carry an estimated height, which turns exact as you scroll to them.",
            "Selections are ranges of opaque locations, and NSTextSelectionNavigation moves them by characters, words, lines and paragraphs.",
            "Rendering attributes change how text is drawn, its color or background, without touching the text itself.",
        ]
        for chapter in 1...40 {
            doc.append(NSAttributedString(string: "Chapter \(chapter)\n", attributes: [
                .font: UIFont.boldSystemFont(ofSize: 24), .foregroundColor: UIColor.label, .paragraphStyle: heading,
            ]))
            for n in 0..<3 {
                let text = NSMutableAttributedString(string: (0..<3).map { sentences[(chapter + n + $0) % sentences.count] }.joined(separator: " ") + "\n",
                                                     attributes: [.font: body, .foregroundColor: UIColor.label, .paragraphStyle: paragraph])
                let accent = (text.string as NSString).range(of: "TextKit 2")
                if accent.location != NSNotFound {
                    text.addAttributes([.foregroundColor: UIColor.systemBlue, .font: UIFont.boldSystemFont(ofSize: 17)], range: accent)
                }
                doc.append(text)
            }
            // A list's items, numbered by their place under the list element.
            let items = (1...3).map {
                NSTextListElement(contents: NSAttributedString(string: "List item \($0) of chapter \(chapter)"), textList: list, children: nil)
            }
            let parent = NSTextListElement(children: items, textList: list, nestingLevel: 0)
            for element in items where element.parent === parent {
                let line = NSMutableAttributedString(string: element.attributedString.string.replacingOccurrences(of: "\t", with: " ") + "\n")
                line.addAttributes([.font: body, .foregroundColor: UIColor.secondaryLabel, .paragraphStyle: item],
                                   range: NSRange(location: 0, length: line.length))
                doc.append(line)
            }
        }
        return doc
    }
}

/// Draws one layout fragment.
final class TextKit2FragmentView: UIView {
    let fragment: NSTextLayoutFragment
    var surfaceOrigin: CGPoint = .zero
    var drawnVersion = -1

    init(fragment: NSTextLayoutFragment) {
        self.fragment = fragment
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Changes when the fragment's text, layout or rendering attributes might have.
    func fragmentVersion(of manager: NSTextLayoutManager) -> Int {
        var hasher = Hasher()
        hasher.combine(fragment.textLineFragments.count)
        hasher.combine(fragment.layoutFragmentFrame.width)
        hasher.combine(fragment.layoutFragmentFrame.height)
        var attributes = 0
        manager.enumerateRenderingAttributes(from: fragment.rangeInElement.location, reverse: false) { _, _, range in
            guard fragment.rangeInElement.intersects(range) else { return false }
            attributes += 1
            return true
        }
        hasher.combine(attributes)
        return hasher.finalize()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        if let manager = fragment.textLayoutManager { drawnVersion = fragmentVersion(of: manager) }
        fragment.draw(at: CGPoint(x: -surfaceOrigin.x, y: -surfaceOrigin.y), in: context)
    }
}
