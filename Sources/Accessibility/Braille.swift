// Braille translation, written in Swift: Android has no braille translator an app may call (TalkBack's is its own).
// Two tables come with it:
// - "en-ueb-g1": English in Unified English Braille, uncontracted (grade 1), 6-dot: letters, capitals (one cell
//   for a letter, two for a word), numbers with the numeric indicator, and common punctuation;
// - "en-us-comp8": US 8-dot computer braille (the North American Braille Computer Code), one cell per ASCII
//   character, language agnostic.
// Braille is written as Unicode braille patterns (U+2800–U+28FF); a space is the blank cell U+2800. Contracted
// braille and other languages' tables aren't here.
import Foundation

/// A braille table: the rules for writing a language (or computer text) in braille.
open class AXBrailleTable: NSObject, NSCopying, NSCoding {
    open var identifier: String { definition.identifier }
    open var localizedName: String { definition.name }
    open var providerIdentifier: String { "AndroidKit" }
    open var localizedProviderName: String { "AndroidKit" }
    open var locales: Set<Locale> { Set(definition.locales.map { Locale(identifier: $0) }) }
    open var isEightDot: Bool { definition.isEightDot }

    /// The table's language; "und" (undetermined) for a language-agnostic table.
    public var language: Locale.Language { Locale.Language(identifier: definition.languageCode ?? "und") }

    let definition: _BrailleTableDefinition

    init(definition: _BrailleTableDefinition) {
        self.definition = definition
        super.init()
    }

    /// The table with this identifier, or nil when there's none.
    public init?(identifier: String) {
        guard let definition = _BrailleTableDefinition.all.first(where: { $0.identifier == identifier }) else { return nil }
        self.definition = definition
        super.init()
    }

    /// The locales some table writes.
    open class func supportedLocales() -> Set<Locale> {
        Set(_BrailleTableDefinition.all.flatMap(\.locales).map { Locale(identifier: $0) })
    }

    /// The table for a locale's language, or nil when no table writes it.
    open class func defaultTable(for locale: Locale) -> AXBrailleTable? {
        let language = _language(of: locale)
        return _BrailleTableDefinition.all.first { $0.languageCode == language }.map(AXBrailleTable.init(definition:))
    }

    /// The tables for a locale's language.
    open class func tables(for locale: Locale) -> Set<AXBrailleTable> {
        let language = _language(of: locale)
        return Set(_BrailleTableDefinition.all.filter { $0.languageCode == language }.map(AXBrailleTable.init(definition:)))
    }

    /// The tables for no language in particular, such as computer braille.
    open class func languageAgnosticTables() -> Set<AXBrailleTable> {
        Set(_BrailleTableDefinition.all.filter { $0.languageCode == nil }.map(AXBrailleTable.init(definition:)))
    }

    private static func _language(of locale: Locale) -> String {
        String(locale.identifier.split(whereSeparator: { $0 == "_" || $0 == "-" }).first ?? "").lowercased()
    }

    open func copy(with zone: NSZone? = nil) -> Any { AXBrailleTable(definition: definition) }

    open func encode(with coder: NSCoder) {
        coder.encode(identifier as NSString, forKey: "identifier")
    }

    public required init?(coder: NSCoder) {
        guard let identifier = coder.decodeObject(forKey: "identifier") as? String,
              let definition = _BrailleTableDefinition.all.first(where: { $0.identifier == identifier }) else { return nil }
        self.definition = definition
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool {
        (object as? AXBrailleTable)?.identifier == identifier
    }

    open override var hash: Int { identifier.hashValue }
}

/// What a translation gives: the translated text, and where each of its characters came from.
open class AXBrailleTranslationResult: NSObject, NSCopying, NSCoding {
    open var resultString: String { _result }
    let _result: String
    /// For each character of the result, the offset of the input character it came from.
    let locationMap: [Int]
    let input: String

    init(result: String, locationMap: [Int], input: String) {
        _result = result
        self.locationMap = locationMap
        self.input = input
        super.init()
    }

