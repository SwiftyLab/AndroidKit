import Foundation

// Markdown in `AttributedString`, which Foundation on Android lacks: `AttributedString(markdown:options:baseURL:)`
// and `AttributedString.MarkdownParsingOptions`. Runs get the `inlinePresentationIntent` attribute (in
// AttributedStringFoundation.swift). The parser reads CommonMark's inline syntax: emphasis (`*`, `_`), strong emphasis
// (`**`, `__`), strikethrough (`~~`), code spans, links, images (their alt text), autolinks and backslash escapes.
// Block syntax (headings, lists, quotes) is left as text, and `.full` reads like `.inlineOnly`, without
// `presentationIntent`.

extension AttributedString {
    public struct MarkdownParsingOptions: Hashable, Sendable {
        public enum InterpretedSyntax: Hashable, Sendable {
            case full
            case inlineOnly
            case inlineOnlyPreservingWhitespace
        }

        public enum FailurePolicy: Hashable, Sendable {
            case throwError
            case returnPartiallyParsedIfPossible
        }

        public var allowsExtendedAttributes: Bool
        public var interpretedSyntax: InterpretedSyntax
        public var failurePolicy: FailurePolicy
        public var languageCode: String?
        public var appliesSourcePositionAttributes: Bool

        public init(
            allowsExtendedAttributes: Bool = false, interpretedSyntax: InterpretedSyntax = .full,
            failurePolicy: FailurePolicy = .throwError, languageCode: String? = nil,
            appliesSourcePositionAttributes: Bool = false
        ) {
            self.allowsExtendedAttributes = allowsExtendedAttributes
            self.interpretedSyntax = interpretedSyntax
            self.failurePolicy = failurePolicy
            self.languageCode = languageCode
            self.appliesSourcePositionAttributes = appliesSourcePositionAttributes
        }
    }

    /// Text styled by its inline Markdown. It doesn't throw: text that isn't valid Markdown reads as plain text.
    public init(markdown: String, options: MarkdownParsingOptions = .init(), baseURL: URL? = nil) throws {
        var source = markdown
        if options.interpretedSyntax != .inlineOnlyPreservingWhitespace {
            // A line break inside a paragraph is a space, and the whitespace around lines goes.
            source = source.split(separator: "\n", omittingEmptySubsequences: true)
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        }
        var parser = _MarkdownInlineParser(
            Array(source), baseURL: baseURL, allowsExtendedAttributes: options.allowsExtendedAttributes)
        self.init()
        for piece in parser.parse() where !piece.text.isEmpty {
            var run = AttributedString(piece.text)
            if !piece.intent.isEmpty { run.inlinePresentationIntent = piece.intent }
            if let link = piece.link { run.link = link }
            append(run)
        }
    }

    /// Text styled by the inline Markdown in UTF-8 `markdown`.
    public init(markdown: Data, options: MarkdownParsingOptions = .init(), baseURL: URL? = nil) throws {
        try self.init(markdown: String(decoding: markdown, as: UTF8.self), options: options, baseURL: baseURL)
    }
}

/// CommonMark's inline parsing, with its delimiter-run rules for emphasis.
struct _MarkdownInlineParser {
    struct Piece {
        var text: String
        var intent: InlinePresentationIntent = []
        var link: URL?
    }

    /// A run of `*`, `_` or `~` that may open or close emphasis, kept until emphasis is resolved.
    struct Delimiter {
        var character: Character
        var count: Int
        let originalCount: Int
        let canOpen: Bool
        let canClose: Bool
        var intent: InlinePresentationIntent = []
        var link: URL?
    }

    enum Item {
        case piece(Piece)
        case delimiter(Delimiter)
    }

    let chars: [Character]
    let baseURL: URL?
    let allowsExtendedAttributes: Bool
    var index = 0

    init(_ chars: [Character], baseURL: URL?, allowsExtendedAttributes: Bool) {
        self.chars = chars
        self.baseURL = baseURL
        self.allowsExtendedAttributes = allowsExtendedAttributes
    }

