import UIKit

/// Text services: spell checking (red underlines while editing and UITextChecker), find and replace in a text
/// view, the formatting panel, a custom UITextInput view that gets selection and the edit menu from
/// UITextInteraction, a field with its own keyboard (`inputView`), the font picker and a custom edit menu item.
final class TextServicesDemoViewController: UIViewController, UIFontPickerViewControllerDelegate {
    private let notesView = UITextView()
    private let checkerLabel = UILabel()
    private let tokenView = TokenTextView()
    private let pinField = UITextField()
    private let fontLabel = UILabel()
    private let scrollView = UIScrollView()
    private let column = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Text services"
        view.backgroundColor = .systemGroupedBackground

        notesView.font = .systemFont(ofSize: 18)
        notesView.text = "Tap here to edit. Misspeled words get a red underline: tap one for corectons. "
            + "Use Find to search this text and Format to style the selection."
        notesView.allowsEditingTextAttributes = true
        notesView.isFindInteractionEnabled = true
        notesView.layer.cornerRadius = 8
        notesView.backgroundColor = .secondarySystemGroupedBackground
        notesView.heightAnchor.constraint(equalToConstant: 160).isActive = true

        let find = button("Find") { [weak self] in self?.notesView.findInteraction?.presentFindNavigator(showingReplace: true) }
        let format = button("Format") { [weak self] in self?.showFormatting() }
        let fonts = button("Fonts") { [weak self] in self?.showFontPicker() }
        let check = button("Check") { [weak self] in self?.runChecker() }
        let buttons = UIStackView(arrangedSubviews: [find, format, fonts, check])
        buttons.distribution = .fillEqually

        checkerLabel.numberOfLines = 0
        checkerLabel.font = .preferredFont(forTextStyle: .footnote)
        checkerLabel.textColor = .secondaryLabel
        checkerLabel.text = "UITextChecker: tap Check."

        let tokenCaption = caption("A custom UITextInput view with UITextInteraction (double tap a word, long press):")
        tokenView.text = "custom text input view"
        tokenView.heightAnchor.constraint(equalToConstant: 44).isActive = true
        tokenView.addInteraction(UITextInteraction(for: .editable))

        let pinCaption = caption("A text field with its own keyboard (inputView):")
        pinField.borderStyle = .roundedRect
        pinField.placeholder = "PIN"
        pinField.inputView = PinPad(field: pinField)

        fontLabel.text = "Picked font: none"
        fontLabel.font = .systemFont(ofSize: 17)

        for v in [notesView, buttons, checkerLabel, tokenCaption, tokenView, pinCaption, pinField, fontLabel] as [UIView] {
            column.addArrangedSubview(v)
        }
        column.axis = .vertical
        column.spacing = 12
        column.translatesAutoresizingMaskIntoConstraints = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.keyboardDismissMode = .interactive
        view.addSubview(scrollView)
        scrollView.addSubview(column)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            column.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            column.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            column.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
            column.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // A custom item in the text view's edit menu, through the deprecated menu controller.
        UIMenuController.shared.menuItems = [UIMenuItem(title: "Shout", action: Selector("shout:"))]
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        UIMenuController.shared.menuItems = nil
    }

    #if !os(Android)
    @objc(shout:)
    #endif
    func shout(_ sender: Any?) {
        let range = notesView.selectedRange
        guard range.length > 0 else { return }
        let text = (notesView.text as NSString).substring(with: range).uppercased()
        notesView.textStorage(replacing: range, with: text)
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    private func caption(_ text: String) -> UILabel {
        let l = UILabel()
        l.text = text
        l.numberOfLines = 0
        l.font = .preferredFont(forTextStyle: .footnote)
        l.textColor = .secondaryLabel
        return l
    }

    private func runChecker() {
        let checker = UITextChecker()
        let text = notesView.text ?? ""
        // The app's language, as the checker names it (en_US).
        let preferred = (Locale.preferredLanguages.first ?? "en-US").replacingOccurrences(of: "-", with: "_")
        let available = UITextChecker.availableLanguages
        let language = available.first { $0 == preferred }
            ?? available.first { $0.hasPrefix(String(preferred.prefix(2))) } ?? available.first ?? "en_US"
        var found: [String] = []
        var offset = 0
        let length = (text as NSString).length
        while offset < length, found.count < 5 {
            let r = checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: length), startingAt: offset, wrap: false, language: language)
            guard r.location != NSNotFound else { break }
            let word = (text as NSString).substring(with: r)
            let guesses = checker.guesses(forWordRange: r, in: text, language: language) ?? []
            found.append(guesses.isEmpty ? word : "\(word) → \(guesses.prefix(2).joined(separator: ", "))")
            offset = r.location + r.length
        }
        checkerLabel.text = UITextChecker.availableLanguages.isEmpty
            ? "UITextChecker: no spell checker on this device."
            : "UITextChecker (\(language)): " + (found.isEmpty ? "no misspelled words." : found.joined(separator: "; "))
    }

    private func showFormatting() {
        // The panel works on the text view that's first responder when it's made.
        if !notesView.isFirstResponder { notesView.becomeFirstResponder() }
        if notesView.selectedRange.length == 0 { notesView.selectedRange = NSRange(location: 0, length: min(9, (notesView.text as NSString).length)) }
        present(UITextFormattingViewController(), animated: true)
    }

    private func showFontPicker() {
        let picker = UIFontPickerViewController()
        picker.delegate = self
        present(picker, animated: true)
    }

    func fontPickerViewControllerDidPickFont(_ viewController: UIFontPickerViewController) {
        if let family = viewController.selectedFontDescriptor?.object(forKey: .family) as? String {
            fontLabel.text = "Picked font: \(family)"
            fontLabel.font = UIFont(name: family, size: 17) ?? .systemFont(ofSize: 17)
        }
        viewController.dismiss(animated: true)
    }

    func fontPickerViewControllerDidCancel(_ viewController: UIFontPickerViewController) {
        viewController.dismiss(animated: true)
    }
}

