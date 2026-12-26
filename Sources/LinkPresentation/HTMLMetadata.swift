import Foundation

/// The link preview details a web page declares in its head: Open Graph and Twitter card `<meta>` tags, the
/// `<title>`, and `<link rel="icon">`-style icons. A forgiving scanner, not an HTML parser: it reads tags until
/// the body starts and ignores what it doesn't understand.
struct HTMLMetadata: Equatable {
    var title: String?
    var imageURL: URL?
    var iconURL: URL?
    var videoURL: URL?
    /// The charset a `<meta charset>` or `http-equiv` tag names.
    var charset: String?

    init(title: String? = nil, imageURL: URL? = nil, iconURL: URL? = nil, videoURL: URL? = nil, charset: String? = nil) {
        self.title = title
        self.imageURL = imageURL
        self.iconURL = iconURL
        self.videoURL = videoURL
        self.charset = charset
    }

    /// Reads `html`, resolving relative URLs against `baseURL` (or a `<base href>`).
    init(html: String, baseURL: URL?) {
        var meta: [String: String] = [:]
        var icons: [(rank: Int, href: String)] = []
        var titleText: String?
        var base = baseURL
        var charset: String?

        let scalars = Array(html.unicodeScalars)
        var i = 0
        while i < scalars.count {
            guard scalars[i] == "<" else { i += 1; continue }
            // Comments.
            if Self.matches(scalars, at: i, "<!--") {
                i = Self.find(scalars, "-->", from: i + 4).map { $0 + 3 } ?? scalars.count
                continue
            }
            guard let end = Self.tagEnd(scalars, from: i + 1) else { break }
            let inner = String(String.UnicodeScalarView(scalars[(i + 1)..<end]))
            i = end + 1
            // Closing tags and declarations (`<!DOCTYPE>`) say nothing here.
            if inner.hasPrefix("/") || inner.hasPrefix("!") || inner.hasPrefix("?") { continue }
            let (name, attributes) = Self.parseTag(inner)
            switch name {
            case "meta":
                if let set = attributes["charset"] { charset = set }
                if attributes["http-equiv"]?.lowercased() == "content-type", let content = attributes["content"],
                   let range = content.lowercased().range(of: "charset=") {
                    charset = String(content[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                }
                guard let key = (attributes["property"] ?? attributes["name"] ?? attributes["itemprop"])?.lowercased(),
                      let content = attributes["content"], !content.isEmpty, meta[key] == nil else { continue }
                meta[key] = Self.decodeEntities(content)
            case "link":
                guard let rel = attributes["rel"]?.lowercased(), let href = attributes["href"], !href.isEmpty else { continue }
                let rels = rel.split(whereSeparator: \.isWhitespace)
                if rels.contains("apple-touch-icon") || rels.contains("apple-touch-icon-precomposed") {
                    icons.append((0, href))
                } else if rels.contains("icon") {
                    icons.append((attributes["type"]?.contains("svg") == true ? 2 : 1, href))
                }
            case "base":
                if let href = attributes["href"], let url = URL(string: href, relativeTo: baseURL) { base = url.absoluteURL }
            case "title":
                guard titleText == nil else { continue }
                let close = Self.find(scalars, "</", from: i) ?? scalars.count
                let text = String(String.UnicodeScalarView(scalars[i..<close]))
                titleText = Self.decodeEntities(text).split(whereSeparator: \.isWhitespace).joined(separator: " ")
                i = close
            case "script", "style", "noscript", "template":
                i = Self.find(scalars, "</" + name, from: i) ?? scalars.count
            case "body":
                i = scalars.count
            default:
                break
            }
        }

        func resolve(_ string: String?) -> URL? {
            guard let string = string?.trimmingCharacters(in: .whitespacesAndNewlines), !string.isEmpty else { return nil }
            return URL(string: string, relativeTo: base)?.absoluteURL
        }
        let title = meta["og:title"] ?? meta["twitter:title"] ?? titleText
        self.title = (title?.isEmpty ?? true) ? nil : title
        imageURL = resolve(meta["og:image:secure_url"] ?? meta["og:image"] ?? meta["og:image:url"]
            ?? meta["twitter:image"] ?? meta["twitter:image:src"] ?? meta["image"])
        videoURL = resolve(meta["og:video:secure_url"] ?? meta["og:video"] ?? meta["og:video:url"])
        // Apple touch icons are the largest bitmaps; SVG icons last, as few decoders read them.
        iconURL = resolve(icons.min { $0.rank < $1.rank }?.href)
        self.charset = charset
    }

    /// The text of a page's bytes, in the charset the response or the page names, else UTF-8, else Latin-1.
    static func decode(_ data: Data, textEncodingName: String?) -> String {
        if let name = textEncodingName, let encoding = encoding(named: name), let text = String(data: data, encoding: encoding) {
            return text
        }
        // A `<meta charset>` in the first kilobytes, read as ASCII.
        let head = String(decoding: data.prefix(4096), as: UTF8.self)
        if let named = HTMLMetadata(html: head, baseURL: nil).charset, let encoding = encoding(named: named),
           let text = String(data: data, encoding: encoding) {
            return text
        }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }

    static func encoding(named name: String) -> String.Encoding? {
        switch name.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "\"' ;")) {
        case "utf-8", "utf8": .utf8
        case "iso-8859-1", "latin1", "latin-1": .isoLatin1
        case "windows-1252", "cp1252": .windowsCP1252
        case "us-ascii", "ascii": .ascii
        case "utf-16": .utf16
        case "utf-16le": .utf16LittleEndian
        case "utf-16be": .utf16BigEndian
        case "shift_jis", "shift-jis", "sjis": .shiftJIS
        case "euc-jp": .japaneseEUC
        default: nil
        }
    }