    /// The index in the input of the character that gave the result's character at `resultIndex`.
    public func inputIndex(forResultIndex resultIndex: String.Index) -> String.Index? {
        guard resultIndex >= _result.startIndex, resultIndex < _result.endIndex else { return nil }
        let offset = _result.distance(from: _result.startIndex, to: resultIndex)
        guard offset < locationMap.count else { return nil }
        let inputOffset = locationMap[offset]
        guard inputOffset < input.count else { return nil }
        return input.index(input.startIndex, offsetBy: inputOffset)
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open func encode(with coder: NSCoder) {
        coder.encode(_result as NSString, forKey: "result")
        coder.encode(input as NSString, forKey: "input")
        coder.encode(locationMap.map { NSNumber(value: $0) } as NSArray, forKey: "locationMap")
    }

    public required init?(coder: NSCoder) {
        guard let result = coder.decodeObject(forKey: "result") as? String,
              let input = coder.decodeObject(forKey: "input") as? String else { return nil }
        _result = result
        self.input = input
        locationMap = (coder.decodeObject(forKey: "locationMap") as? [NSNumber])?.map(\.intValue) ?? []
        super.init()
    }
}

/// Translates print text into braille with a table, and braille back into print.
open class AXBrailleTranslator: NSObject {
    let table: AXBrailleTable

    public init(brailleTable: AXBrailleTable) {
        table = brailleTable
        super.init()
    }

    /// The braille for `printText`.
    open func translatePrintText(_ printText: String) -> AXBrailleTranslationResult {
        let (cells, map) = table.definition.isEightDot ? _ComputerBraille.forward(printText) : _UEBGrade1.forward(printText)
        return AXBrailleTranslationResult(result: cells, locationMap: map, input: printText)
    }

    /// The print text for `braille`.
    open func backTranslateBraille(_ braille: String) -> AXBrailleTranslationResult {
        let (text, map) = table.definition.isEightDot ? _ComputerBraille.backward(braille) : _UEBGrade1.backward(braille)
        return AXBrailleTranslationResult(result: text, locationMap: map, input: braille)
    }
}

struct _BrailleTableDefinition: Sendable {
    let identifier: String
    let name: String
    let languageCode: String?
    let locales: [String]
    let isEightDot: Bool

