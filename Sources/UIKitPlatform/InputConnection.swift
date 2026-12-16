// The input method's connection to the text responder: Android's `InputConnection`, which a Java view
// hands to the input method (AndroidJNIServices' TextInputBridge) and which UIKit answers. With it the
// input method edits UIKit's text directly: composing (marked) text, suggestions and autocorrection,
// gesture typing, and the keyboard's type and action key from the responder's `UITextInputTraits`.
//
// Offsets are UTF-16 code units, as Java strings and `NSRange` count them.

/// How the input method should set up for the text responder: the fields of Android's `EditorInfo`.
public struct TextInputConfiguration: Equatable, Sendable {
    /// `InputType` class, variation and flags.
    public var inputType: Int32
    /// `EditorInfo.IME_ACTION_*` and `IME_FLAG_*`.
    public var imeOptions: Int32
    public var selectionStart: Int
    public var selectionEnd: Int
    /// `TextUtils.CAP_MODE_*` at the selection.
    public var capsMode: Int32
    /// Text around the selection, for the input method to start with, and where it starts in the text.
    public var surroundingText: String
    public var surroundingTextOffset: Int

    public init(inputType: Int32, imeOptions: Int32, selectionStart: Int = 0, selectionEnd: Int = 0, capsMode: Int32 = 0,
                surroundingText: String = "", surroundingTextOffset: Int = 0) {
        self.inputType = inputType
        self.imeOptions = imeOptions
        self.selectionStart = selectionStart
        self.selectionEnd = selectionEnd
        self.capsMode = capsMode
        self.surroundingText = surroundingText
        self.surroundingTextOffset = surroundingTextOffset
    }
}

/// The selection and composing region the input method is told about (`InputMethodManager.updateSelection`).
public struct TextInputSelection: Equatable, Sendable {
    public var selectionStart: Int
    public var selectionEnd: Int
    /// -1 when nothing is composing.
    public var composingStart: Int
    public var composingEnd: Int

    public init(selectionStart: Int, selectionEnd: Int, composingStart: Int = -1, composingEnd: Int = -1) {
        self.selectionStart = selectionStart
        self.selectionEnd = selectionEnd
        self.composingStart = composingStart
        self.composingEnd = composingEnd
    }
}

/// A piece of the text with the selection inside it (`SurroundingText`, `ExtractedText`).
public struct TextInputSnapshot: Equatable, Sendable {
    public var text: String
    /// Within `text`.
    public var selectionStart: Int
    public var selectionEnd: Int
    /// Where `text` starts in the whole text.
    public var offset: Int
    public var isSingleLine: Bool

    public init(text: String, selectionStart: Int, selectionEnd: Int, offset: Int = 0, isSingleLine: Bool = false) {
        self.text = text
        self.selectionStart = selectionStart
        self.selectionEnd = selectionEnd
        self.offset = offset
        self.isSingleLine = isSingleLine
    }
}

/// What the input method asks of the text responder; UIKit implements it. Every call arrives on the main
/// thread and is answered at once (the input method waits for the getters).
public protocol InputConnectionClient: AnyObject {
    /// The configuration for a new connection, or nil when no responder takes text.
    func inputConfiguration() -> TextInputConfiguration?
    /// Replaces the composing text (or the selection) with `text`, which is no longer composing.
    /// `newCursorPosition` > 0 is relative to the end of the text, minus one; otherwise to its start.
    func commitText(_ text: String, newCursorPosition: Int) -> Bool
    /// Replaces the composing text (or the selection) with `text`, marked as composing.
    func setComposingText(_ text: String, newCursorPosition: Int) -> Bool
    /// Marks existing text as composing; an empty range ends composing.
    func setComposingRegion(start: Int, end: Int) -> Bool
    /// Ends composing, keeping the text and the selection.
    func finishComposingText() -> Bool
    /// Deletes before the selection's start and after its end, in UTF-16 units or code points.
    func deleteSurroundingText(before: Int, after: Int, inCodePoints: Bool) -> Bool
    func textBeforeCursor(_ length: Int) -> String?
    func textAfterCursor(_ length: Int) -> String?
    func selectedText() -> String?
    func surroundingText(before: Int, after: Int) -> TextInputSnapshot?
    /// `TextUtils.getCapsMode` at the selection for the requested `CAP_MODE_*` flags.
    func cursorCapsMode(_ requested: Int32) -> Int32
    func extractedText() -> TextInputSnapshot?
    func setSelection(start: Int, end: Int) -> Bool
    func beginBatchEdit() -> Bool
    /// Returns whether a batch is still open.
    func endBatchEdit() -> Bool
    /// The action key (`EditorInfo.IME_ACTION_*`).
    func performEditorAction(_ action: Int32) -> Bool
    /// `android.R.id.selectAll`, `cut`, `copy`, `paste`, `pasteAsPlainText`.
    func performContextMenuAction(_ id: Int32) -> Bool
    /// Replaces a range with text, ending composing (`InputConnection.replaceText`, API 34).
    func replaceText(start: Int, end: Int, with text: String, newCursorPosition: Int) -> Bool
    /// A key the input method sent (`sendKeyEvent`): handled like a soft keyboard key.
    func sendKey(_ key: PlatformKey) -> Bool
}

