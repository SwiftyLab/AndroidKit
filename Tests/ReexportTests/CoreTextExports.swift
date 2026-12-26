import CoreText

// This file imports only CoreText: CoreGraphics' names below come through its re-export, as on iOS. It doesn't
// import Testing (see ReexportTests.swift).

/// Core Graphics values made through `import CoreText`, next to a line's typographic width.
func geometryThroughCoreText() -> [String] {
    let origin = CGPoint.zero
    let path = CGPath(rect: CGRect(x: 0, y: 0, width: 10, height: 10), transform: nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: ""))
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    _ = path
    return [String(describing: type(of: origin)), String(describing: width)]
}

/// Fonts, paragraph styles and SFNT types under `import CoreText` alone, as iOS code uses them.
func fontsThroughCoreText() -> [String] {
    let font = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
    let descriptor = CTFontCopyFontDescriptor(font)
    let style = CTParagraphStyleCreate(nil, 0)
    let tag: FourCharCode = FourCharCode(kCTFontTableHead)
    var header = sfntDirectory()
    header.numOffsets = 1
    _ = (descriptor, style, header)
    return [String(describing: CTFontGetSize(font)), String(tag)]
}