    // MARK: Scanning

    private static func matches(_ s: [Unicode.Scalar], at i: Int, _ text: String) -> Bool {
        var j = i
        for c in text.unicodeScalars {
            guard j < s.count, s[j] == c else { return false }
            j += 1
        }
        return true
    }

    /// The index where `text` next starts, ignoring ASCII case.
    private static func find(_ s: [Unicode.Scalar], _ text: String, from start: Int) -> Int? {
        let needle = Array(text.lowercased().unicodeScalars)
        guard !needle.isEmpty, s.count >= needle.count else { return nil }
        var i = start
        while i <= s.count - needle.count {
            var k = 0
            while k < needle.count, lower(s[i + k]) == needle[k] { k += 1 }
            if k == needle.count { return i }
            i += 1
        }
        return nil
    }

    private static func lower(_ c: Unicode.Scalar) -> Unicode.Scalar {
        ("A"..."Z").contains(c) ? Unicode.Scalar(c.value + 32)! : c
    }

    /// The `>` that ends a tag, skipping any inside quoted attribute values.
    private static func tagEnd(_ s: [Unicode.Scalar], from start: Int) -> Int? {
        var quote: Unicode.Scalar?
        var i = start
        while i < s.count {
            let c = s[i]
            if let q = quote {
                if c == q { quote = nil }
            } else if c == "\"" || c == "'" {
                quote = c
            } else if c == ">" {
                return i
            }
            i += 1
        }
        return nil
    }

    /// A tag's lowercase name and its attributes (names lowercase, values unquoted, entities left as they are
    /// except in `content`, which the caller decodes).
    static func parseTag(_ inner: String) -> (String, [String: String]) {
        let s = Array(inner.unicodeScalars)
        var i = 0
        func skipSpace() { while i < s.count, s[i].properties.isWhitespace || s[i] == "/" { i += 1 } }
        func word() -> String {
            var out = String.UnicodeScalarView()
            while i < s.count, !s[i].properties.isWhitespace, s[i] != "=", s[i] != ">", s[i] != "/" {
                out.append(s[i])
                i += 1
            }
            return String(out).lowercased()
        }
        skipSpace()
        let name = word()
        var attributes: [String: String] = [:]
        while i < s.count {
            skipSpace()
            let key = word()
            guard !key.isEmpty else { i += 1; continue }
            while i < s.count, s[i].properties.isWhitespace { i += 1 }
            var value = ""
            if i < s.count, s[i] == "=" {
                i += 1
                while i < s.count, s[i].properties.isWhitespace { i += 1 }
                if i < s.count, s[i] == "\"" || s[i] == "'" {
                    let q = s[i]
                    i += 1
                    var out = String.UnicodeScalarView()
                    while i < s.count, s[i] != q { out.append(s[i]); i += 1 }
                    i += 1
                    value = String(out)
                } else {
                    var out = String.UnicodeScalarView()
                    while i < s.count, !s[i].properties.isWhitespace { out.append(s[i]); i += 1 }
                    value = String(out)
                }
            }
            if attributes[key] == nil { attributes[key] = key == "href" ? decodeEntities(value) : value }
        }
        return (name, attributes)
    }

    /// Replaces the common named entities and numeric character references.
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let named: [String: String] = [
            "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{A0}", "ndash": "\u{2013}",
            "mdash": "\u{2014}", "hellip": "\u{2026}", "rsquo": "\u{2019}", "lsquo": "\u{2018}", "rdquo": "\u{201D}",
            "ldquo": "\u{201C}", "copy": "\u{A9}", "reg": "\u{AE}", "trade": "\u{2122}", "middot": "\u{B7}",
            "bull": "\u{2022}", "laquo": "\u{AB}", "raquo": "\u{BB}",
        ]
        var out = ""
        var rest = Substring(text)
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            let after = rest[rest.index(after: amp)...]
            guard let semi = after.prefix(12).firstIndex(of: ";") else {
                out += "&"
                rest = after
                continue
            }
            let entity = String(after[..<semi])
            var replacement: String?
            if entity.hasPrefix("#x") || entity.hasPrefix("#X") {
                replacement = UInt32(entity.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String($0) }
            } else if entity.hasPrefix("#") {
                replacement = UInt32(entity.dropFirst()).flatMap(Unicode.Scalar.init).map { String($0) }
            } else {
                replacement = named[entity.lowercased()]
            }
            if let replacement {
                out += replacement
                rest = after[after.index(after: semi)...]
            } else {
                out += "&"
                rest = after
            }
        }
        out += rest
        return out
    }
}
