[AndroidKit](../../README.md) / [Other frameworks](README.md)

# CoreText, CoreFoundation names and Symbols

CoreText's lines, runs and frames and `CATextLayer`, the CoreFoundation names apps use, and SF Symbols' effects.

On this page:

- [CoreText and text layers](#coretext-and-text-layers)
- [CoreFoundation names](#corefoundation-names)
- [Symbols](#symbols)

## CoreText and text layers

CoreText's lines, runs and frames are set by UIKit's text engine, the TextKit typesetter that labels and text views
use, so a framesetter breaks lines where a `UILabel` of the same width would. `import UIKit` re-exports CoreText, as
on iOS. Its fonts, glyphs and font files are FreeType and HarfBuzz (the `TextEngine` module), on the fonts Android
ships in `/system/fonts` and the ones an app registers.

<details>
<summary>More about CoreText and text layers</summary>

- **Fonts.** `CTFont` is a class, and `UIFont` is its subclass, so a `UIFont` passes to any `CTFont…` function and
  the functions that make fonts (`CTFontCreateWithName`, `…WithFontDescriptor`, `…UIFontForLanguage`,
  `…CopyWithSymbolicTraits`, `…ForString` and the rest) give `UIFont`s once UIKit's engine is there, which work in
  labels too. Names resolve as on iOS where they can: a registered font's PostScript name, the system font's
  `.SFUI-…` names, an installed family name with an optional `-Bold`/`-Italic`… style, and the common iOS families
  mapped to Android's (Helvetica and Arial to the system sans serif, Times and Georgia to its serif, Courier and Menlo
  to its monospace); an unknown name gives the system font, as iOS gives Helvetica. Metrics, names (`CTFontCopyName`
  with every name key, localized names), traits, the character set, languages, tables (`CTFontCopyTable`,
  `CTFontCopyAvailableTables`), OpenType features and variation axes come from the font file.
- **Glyphs.** `CTFontGetGlyphsForCharacters`, advances, bounding and optical rects, vertical translations, glyph
  names, `CTFontCreatePathForGlyph` (the outline as a `CGPath`), `CTFontDrawGlyphs` (outlines filled in the fill
  color; color emoji drawn as images) and `CTFontGetLigatureCaretPositions`.
- **Descriptors and collections.** `CTFontDescriptor` (which `UIFontDescriptor` subclasses) with its attributes,
  matching (`CTFontDescriptorCreateMatchingFontDescriptors`, the async `…WithProgressHandler`), copies with traits,
  family, features and variations; `CTFontCollection` and `CTMutableFontCollection` over the installed fonts, with
  queries, sorting and attribute lists.
- **The font manager.** `CTFontManagerRegisterFontsForURL` and the rest register fonts from files, URLs, data and
  descriptors (for the process, whatever the scope), with iOS's errors and the registered-fonts-changed notification;
  registered fonts work in `UIFont(name:size:)` by PostScript name. As on iOS, the fonts the app's `Info.plist`
  lists under `UIAppFonts` are registered at launch, before the app delegate is made; a listed path the bundle
  doesn't have at that place is found by its file name anywhere in the bundle (BundlePacker doesn't keep Xcode's
  flat layout for every folder), and one it doesn't have at all is skipped with a warning in logcat.
  `CTFontManagerCreateFontDescriptorsFromURL` and `…FromData` read font files without registering them.
- **Lines, runs and frames.** `CTFramesetter…`, `CTFrame…`, `CTLine…` and `CTRun…` as before, plus each run's shaped
  glyphs (`CTRunGetGlyphs`, `…Positions`, `…Advances`, `…StringIndices` and their `…Ptr` forms, base advances,
  status, image bounds, `CTRunDraw`), `CTLineCreateTruncatedLine`, `CTLineCreateJustifiedLine`,
  `CTLineEnumerateCaretOffsets`, `CTLineGetBoundsWithOptions` and `CTTypesetter` (line and cluster breaks).
  `CTLineGetImageBounds` is the glyphs' ink. A frame's line origins follow the paragraph's alignment and indents.
- **Paragraph styles and the rest.** `CTParagraphStyle` with every specifier (UIKit's engine reads it as an
  `NSParagraphStyle`), `CTTextTab`, `CTGlyphInfo`, `CTRubyAnnotation`, `CTRunDelegate` (its width, ascent and descent
  reserve space in the line), the adaptive-image-glyph calls with a `CTAdaptiveImageProviding`, every `kCT…`
  constant and enum, the SFNT table structs, and Foundation's `AttributeScopes.CoreTextAttributes`.

Drawing puts glyphs upright in a y-up user space with the line's origin at the context's `textPosition` (new on
`CGContext` here, the text matrix's translation), as on iOS: flip a UIKit context first. A run is a span of a line
with one set of attributes, and `CTRunGetAttributes` gives the string's own attributes keyed by their names, so it
casts to `[String: Any]` or bridges to `NSDictionary` as on iOS. A run stays valid after its line is released, and
the functions' results are discardable, as C functions' are in Swift.

QuartzCore's `CATextLayer` draws its `string`, a `String` or an `NSAttributedString`, with the same engine: a plain
string in `font` (a `UIFont` or a font name; Helvetica, or the system font where there's none, by default) at
`fontSize` in `foregroundColor`, an attributed string in its own attributes. `isWrapped`, `truncationMode` and
`alignmentMode` work, `fontSize` and `foregroundColor` animate, and the text is drawn on the CPU at
`contentsScale` whenever it changes (in `render(in:)` too). UIKit installs the engine when the app launches, and
every `UIFont` carries it, so text with a font is set before then.

</details>

<details>
<summary>Limits (8 items)</summary>

- **Not there:** `CTFontCopyGraphicsFont`, `CTFontCreateWithGraphicsFont`,
  `CTFontManagerRegisterGraphicsFont`/`…UnregisterGraphicsFont` (there's no `CGFont` yet),
  and `CTFontManagerRegisterFontsWithAssetNames` (no asset catalogs). `AttributedString.AdaptiveImageGlyph` keeps
  its image data; its `contentIdentifier` is made from the data and its `contentDescription` is empty, as
  Android's image decoders don't read either from the image.
  `CTFontManagerRequestFonts` downloads nothing: it reports the descriptors that aren't installed.
- **CoreFoundation types are Swift's,** as elsewhere here (`CFString` is `String`, `CFArray` an array), so the calls
  that hand back an `Unmanaged<CFString>` or `Unmanaged<CFArray>` on iOS (`CTFontCopyLocalizedName`'s language,
  `CTRubyAnnotationCreate`'s texts, the deprecated `…ForURLs` errors) take `Unmanaged<NSString>` and
  `Unmanaged<NSArray>`. `CTRunDelegateCallbacks`' members are Swift closures. The `kCT…` key names are `NSString`s,
  so both `kCTFontAttributeName as NSAttributedString.Key` and `as String` compile, and the calls that take a key also
  take an `NSString`. `kCTForegroundColorAttributeName` takes a `CGColor` or `UIColor`. `kCTUnderlineColorAttributeName`
  and `kCTStrokeColorAttributeName` are UIKit's names (`NSUnderlineColor`, `NSStrokeColor`) rather than iOS's
  `CTUnderlineColor` and `CTStrokeColor`, so the text engine draws them; give them a `UIColor`.
- **PostScript names are made up** as Family-Style (`Roboto-Bold`) for installed fonts, as `UIFont.fontName` gives;
  registered fonts have their own.
- **A font's matrix, variations and feature settings** apply in CoreText's own calls (glyph paths, drawing,
  advances), but are dropped when the font is turned into a `UIFont` for a label or a line.
- **Runs split only at attribute changes,** not at font fallback or bidirectional level changes: a fallback glyph is
  in its run's glyphs.
- **Frames are rectangles:** text is set in the path's bounding box, and the frame attributes are kept but ignored.
  Ruby annotations aren't drawn, a typesetter's offset only shortens the line, and optical bounds are the ink bounds.
- **Before the app launches, text with no font finds no engine:** lines are empty and text layers draw nothing.
- **`CATextLayer.font` is `Any?`,** not `CFTypeRef?`, so a font name can be set as a `String`.
  `allowsFontSubpixelQuantization` is stored only. A text layer's delegate isn't asked to draw.

</details>

## CoreFoundation names

Android's Foundation keeps CoreFoundation to itself, so CoreGraphics (which iOS's re-exports CoreFoundation, and
which UIKit re-exports) declares the names apps use: `CFRange` and `CFRangeMake`, `CFIndex`, `CFNumber`,
`CFAttributedString`, `CFAllocator` with `kCFAllocatorDefault`, `CFURLCreateStringByReplacingPercentEscapes`, the
bundle keys (`kCFBundleVersionKey`, `kCFBundleIdentifierKey`, `kCFBundleNameKey` and the rest) alongside the
`CFString`, `CFArray`, `CFDictionary` and `CFTypeRef` it already had. UIKitFoundationShims adds `NSInteger` and
`NSUInteger` (`Int` and `UInt`, as on iOS). `CFNetworkCopySystemProxySettings` is in Network (see
[Network](network.md)).

<details>
<summary>Limits (2 items)</summary>

- **They're Swift and Foundation types:** `CFString` is `String`, `CFDictionary` a Swift dictionary, `CFAllocator` a
  placeholder class. A file that imports Foundation alone doesn't see them (as with Security's).
- **`import CoreFoundation` is the toolchain's C module,** with the real `CFGetTypeID`, `CFBooleanGetTypeID` and the
  rest, which work on Foundation's objects (an `NSNumber` holding a `Bool` is a `CFBoolean`). Its `CFString` and
  `CFRange` are other types than these, so a file that imports it and UIKit sees both and has to qualify them.

</details>

## Symbols

The SF Symbols effects as values: `BounceSymbolEffect`, `PulseSymbolEffect`, `VariableColorSymbolEffect`,
`ScaleSymbolEffect`, `AppearSymbolEffect`, `DisappearSymbolEffect`, `ReplaceSymbolEffect` (with `MagicReplace`),
`AutomaticSymbolEffect`, `WiggleSymbolEffect`, `RotateSymbolEffect`, `BreatheSymbolEffect`, `DrawOnSymbolEffect`
and `DrawOffSymbolEffect`, with their modifiers (`.up`, `.byLayer`, `.clockwise`, `.custom(angle:)`, …), the
`SymbolEffect` protocols and the static names (`.bounce`, `.replace.downUp`), `SymbolEffectConfiguration`, and
`SymbolEffectOptions` (`.repeat`, `.speed`, `.nonRepeating`, `RepeatBehavior`). An effect keeps what it was built
with, so effects and options compare and hash by their settings, as on iOS.

<details>
<summary>More about Symbols</summary>

`UIImageView.addSymbolEffect` plays them as view animations of the image view
([UIImageView+SymbolEffects.swift](../../Sources/UIKit/Implemented/Views/UIImageView+SymbolEffects.swift)): bounce,
wiggle, pulse, breathe, rotate and variable color move or fade it, with the options' speed and repeats, and call
the completion when they end or are removed; scale, appear, disappear, draw on and draw off hold their end state
until `removeSymbolEffect(ofType:)` or `removeAllSymbolEffects()`.

</details>

<details>
<summary>Limits (3 items)</summary>

- **The whole symbol moves.** Symbols are drawn as one image, so `byLayer`, variable color's layers and magic
  replace's morphing act on all of it, and draw on and draw off fade rather than stroke.
- **Image views only.** Bar button items keep their effects without playing them, a content transition swaps the
  image at once, and SwiftUI's `symbolEffect` does nothing.
- **Defaults.** Bounce and wiggle play once unless the options repeat them; pulse, breathe, rotate and variable color
  repeat until removed. A new effect replaces the one playing.

</details>