    static let all: [_BrailleTableDefinition] = [
        _BrailleTableDefinition(identifier: "en-ueb-g1", name: "English (Unified English Braille, uncontracted)",
                                languageCode: "en", locales: ["en", "en_US", "en_GB", "en_AU", "en_CA", "en_IE", "en_NZ", "en_ZA"],
                                isEightDot: false),
        _BrailleTableDefinition(identifier: "en-us-comp8", name: "Computer braille (8-dot)", languageCode: nil,
                                locales: [], isEightDot: true),
    ]
}

/// A braille cell from its dots (1–8).
func _cell(_ dots: Int...) -> Character {
    var bits = 0
    for dot in dots { bits |= 1 << (dot - 1) }
    return Character(Unicode.Scalar(0x2800 + bits)!)
}

/// The dots of a cell as bits (dot 1 is bit 0), or nil for a character that isn't a braille pattern.
func _bits(_ character: Character) -> Int? {
    guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1,
          (0x2800...0x28FF).contains(scalar.value) else { return nil }
    return Int(scalar.value - 0x2800)
}

/// Unified English Braille, grade 1.
enum _UEBGrade1 {
    static let letters: [Character: Character] = {
        let patterns: [[Int]] = [
            [1], [1, 2], [1, 4], [1, 4, 5], [1, 5], [1, 2, 4], [1, 2, 4, 5], [1, 2, 5], [2, 4], [2, 4, 5],
            [1, 3], [1, 2, 3], [1, 3, 4], [1, 3, 4, 5], [1, 3, 5], [1, 2, 3, 4], [1, 2, 3, 4, 5], [1, 2, 3, 5], [2, 3, 4],
            [2, 3, 4, 5], [1, 3, 6], [1, 2, 3, 6], [2, 4, 5, 6], [1, 3, 4, 6], [1, 3, 4, 5, 6], [1, 3, 5, 6],
        ]
        var map: [Character: Character] = [:]
        for (i, dots) in patterns.enumerated() {
            var bits = 0
            for dot in dots { bits |= 1 << (dot - 1) }
            map[Character(Unicode.Scalar(UInt8(ascii: "a") + UInt8(i)))] = Character(Unicode.Scalar(0x2800 + bits)!)
        }
        return map
    }()
    static let lettersBack: [Character: Character] = Dictionary(uniqueKeysWithValues: letters.map { ($1, $0) })
    /// Digits are the letters a to j after the numeric indicator.
    static let digits: [Character: Character] = {
        var map: [Character: Character] = [:]
        for (i, letter) in "jabcdefghi".enumerated() { map[Character(String(i))] = letters[letter] }
        return map
    }()
    static let digitsBack: [Character: Character] = Dictionary(uniqueKeysWithValues: digits.map { ($1, $0) })
    static let punctuation: [Character: String] = [
        ",": String(_cell(2)), ";": String(_cell(2, 3)), ":": String(_cell(2, 5)), ".": String(_cell(2, 5, 6)),
        "!": String(_cell(2, 3, 5)), "?": String(_cell(2, 3, 6)), "'": String(_cell(3)), "-": String(_cell(3, 6)),
        "\"": String([_cell(6), _cell(2, 3, 5, 6)]), "(": String([_cell(5), _cell(1, 2, 6)]),
        ")": String([_cell(5), _cell(3, 4, 5)]), "/": String([_cell(4, 5, 6), _cell(3, 4)]),
        "&": String([_cell(4), _cell(1, 2, 3, 4, 6)]), "@": String([_cell(4), _cell(1)]),
        "+": String([_cell(5), _cell(2, 3, 5)]), "=": String([_cell(5), _cell(2, 3, 5, 6)]),
        "*": String([_cell(5), _cell(3, 5)]), "%": String([_cell(4, 6), _cell(3, 5, 6)]),
        "$": String([_cell(4), _cell(2, 3, 4)]), "#": String([_cell(4, 5, 6), _cell(1, 4, 5, 6)]),
    ]
    static let capital = _cell(6)
    static let numeric = _cell(3, 4, 5, 6)
    static let grade1 = _cell(5, 6)
    static let blank = _cell()

    static func forward(_ text: String) -> (String, [Int]) {
        var out = "", map: [Int] = []
        func emit(_ cells: String, _ source: Int) {
            out += cells
            map += Array(repeating: source, count: cells.count)
        }
        let chars = Array(text)
        var inNumber = false
        var capsWord = false
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isNumber, let cell = digits[c] {
                if !inNumber { emit(String(numeric), i); inNumber = true }
                emit(String(cell), i)
                i += 1
                continue
            }
            // A period or comma between digits stays in the number.
            if inNumber, c == "." || c == ",", i + 1 < chars.count, chars[i + 1].isNumber {
                emit(String(c == "." ? _cell(2, 5, 6) : _cell(2)), i)
                i += 1
                continue
            }
            let lower = Character(c.lowercased())
            if let letter = letters[lower] {
                // A letter a–j straight after a number would read as a digit.
                if inNumber, digitsBack[letter] != nil, !c.isUppercase { emit(String(grade1), i) }
                inNumber = false
                if c.isUppercase {
                    if !capsWord {
                        var j = i
                        while j < chars.count, chars[j].isLetter { j += 1 }
                        let word = chars[i..<j]
                        if word.count > 1, word.allSatisfy(\.isUppercase) {
                            emit(String([capital, capital]), i)
                            capsWord = true
                        } else {
                            emit(String(capital), i)
                        }
                    }
                } else {
                    capsWord = false
                }
                emit(String(letter), i)
                i += 1
                continue
            }
            inNumber = false
            capsWord = false
            if c == " " || c == "\t" {
                emit(String(blank), i)
            } else if c == "\n" {
                emit("\n", i)
            } else if let cells = punctuation[c] {
                emit(cells, i)
            } else {
                emit(String(c), i)
            }
            i += 1
        }
        return (out, map)
    }

