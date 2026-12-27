[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Text, TextKit and text input

Text drawing and layout, TextKit 1 and 2, the input method bridge and the text services (spell checking, find and
replace).

On this page:

- [Text](#text)
- [TextKit 2](#textkit-2)
- [Text input](#text-input)
- [Text services](#text-services)

## Text

TextEngine finds the system's fonts, shapes text with HarfBuzz, rasterizes it with FreeType and lays out paragraphs,
with fallback fonts and color emoji.

<details>
<summary>More about Text</summary>

[TextEngine](../../Sources/TextEngine) reads the system's font list through `ASystemFontIterator`, which opens
every installed font, so [FontListCache](../../Sources/UIKitPlatform/FontListCache.swift) keeps the list in the
app's code cache folder for later launches, until the system build or the font folders' modification times
change or a font is gone. TextEngine opens each face in FreeType (outlines, rasterizing) and HarfBuzz
(shaping, with the font's file mapped rather than read into memory), lays out paragraphs with line
breaking, alignment and truncation, and falls back to other fonts for characters a face lacks. Fonts are
chosen per grapheme cluster (`TextLayout.itemize`), so a combining mark or a ZWJ sequence never splits
between faces, and a cluster in emoji presentation (an emoji-default character, a VS16 selector, a keycap,
a ZWJ sequence) uses a color emoji font that has its base character
(`FontCollection.emojiFallback`) even when the primary face has a text glyph for it. Android
lists its variable fonts only once, at regular weight, so `FontCollection` makes the bold and italic
instances itself through the `wght` and `ital` (or `slnt`) axes. System fonts use the device's default sans-serif,
which `AFontMatcher` names: Roboto, or the manufacturer's own font. Roboto's condensed entries are filed as a separate
"Roboto Condensed" family, which `UIFont.systemFont(ofSize:weight:width:)` uses. With no font files at all
(a Linux test host without any), text draws nothing but still measures, at half an em a character and the
font's fallback line height, so labels and Auto Layout keep working.

Color emoji are painted in Swift from HarfBuzz's paint callbacks (`ColorGlyphPainter` in
[Sources/TextEngine](../../Sources/TextEngine)). That covers COLRv1 fonts (Noto Color Emoji on Android 13 and later)
with gradients and blend modes, and CBDT/sbix bitmap fonts, whose PNGs are decoded through
`FontFace.pngDecoder`, which UIKit sets to the platform's `AImageDecoder`, and all of COLRv1's blend
modes, the HSL ones (hue, saturation, color, luminosity) included. Color glyphs are drawn as images, faded
by the text color's alpha, except that COLR `foreground` paints take the text color (glyphs that have them
are cached per color). Text shadows (`NSShadow`) fall under color glyphs too, shaped by their alpha.

TextKit 1 ([Implemented/Text/TextKit](../../Sources/UIKit/Implemented/Text/TextKit)) runs on the same shaping:
`NSTextStorage` reports edits (`edited`, `processEditing`, its delegate and notifications) to its layout
managers, and `NSLayoutManager` lays the text out with `_Typesetter` (Typesetter.swift) into one or more
`NSTextContainer`s, around their exclusion paths, with tab stops, `NSTextList` markers, `NSTextTable` cells
and `NSTextBlock` borders, attachments and the delegate's spacing and line-break hooks, then answers geometry
questions and draws (`drawBackground`, `drawGlyphs`, `drawUnderline`, which subclasses can override). There's
one glyph per UTF-16 unit, and layout is redone for all the text after a change. An `NSTextStorage` subclass
that keeps its own backing string and overrides the primitives (calling `edited` with the range before the
edit, as on iOS) works too: each `edited` call copies the change into Foundation's storage, and the other
mutators go through the subclass's primitives. Attributed strings with tabs, attachments, lists or tables also
go through it when drawn or measured (labels too). `UITextView` runs on TextKit 1 unless asked otherwise: its
`textStorage`, `layoutManager` and `textContainer` are the real stack (`init(frame:textContainer:)` takes
yours; `init(frame:)` is a convenience initializer, as on iOS, so a subclass that overrides the two designated
initializers inherits it and `init()`), edits made to the storage show, attachments with a view provider get their view hosted in the line,
and links (and, in text that isn't editable, web links, email addresses and phone numbers found by a small
built-in detector) take `linkTextAttributes` and act on a tap through the delegate, opening with
`UIApplication.open` by default. `UITextView(usingTextLayoutManager: true)`, or a container whose
`textLayoutManager` you set up, puts the view on [TextKit 2](#textkit-2) instead, with the same editing,
links, attachments, find and formatting; asking such a view for its `layoutManager` moves it to TextKit 1 for
good, as on iOS.

`AttributedString(nsAttributedString)` and `NSAttributedString(attributedString)` convert as on iOS
([AttributedStringBridging.swift](../../Sources/UIKit/Implemented/Text/AttributedStringBridging.swift)), which
swift-corelibs-foundation can't: an attribute crosses when UIKit's scope has a key for it (font, colors, paragraph
style, kern, tracking, baseline offset, underline and strikethrough styles and colors, shadow) or it's Foundation's
link or inline presentation intent; others are dropped, and the `including:` variants take the same keys.
`AttributedString(markdown:)` parses inline Markdown ([AttributedStringMarkdown.swift](../../Sources/UIKitFoundationShims/AttributedStringMarkdown.swift)):
`*emphasis*`, `**strong**`, `` `code` ``, `~~strikethrough~~`, inline links and backslash escapes, giving
`inlinePresentationIntent` and `link` runs. Block syntax (headings, lists, quotes) stays as text, without
`presentationIntent`; whitespace is collapsed unless the options ask to keep it. SwiftUI's `Text` draws the intents
as iOS does (bold, italic, monospaced, struck through). `NSRange(_:in:)` and `Range(_:in:)` convert attributed
string ranges by UTF-16 offset.

</details>

## TextKit 2

TextKit 2 ([Implemented/Text/TextKit2](../../Sources/UIKit/Implemented/Text/TextKit2)) lays text out on TextEngine,
apart from TextKit 1, though both draw attachments, decorations and list markers the same way.

<details>
<summary>More about TextKit 2</summary>

`NSTextContentStorage` splits its attributed string (an `NSTextStorage` by default) into `NSTextParagraph`s
(or its delegate's), with opaque locations that are UTF-16 offsets. `NSTextLayoutManager` keeps one
`NSTextLayoutFragment` per element in document order. A fragment has an estimated size until something lays it
out (`.ensuresLayout`, `ensureLayout(for:)`, the viewport controller, its `textLineFragments`), and edits lay
out again only the paragraphs whose text changed: the rest keep their elements (unless the storage has a
delegate), fragment objects and layout. Finding the fragments at a point or in the viewport is a binary search
over their (estimated) frames. `NSTextViewportLayoutController.layoutViewport()` lays out only the fragments
in the delegate's `viewportBounds(for:)`, between the will/did-layout calls. Selection geometry comes from
`enumerateTextSegments(in:type:options:using:)` and `enumerateCaretOffsetsInLineFragment(at:using:)`, and
`NSTextSelectionNavigation` moves and extends selections by character, word, sentence, line, paragraph and
document, up and down by column, and turns taps and drags into selections through its data source. Rendering
attributes (and links' `linkRenderingAttributes`) are drawn over the text without touching it. `NSTextList`
numbers `NSTextListElement`s (`"\t1.\t"` markers), and paragraphs with `textLists` draw their markers in the
indent. A text view on TextKit 2 is its viewport controller's delegate and draws through the fragments. The
demo is
[TextKit2DemoViewController.swift](../../Examples/HelloUIKit/Sources/HelloUIKit/TextKit2DemoViewController.swift), a
custom document view like Apple's TextKit 2 sample.

</details>

## Text input

An input method (Gboard, the AOSP keyboard) edits an app's text only through an `InputConnection`, which
only a Java view can hand out, and NativeActivity's view has none. [TextInputBridge.java](../../Android/java/com/soumyamahunt/androidkit/TextInputBridge.java)
is that view and nothing more: a 1-pixel view that draws nothing, added to the activity with
`addContentView` as the services start. It takes focus while a `UIKeyInput` responder is first responder,
fills the `EditorInfo` and returns a `BaseInputConnection` whose every call is a `native` method that
[TextInputBridge.swift](../../Sources/AndroidJNIServices/TextInputBridge.swift) registers with `RegisterNatives`.

<details>
<summary>More about Text input</summary>

The input method calls it on the main looper, which is UIKit's main thread, so each call reaches UIKit
synchronously and getters such as `getTextBeforeCursor` answer at once. Every connection made since UIKit last
restarted input stays live (the input method manager makes a second one when an accessibility service turns
on, while the input method keeps typing into the first); restarting input ends them. `adb shell setprop debug.uikit.ime 1`
logs every call and the thread it came on.

UIKit's side, [InputConnection.swift](../../Sources/UIKit/Implemented/Text/InputConnection.swift), edits the first
responder through `UITextInput`, as iOS's keyboard does:

- Composing text (`setComposingText`, `setComposingRegion`) is marked text, which text fields and views
  underline. Committing a word, a suggestion or an autocorrection replaces it through `insertText`, and
  `deleteSurroundingText` and `replaceText` go through `replace(_:withText:)`, so the delegate's
  `shouldChangeCharactersIn` / `shouldChangeTextIn` sees every change and can refuse it, and the control
  sends `.editingChanged`. Offsets are UTF-16 code units, as in Java and `NSRange`. Ranges the input method
  sends (deletions, selections, composing regions, replacements) are clamped to the text and widened so they
  never split a surrogate pair, and text handed to the input method never starts or ends in half of one.
- The action key and Enter are Return: a text field asks `textFieldShouldReturn(_:)` and sends
  `.editingDidEndOnExit` and `.primaryActionTriggered`, and a text view types a newline. Moving to the next
  field is up to the delegate, as on iOS.
- Keys the input method sends (`sendKeyEvent`: Delete, Enter, arrows, digits from some keyboards) end
  composing, then are typed at once like soft keyboard keys, so they keep their order with its other calls.
  Select all, cut, copy and paste from the input method act on the responder. A secure field doesn't copy,
  and gives the input method no initial, extracted or selected text, only the characters around the caret.
- Changes the input method didn't make (hardware typing, taps that move the caret, code that sets the
  selection) reach it through `updateSelection`, which UIKit learns about as the responder's
  `inputDelegate`. Setting a control's whole text restarts input, as Android's text views do.
- The keyboard comes from the responder's `UITextInputTraits` when input starts, and again after
  `reloadInputViews()`: `keyboardType` picks the input type (email, URL, number pad, decimal pad, phone
  pad, name, ASCII-only), or, for the default keyboard, `textContentType` does (email, URL, phone, one-time
  code, names, addresses). `isSecureTextEntry` makes it a password field with no suggestions,
  `autocapitalizationType` sets caps, `autocorrectionType = .no` turns suggestions off, and `returnKeyType`
  sets the action key (Go, Search, Send, Next, Done; the default is Enter). A text view is multi-line, and
  its Enter key types a newline. The keyboard never goes fullscreen in landscape.
- A responder that adopts only `UIKeyInput` gets committed text through `insertText` and deletions through
  `deleteBackward()`. With the default keyboard it asks for key events (`TYPE_NULL`), as Android's plain
  views do; a `keyboardType` it sets is used, without suggestions.

Without the bridge (`hasCode="false"`), the input method has no connection and sends key events. Text it
commits without key codes (`ACTION_MULTIPLE`, such as symbols from Gboard's symbol pages) loses its
characters on the way to native code, so the service reads them back through JNI from the framework's
private fields (`NativeActivity.mCurInputQueue` to the queued `KeyEvent`, see
[TextInput.swift](../../Sources/AndroidJNIServices/TextInput.swift)); if that fails, UIKit logs a warning once and
drops the text. With the bridge that reader is off: the input method commits through the connection, and the
keys it sends arrive there with their characters.

</details>

## Text services

[Text/](../../Sources/UIKit/Implemented/Text) also has the services around text editing; the demo is
[TextServicesDemoViewController](../../Examples/HelloUIKit/Sources/HelloUIKit/TextServicesDemoViewController.swift).

<details>
<summary>More about Text services</summary>

- **Spell checking.** `UITextChecker` asks Android's spell checker (the user's choice, Gboard by default)
  through [TextServicesBridge.java](../../Android/java/com/soumyamahunt/androidkit/TextServicesBridge.java), which
  waits up to 1.5 s for its answer; answers are cached per language. `availableLanguages` are the checker's
  (`en_US`), and learned words are kept in the app's files. While a text field or view edits, misspelled words
  get a red dotted underline (checked off the main thread a moment after typing stops, not the word being
  typed, in the keyboard's language), and the edit menu on one starts with up to three corrections. The
  underlines are worked out again only when the text, selection, layout or answers change. `spellCheckingType` and
  `autocorrectionType` turn it off, as do secure entry and address and number keyboards.
- **Input modes.** `UITextInputMode.activeInputModes` and `textInputMode` come from the input method's
  current and enabled subtypes, read off the main thread when the keyboard comes up (a busy system can take
  seconds to answer); a change posts `currentInputModeDidChangeNotification`.
- **Custom input views.** A first responder's `inputView` (or `inputViewController`) replaces the soft keyboard,
  and `inputAccessoryView` sits above either, in a window over the app's; the keyboard notifications and
  `keyboardLayoutGuide` follow them. `UIInputViewController.textDocumentProxy` edits the first responder.
- **Find and replace.** `UITextView.isFindInteractionEnabled` adds a `UIFindInteraction`, whose navigator bar
  (search and replace fields, result count, previous and next, options for case and word matching) sits above
  the keyboard; Back closes it, after any menu or picker pop-up above it, and it leaves with its view. Matches are highlighted. Any `UITextSearching` view works with
  `UITextSearchingFindSession`.
- **Custom text views.** `UITextInteraction` gives a view's own `UITextInput` taps, double-tap and long-press
  selection, selection handles with a loupe, and the edit menu, drawn by `UITextSelectionDisplayInteraction`.
  A text input without `textInputView` is taken to be its own view, as on iOS.
  `UITextInputStringTokenizer` works on any `UITextInput`. Dragging a text field's or view's handles shows the loupe too.
- **Formatting.** `UITextFormattingViewController` is a sheet of the configuration's components (font, size,
  bold, italic, underline, strikethrough, colors, highlights, lists, indentation, alignment). Changes go to its
  delegate, or without one to the text view that was first responder when it was made, if
  `allowsEditingTextAttributes`. `UITextFormattingCoordinator.toggleFontPanel(_:)` shows the font picker.
  `UIFontPickerViewController` lists the font families (or faces) in their own typefaces, with search.
- **Older APIs.** `UIMenuController` shows the edit menu over a target rect, and its `menuItems` join text
  controls' edit menus (their actions reach a `SelectorPerforming` responder). `UILocalizedIndexedCollation`
  sections by the language's alphabet plus `#` (letters of other scripts go under `#`); it can't call a collation string selector, so it collates
  strings themselves (or `description`), and adds `section(for:by:)` and `sortedArray(from:by:)` taking a key
  path or closure.

</details>