private extension UITextView {
    /// Replaces a range as typing would, keeping the attributes around it.
    func textStorage(replacing range: NSRange, with text: String) {
        selectedRange = range
        insertText(text)
    }
}

/// A keypad for digits that types into its field.
private final class PinPad: UIInputView {
    private weak var field: UITextField?

    init(field: UITextField) {
        self.field = field
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 220), inputViewStyle: .keyboard)
        let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "Done", "0", "⌫"]
        let grid = UIStackView()
        grid.axis = .vertical
        grid.distribution = .fillEqually
        grid.spacing = 6
        for row in 0..<4 {
            let line = UIStackView()
            line.distribution = .fillEqually
            line.spacing = 6
            for key in keys[row * 3..<row * 3 + 3] {
                let b = UIButton(type: .system)
                b.setTitle(key, for: .normal)
                b.titleLabel?.font = .systemFont(ofSize: 24)
                b.backgroundColor = .systemBackground
                b.layer.cornerRadius = 6
                b.addAction(UIAction { [weak self] _ in self?.tap(key) }, for: .touchUpInside)
                line.addArrangedSubview(b)
            }
            grid.addArrangedSubview(line)
        }
        grid.translatesAutoresizingMaskIntoConstraints = false
        addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            grid.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            grid.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            grid.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    private func tap(_ key: String) {
        guard let field else { return }
        switch key {
        case "⌫": field.deleteBackward()
        case "Done": field.resignFirstResponder()
        default: field.insertText(key)
        }
    }
}

// MARK: A custom text input view

private final class TokenPosition: UITextPosition {
    let offset: Int
    init(_ offset: Int) { self.offset = offset }
}

private final class TokenRange: UITextRange {
    let range: NSRange
    init(_ range: NSRange) { self.range = range }
    override var start: UITextPosition { TokenPosition(range.location) }
    override var end: UITextPosition { TokenPosition(range.location + range.length) }
    override var isEmpty: Bool { range.length == 0 }
}

private final class TokenSelectionRect: UITextSelectionRect {
    let r: CGRect
    let starts: Bool
    let ends: Bool
    init(_ r: CGRect, starts: Bool, ends: Bool) { self.r = r; self.starts = starts; self.ends = ends }
    override var rect: CGRect { r }
    override var containsStart: Bool { starts }
    override var containsEnd: Bool { ends }
}

/// One line of monospaced text that implements UITextInput itself; UITextInteraction gives it the caret,
/// selection handles, loupe and edit menu.
private final class TokenTextView: UIView, UITextInput {
    private let label = UILabel()
    private let font = UIFont.monospacedSystemFont(ofSize: 18, weight: .regular)
    private let inset: CGFloat = 10
    private var selection = NSRange(location: 0, length: 0)
    var text = "" { didSet { label.text = text } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 8
        label.font = font
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = CGRect(x: inset, y: 0, width: bounds.width - 2 * inset, height: bounds.height)
    }

    override var canBecomeFirstResponder: Bool { true }

    private var length: Int { (text as NSString).length }
    private var charWidth: CGFloat { ("M" as NSString).size(withAttributes: [.font: font]).width }
    private func x(_ offset: Int) -> CGFloat { inset + CGFloat(offset) * charWidth }
    private func clamp(_ o: Int) -> Int { max(0, min(length, o)) }
    private func off(_ p: UITextPosition) -> Int { (p as? TokenPosition)?.offset ?? 0 }
    private func nsRange(_ r: UITextRange) -> NSRange { (r as? TokenRange)?.range ?? NSRange(location: 0, length: 0) }