    static func backward(_ braille: String) -> (String, [Int]) {
        var out = "", map: [Int] = []
        let cells = Array(braille)
        let punctuationBack: [String: Character] = Dictionary(punctuation.map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        var inNumber = false
        var capitalNext = false
        var capsWord = false
        var i = 0
        while i < cells.count {
            let cell = cells[i]
            if cell == " " || cell == blank || cell == "\n" {
                out.append(cell == "\n" ? "\n" : " ")
                map.append(i)
                inNumber = false
                capsWord = false
                i += 1
                continue
            }
            if i + 1 < cells.count, let p = punctuationBack[String([cell, cells[i + 1]])] {
                out.append(p)
                map.append(i)
                inNumber = false
                i += 2
                continue
            }
            if cell == numeric { inNumber = true; i += 1; continue }
            if cell == grade1 { inNumber = false; i += 1; continue }
            if cell == capital {
                if i + 1 < cells.count, cells[i + 1] == capital { capsWord = true; i += 2 } else { capitalNext = true; i += 1 }
                continue
            }
            if inNumber, let digit = digitsBack[cell] {
                out.append(digit)
                map.append(i)
                i += 1
                continue
            }
            if inNumber, cell == _cell(2, 5, 6) || cell == _cell(2), i + 1 < cells.count, digitsBack[cells[i + 1]] != nil {
                out.append(cell == _cell(2) ? "," : ".")
                map.append(i)
                i += 1
                continue
            }
            inNumber = false
            if let letter = lettersBack[cell] {
                out += capitalNext || capsWord ? letter.uppercased() : String(letter)
                map.append(i)
                capitalNext = false
            } else if let p = punctuationBack[String(cell)] {
                out.append(p)
                map.append(i)
                capsWord = false
            } else {
                out.append(cell)
                map.append(i)
            }
            i += 1
        }
        return (out, map)
    }
}

/// North American Braille Computer Code: 8-dot computer braille, one cell per ASCII character.
enum _ComputerBraille {
    /// The ASCII character (0x20–0x5F) each 6-dot pattern stands for, in pattern order (Braille ASCII).
    static let brailleASCII = Array(" A1B'K2L@CIF/MSP\"E3H9O6R^DJG>NTQ,*5<-U8V.%[$+X!&;:4\\0Z7(_?W]#Y)=")
    static let patternOf: [UInt8: Int] = {
        var map: [UInt8: Int] = [:]
        for (bits, c) in brailleASCII.enumerated() { map[c.asciiValue!] = bits }
        return map
    }()

    static func forward(_ text: String) -> (String, [Int]) {
        var out = "", map: [Int] = []
        for (i, c) in text.enumerated() {
            guard let ascii = c.asciiValue, (0x20...0x7E).contains(ascii) else {
                out.append(c == "\n" ? "\n" : c)
                map.append(i)
                continue
            }
            var bits: Int
            if ascii >= 0x60 {
                bits = patternOf[ascii - 0x20] ?? 0  // lowercase letters and `{|}~ are the base cells
            } else if ascii >= 0x40 {
                bits = (patternOf[ascii] ?? 0) | 0x40  // capitals and @[\]^_ add dot 7
            } else {
                bits = patternOf[ascii] ?? 0
            }
            out.append(Character(Unicode.Scalar(0x2800 + bits)!))
            map.append(i)
        }
        return (out, map)
    }

    static func backward(_ braille: String) -> (String, [Int]) {
        var out = "", map: [Int] = []
        for (i, cell) in braille.enumerated() {
            map.append(i)
            guard let bits = _bits(cell) else {
                out.append(cell == " " ? " " : cell)
                continue
            }
            let base = brailleASCII[bits & 0x3F]
            let ascii = base.asciiValue!
            if bits & 0x40 != 0 {
                out.append(base)  // dot 7: the character itself (capital, or @[\]^_)
            } else if ascii >= 0x40 {
                out.append(Character(Unicode.Scalar(ascii + 0x20)))
            } else {
                out.append(base)
            }
        }
        return (out, map)
    }
}