    mutating func parse() -> [Piece] {
        var items: [Item] = []
        var text = ""
        func flush() {
            if !text.isEmpty { items.append(.piece(Piece(text: text))) }
            text = ""
        }
        while index < chars.count {
            let c = chars[index]
            switch c {
            case "\\" where index + 1 < chars.count && chars[index + 1].isASCII && chars[index + 1].isPunctuationOrSymbol:
                text.append(chars[index + 1])
                index += 2
            case "`":
                if let code = codeSpan() {
                    flush()
                    items.append(.piece(Piece(text: code, intent: .code)))
                } else {
                    // An unmatched run of backticks is text.
                    while index < chars.count && chars[index] == "`" { text.append("`"); index += 1 }
                }
            case "*", "_", "~":
                flush()
                items.append(.delimiter(delimiterRun()))
            case "!" where index + 1 < chars.count && chars[index + 1] == "[":
                if let pieces = link(at: index + 1, image: true) {
                    flush()
                    items += pieces.map { .piece($0) }
                } else {
                    text.append(c)
                    index += 1
                }
            case "^" where allowsExtendedAttributes && index + 1 < chars.count && chars[index + 1] == "[":
                // `^[text](attributes)`: the attributes are Apple's own (inflection, morphology); keep the text.
                if var pieces = link(at: index + 1, image: false) {
                    flush()
                    for i in pieces.indices { pieces[i].link = nil }
                    items += pieces.map { .piece($0) }
                } else {
                    text.append(c)
                    index += 1
                }
            case "[":
                if let pieces = link(at: index, image: false) {
                    flush()
                    items += pieces.map { .piece($0) }
                } else {
                    text.append(c)
                    index += 1
                }
            case "<":
                if let url = autolink() {
                    flush()
                    items.append(.piece(Piece(text: url.absoluteString, link: url)))
                } else {
                    text.append(c)
                    index += 1
                }
            default:
                text.append(c)
                index += 1
            }
        }
        flush()
        return Self.resolveEmphasis(items)
    }

    /// A code span at `index`, which is a backtick: its text, or nil when no run of as many backticks closes it.
    mutating func codeSpan() -> String? {
        var length = 0
        while index + length < chars.count && chars[index + length] == "`" { length += 1 }
        var i = index + length
        while i < chars.count {
            if chars[i] == "`" {
                var closing = 0
                while i + closing < chars.count && chars[i + closing] == "`" { closing += 1 }
                if closing == length {
                    var content = String(chars[(index + length)..<i]).replacingOccurrences(of: "\n", with: " ")
                    if content.count >= 2, content.first == " ", content.last == " ",
                        content.contains(where: { $0 != " " })
                    {
                        content = String(content.dropFirst().dropLast())
                    }
                    index = i + closing
                    return content
                }
                i += closing
            } else {
                i += 1
            }
        }
        return nil
    }

    /// The run of delimiter characters at `index`, with whether it can open and close emphasis.
    mutating func delimiterRun() -> Delimiter {
        let c = chars[index]
        let start = index
        while index < chars.count && chars[index] == c { index += 1 }
        let before: Character? = start > 0 ? chars[start - 1] : nil
        let after: Character? = index < chars.count ? chars[index] : nil
        func isSpace(_ c: Character?) -> Bool { c.map { $0.isWhitespace } ?? true }
        func isPunctuation(_ c: Character?) -> Bool { c.map { $0.isPunctuationOrSymbol } ?? false }
        let leftFlanking = !isSpace(after) && (!isPunctuation(after) || isSpace(before) || isPunctuation(before))
        let rightFlanking = !isSpace(before) && (!isPunctuation(before) || isSpace(after) || isPunctuation(after))
        let canOpen, canClose: Bool
        if c == "_" {
            canOpen = leftFlanking && (!rightFlanking || isPunctuation(before))
            canClose = rightFlanking && (!leftFlanking || isPunctuation(after))
        } else {
            canOpen = leftFlanking
            canClose = rightFlanking
        }
        let count = index - start
        return Delimiter(character: c, count: count, originalCount: count, canOpen: canOpen, canClose: canClose)
    }