/// A `TextInputService` whose platform can give the input method a real input connection.
public protocol InputConnectionService: AnyObject {
    /// Whether the connection is available (on Android: the APK has AndroidKit's Java code).
    var hasInputConnection: Bool { get }
    /// Where the input method's calls go. UIKit sets it.
    var inputConnectionClient: (any InputConnectionClient)? { get set }
    /// Starts input for the current text responder (asking the client for its configuration), or ends it.
    func restartInput(editing: Bool)
    /// Tells the input method the selection or composing region changed.
    func updateSelection(_ selection: TextInputSelection)
}

/// Android's constants for the input connection.
public enum AndroidInputType {
    // InputType
    public static let null: Int32 = 0
    public static let classText: Int32 = 0x1
    public static let classNumber: Int32 = 0x2
    public static let classPhone: Int32 = 0x3
    public static let classMask: Int32 = 0xF
    public static let variationMask: Int32 = 0xFF0
    public static let textFlagCapCharacters: Int32 = 0x1000
    public static let textFlagCapWords: Int32 = 0x2000
    public static let textFlagCapSentences: Int32 = 0x4000
    public static let textFlagAutoCorrect: Int32 = 0x8000
    public static let textFlagMultiLine: Int32 = 0x2_0000
    public static let textFlagNoSuggestions: Int32 = 0x8_0000
    public static let textVariationURI: Int32 = 0x10
    public static let textVariationEmailAddress: Int32 = 0x20
    public static let textVariationShortMessage: Int32 = 0x40
    public static let textVariationPersonName: Int32 = 0x60
    public static let textVariationPostalAddress: Int32 = 0x70
    public static let textVariationPassword: Int32 = 0x80
    public static let textVariationVisiblePassword: Int32 = 0x90
    public static let numberFlagSigned: Int32 = 0x1000
    public static let numberFlagDecimal: Int32 = 0x2000
    public static let numberVariationPassword: Int32 = 0x10

    // EditorInfo.imeOptions
    public static let actionUnspecified: Int32 = 0
    public static let actionNone: Int32 = 1
    public static let actionGo: Int32 = 2
    public static let actionSearch: Int32 = 3
    public static let actionSend: Int32 = 4
    public static let actionNext: Int32 = 5
    public static let actionDone: Int32 = 6
    public static let actionPrevious: Int32 = 7
    public static let actionMask: Int32 = 0xFF
    public static let flagNoFullscreen: Int32 = 0x200_0000
    public static let flagNoExtractUI: Int32 = 0x1000_0000
    public static let flagNoEnterAction: Int32 = 0x4000_0000
    public static let flagForceASCII: Int32 = Int32(bitPattern: 0x8000_0000)

    // TextUtils.CAP_MODE_*
    public static let capModeCharacters: Int32 = 0x1000
    public static let capModeWords: Int32 = 0x2000
    public static let capModeSentences: Int32 = 0x4000

    // android.R.id context menu actions
    public static let menuSelectAll: Int32 = 0x0102_001F
    public static let menuCut: Int32 = 0x0102_0020
    public static let menuCopy: Int32 = 0x0102_0021
    public static let menuPaste: Int32 = 0x0102_0022
    public static let menuPasteAsPlainText: Int32 = 0x0102_0031
}