    private func setSelection(_ r: NSRange) {
        inputDelegate?.selectionWillChange(self)
        selection = r
        inputDelegate?.selectionDidChange(self)
    }

    // UIKeyInput
    var hasText: Bool { !text.isEmpty }
    func insertText(_ string: String) { replace(TokenRange(selection), withText: string) }
    func deleteBackward() {
        if selection.length > 0 { replace(TokenRange(selection), withText: "") }
        else if selection.location > 0 { replace(TokenRange(NSRange(location: selection.location - 1, length: 1)), withText: "") }
    }

    // UITextInput
    func text(in range: UITextRange) -> String? { (text as NSString).substring(with: nsRange(range)) }
    func replace(_ range: UITextRange, withText newText: String) {
        let r = nsRange(range)
        inputDelegate?.textWillChange(self)
        text = (text as NSString).replacingCharacters(in: r, with: newText)
        selection = NSRange(location: r.location + (newText as NSString).length, length: 0)
        inputDelegate?.textDidChange(self)
    }
    var selectedTextRange: UITextRange? {
        get { TokenRange(selection) }
        set { setSelection(newValue.map(nsRange) ?? NSRange(location: length, length: 0)) }
    }
    var markedTextRange: UITextRange? { nil }
    var markedTextStyle: [NSAttributedString.Key: Any]?
    func setMarkedText(_ markedText: String?, selectedRange: NSRange) { insertText(markedText ?? "") }
    func unmarkText() {}
    var beginningOfDocument: UITextPosition { TokenPosition(0) }
    var endOfDocument: UITextPosition { TokenPosition(length) }
    func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
        let a = off(fromPosition), b = off(toPosition)
        return TokenRange(NSRange(location: min(a, b), length: abs(b - a)))
    }
    func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
        let o = off(position) + offset
        return o < 0 || o > length ? nil : TokenPosition(o)
    }
    func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int) -> UITextPosition? {
        switch direction {
        case .left: return self.position(from: position, offset: -offset)
        case .right: return self.position(from: position, offset: offset)
        default: return nil
        }
    }
    func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult {
        let a = off(position), b = off(other)
        return a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
    }
    func offset(from: UITextPosition, to toPosition: UITextPosition) -> Int { off(toPosition) - off(from) }
    weak var inputDelegate: (any UITextInputDelegate)?
    lazy var tokenizer: any UITextInputTokenizer = UITextInputStringTokenizer(textInput: self)
    func position(within range: UITextRange, farthestIn direction: UITextLayoutDirection) -> UITextPosition? {
        direction == .left || direction == .up ? range.start : range.end
    }
    func characterRange(byExtending position: UITextPosition, in direction: UITextLayoutDirection) -> UITextRange? {
        direction == .left ? textRange(from: beginningOfDocument, to: position) : textRange(from: position, to: endOfDocument)
    }
    func baseWritingDirection(for position: UITextPosition, in direction: UITextStorageDirection) -> NSWritingDirection { .leftToRight }
    func setBaseWritingDirection(_ writingDirection: NSWritingDirection, for range: UITextRange) {}
    func firstRect(for range: UITextRange) -> CGRect {
        let r = nsRange(range)
        return CGRect(x: x(r.location), y: (bounds.height - font.lineHeight) / 2, width: CGFloat(r.length) * charWidth, height: font.lineHeight)
    }
    func caretRect(for position: UITextPosition) -> CGRect {
        CGRect(x: x(off(position)) - 1, y: (bounds.height - font.lineHeight) / 2, width: 2, height: font.lineHeight)
    }
    func selectionRects(for range: UITextRange) -> [UITextSelectionRect] {
        [TokenSelectionRect(firstRect(for: range), starts: true, ends: true)]
    }
    func closestPosition(to point: CGPoint) -> UITextPosition? {
        TokenPosition(clamp(Int(((point.x - inset) / charWidth).rounded())))
    }
    func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? {
        let r = nsRange(range)
        return TokenPosition(max(r.location, min(r.location + r.length, off(closestPosition(to: point)!))))
    }
    func characterRange(at point: CGPoint) -> UITextRange? {
        let o = clamp(Int(((point.x - inset) / charWidth).rounded(.down)))
        return o < length ? TokenRange(NSRange(location: o, length: 1)) : nil
    }
    var textInputView: UIView { self }
    var isEditable: Bool { true }
}

#if os(Android)
extension TextServicesDemoViewController: SelectorPerforming {
    func perform(_ selector: Selector, with sender: Any?) {
        if selector == "shout:" { shout(sender) }
    }
}
#endif