    /// The link (or image) whose `[` is at `start`: its text's pieces, linked, with `index` past it; nil when
    /// what follows isn't a link.
    mutating func link(at start: Int, image: Bool) -> [Piece]? {
        // The matching `]`, skipping escapes and code spans.
        var depth = 0
        var i = start
        var close: Int?
        while i < chars.count {
            switch chars[i] {
            case "\\": i += 1
            case "[": depth += 1
            case "]":
                depth -= 1
                if depth == 0 { close = i }
            default: break
            }
            if close != nil { break }
            i += 1
        }
        guard let close, close + 1 < chars.count, chars[close + 1] == "(" else { return nil }
        // The destination: `<…>` or text with balanced parentheses, then an optional title, then `)`.
        var j = close + 2
        while j < chars.count && chars[j].isWhitespace { j += 1 }
        var destination = ""
        if j < chars.count && chars[j] == "<" {
            j += 1
            while j < chars.count && chars[j] != ">" && chars[j] != "\n" { destination.append(chars[j]); j += 1 }
            guard j < chars.count, chars[j] == ">" else { return nil }
            j += 1
        } else {
            var parens = 0
            while j < chars.count && !chars[j].isWhitespace {
                if chars[j] == "\\", j + 1 < chars.count, chars[j + 1].isPunctuationOrSymbol {
                    destination.append(chars[j + 1])
                    j += 2
                    continue
                }
                if chars[j] == "(" { parens += 1 }
                if chars[j] == ")" {
                    if parens == 0 { break }
                    parens -= 1
                }
                destination.append(chars[j])
                j += 1
            }
        }
        while j < chars.count && chars[j].isWhitespace { j += 1 }
        let titleClosers: [Character: Character] = ["\"": "\"", "'": "'", "(": ")"]
        if j < chars.count, let quote = titleClosers[chars[j]] {
            j += 1
            while j < chars.count && chars[j] != quote { j += 1 }
            guard j < chars.count else { return nil }
            j += 1
            while j < chars.count && chars[j].isWhitespace { j += 1 }
        }
        guard j < chars.count, chars[j] == ")" else { return nil }

        var inner = _MarkdownInlineParser(
            Array(chars[(start + 1)..<close]), baseURL: baseURL, allowsExtendedAttributes: allowsExtendedAttributes)
        var pieces = inner.parse()
        index = j + 1
        if !image, let url = URL(string: destination, relativeTo: baseURL) {
            let link = baseURL == nil ? url : url.absoluteURL
            for k in pieces.indices where pieces[k].link == nil { pieces[k].link = link }
        }
        return pieces
    }

    /// An autolink, `<scheme:…>`, at `index`: its URL, with `index` past it.
    mutating func autolink() -> URL? {
        var j = index + 1
        var text = ""
        while j < chars.count && chars[j] != ">" {
            if chars[j].isWhitespace || chars[j] == "<" { return nil }
            text.append(chars[j])
            j += 1
        }
        guard j < chars.count, let colon = text.firstIndex(of: ":"), colon != text.startIndex,
            text[..<colon].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+.-".contains($0)) }),
            let url = URL(string: text)
        else { return nil }
        index = j + 1
        return url
    }

    /// CommonMark's "process emphasis": pairs closers with the nearest openers before them, styles what's between,
    /// and turns delimiters left unpaired into text.
    static func resolveEmphasis(_ input: [Item]) -> [Piece] {
        var items = input
        var closer = 0
        while closer < items.count {
            guard case .delimiter(var close) = items[closer], close.canClose, close.count > 0 else {
                closer += 1
                continue
            }
            var opener = closer - 1
            var matched = false
            while opener >= 0 {
                if case .delimiter(var open) = items[opener], open.character == close.character, open.canOpen,
                    open.count > 0
                {
                    let used: Int
                    if close.character == "~" {
                        // Strikethrough takes `~` or `~~` on both sides.
                        guard open.count == close.count, open.count <= 2 else { opener -= 1; continue }
                        used = open.count
                    } else {
                        // The "rule of three" for runs that can both open and close.
                        if (open.canClose || close.canOpen), (open.originalCount + close.originalCount) % 3 == 0,
                            !(open.originalCount % 3 == 0 && close.originalCount % 3 == 0)
                        {
                            opener -= 1
                            continue
                        }
                        used = open.count >= 2 && close.count >= 2 ? 2 : 1
                    }
                    let intent: InlinePresentationIntent =
                        close.character == "~" ? .strikethrough : used == 2 ? .stronglyEmphasized : .emphasized
                    for k in (opener + 1)..<closer {
                        switch items[k] {
                        case .piece(var piece):
                            piece.intent.formUnion(intent)
                            items[k] = .piece(piece)
                        case .delimiter(var inner):
                            // Delimiters inside the pair can no longer pair; they read as styled text.
                            inner.intent.formUnion(intent)
                            items[k] = .piece(Piece(
                                text: String(repeating: inner.character, count: inner.count), intent: inner.intent,
                                link: inner.link))
                        }
                    }
                    open.count -= used
                    close.count -= used
                    items[opener] = .delimiter(open)
                    items[closer] = .delimiter(close)
                    matched = true
                    break
                }
                opener -= 1
            }
            if !matched || close.count == 0 { closer += 1 }
        }
        var pieces: [Piece] = []
        for item in items {
            switch item {
            case .piece(let piece): pieces.append(piece)
            case .delimiter(let delimiter) where delimiter.count > 0:
                pieces.append(Piece(
                    text: String(repeating: delimiter.character, count: delimiter.count), intent: delimiter.intent,
                    link: delimiter.link))
            case .delimiter: break
            }
        }
        return pieces
    }
}

extension Character {
    /// ASCII punctuation and Unicode punctuation and symbols, as CommonMark's flanking rules count them.
    fileprivate var isPunctuationOrSymbol: Bool { isPunctuation || isSymbol }
}
