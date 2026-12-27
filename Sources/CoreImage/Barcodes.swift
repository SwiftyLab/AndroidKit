// Barcode descriptors: the raw, error-corrected contents of a 2D barcode and the parameters of its symbol. They're
// plain values here; the barcode generator filters and detectors that iOS pairs them with aren't (see
// docs/frameworks/coreimage.md).
import Foundation

/// The base of the barcode descriptors.
open class CIBarcodeDescriptor: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    public static var supportsSecureCoding: Bool { true }

    override init() { super.init() }

    public required init?(coder: NSCoder) { super.init() }

    open func encode(with coder: NSCoder) {}

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// A QR code's symbol.
open class CIQRCodeDescriptor: CIBarcodeDescriptor, @unchecked Sendable {
    /// How much of a QR code can be damaged and still be read.
    public enum ErrorCorrectionLevel: Int, @unchecked Sendable {
        case levelL = 76
        case levelM = 77
        case levelQ = 81
        case levelH = 72
    }

    private let payload: Data, version: Int, mask: UInt8, level: ErrorCorrectionLevel

    /// Nil unless the version is 1...40, the mask pattern 0...7 and the payload isn't empty.
    public init?(payload errorCorrectedPayload: Data, symbolVersion: Int, maskPattern: UInt8,
                 errorCorrectionLevel: CIQRCodeDescriptor.ErrorCorrectionLevel) {
        guard !errorCorrectedPayload.isEmpty, (1...40).contains(symbolVersion), maskPattern <= 7 else { return nil }
        payload = errorCorrectedPayload
        version = symbolVersion
        mask = maskPattern
        level = errorCorrectionLevel
        super.init()
    }

    public required convenience init?(coder: NSCoder) {
        guard let payload = coder.decodeObject(forKey: "payload") as? Data,
              let level = ErrorCorrectionLevel(rawValue: coder.decodeInteger(forKey: "level")) else { return nil }
        self.init(payload: payload, symbolVersion: coder.decodeInteger(forKey: "version"),
                  maskPattern: UInt8(clamping: coder.decodeInteger(forKey: "mask")), errorCorrectionLevel: level)
    }

    open override func encode(with coder: NSCoder) {
        coder.encode(payload, forKey: "payload")
        coder.encode(version, forKey: "version")
        coder.encode(Int(mask), forKey: "mask")
        coder.encode(level.rawValue, forKey: "level")
    }

    open var errorCorrectedPayload: Data { payload }
    open var symbolVersion: Int { version }
    open var maskPattern: UInt8 { mask }
    open var errorCorrectionLevel: CIQRCodeDescriptor.ErrorCorrectionLevel { level }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? CIQRCodeDescriptor else { return false }
        return o.payload == payload && o.version == version && o.mask == mask && o.level == level
    }
    open override var hash: Int { payload.hashValue ^ version }
}

/// An Aztec code's symbol.
open class CIAztecCodeDescriptor: CIBarcodeDescriptor, @unchecked Sendable {
    private let payload: Data, compact: Bool, layers: Int, codewords: Int

    /// Nil unless the layer count is 1...4 for a compact symbol or 1...32 for a full one, and there are codewords.
    public init?(payload errorCorrectedPayload: Data, isCompact: Bool, layerCount: Int, dataCodewordCount: Int) {
        guard !errorCorrectedPayload.isEmpty, (1...(isCompact ? 4 : 32)).contains(layerCount),
              dataCodewordCount > 0, dataCodewordCount <= (isCompact ? 64 : 2048) else { return nil }
        payload = errorCorrectedPayload
        compact = isCompact
        layers = layerCount
        codewords = dataCodewordCount
        super.init()
    }

    public required convenience init?(coder: NSCoder) {
        guard let payload = coder.decodeObject(forKey: "payload") as? Data else { return nil }
        self.init(payload: payload, isCompact: coder.decodeBool(forKey: "compact"),
                  layerCount: coder.decodeInteger(forKey: "layers"), dataCodewordCount: coder.decodeInteger(forKey: "codewords"))
    }

    open override func encode(with coder: NSCoder) {
        coder.encode(payload, forKey: "payload")
        coder.encode(compact, forKey: "compact")
        coder.encode(layers, forKey: "layers")
        coder.encode(codewords, forKey: "codewords")
    }

    open var errorCorrectedPayload: Data { payload }
    open var isCompact: Bool { compact }
    open var layerCount: Int { layers }
    open var dataCodewordCount: Int { codewords }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? CIAztecCodeDescriptor else { return false }
        return o.payload == payload && o.compact == compact && o.layers == layers && o.codewords == codewords
    }
    open override var hash: Int { payload.hashValue ^ layers }
}

/// A PDF417 code's symbol.
open class CIPDF417CodeDescriptor: CIBarcodeDescriptor, @unchecked Sendable {
    private let payload: Data, compact: Bool, rows: Int, columns: Int

    /// Nil unless there are 3...90 rows and 1...30 columns.
    public init?(payload errorCorrectedPayload: Data, isCompact: Bool, rowCount: Int, columnCount: Int) {
        guard !errorCorrectedPayload.isEmpty, (3...90).contains(rowCount), (1...30).contains(columnCount) else { return nil }
        payload = errorCorrectedPayload
        compact = isCompact
        rows = rowCount
        columns = columnCount
        super.init()
    }

    public required convenience init?(coder: NSCoder) {
        guard let payload = coder.decodeObject(forKey: "payload") as? Data else { return nil }
        self.init(payload: payload, isCompact: coder.decodeBool(forKey: "compact"),
                  rowCount: coder.decodeInteger(forKey: "rows"), columnCount: coder.decodeInteger(forKey: "columns"))
    }

    open override func encode(with coder: NSCoder) {
        coder.encode(payload, forKey: "payload")
        coder.encode(compact, forKey: "compact")
        coder.encode(rows, forKey: "rows")
        coder.encode(columns, forKey: "columns")
    }

    open var errorCorrectedPayload: Data { payload }
    open var isCompact: Bool { compact }
    open var rowCount: Int { rows }
    open var columnCount: Int { columns }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? CIPDF417CodeDescriptor else { return false }
        return o.payload == payload && o.compact == compact && o.rows == rows && o.columns == columns
    }
    open override var hash: Int { payload.hashValue ^ rows }
}

/// A Data Matrix code's symbol.
open class CIDataMatrixCodeDescriptor: CIBarcodeDescriptor, @unchecked Sendable {
    /// The error correction of a Data Matrix symbol: ECC 000 to 140 are the old convolutional ones, 200 is
    /// Reed-Solomon.
    public enum ECCVersion: Int, @unchecked Sendable {
        case v000 = 0
        case v050 = 50
        case v080 = 80
        case v100 = 100
        case v140 = 140
        case v200 = 200
    }

    private let payload: Data, rows: Int, columns: Int, ecc: ECCVersion

    /// Nil unless the rows and columns are 8...144.
    public init?(payload errorCorrectedPayload: Data, rowCount: Int, columnCount: Int, eccVersion: CIDataMatrixCodeDescriptor.ECCVersion) {
        guard !errorCorrectedPayload.isEmpty, (8...144).contains(rowCount), (8...144).contains(columnCount) else { return nil }
        payload = errorCorrectedPayload
        rows = rowCount
        columns = columnCount
        ecc = eccVersion
        super.init()
    }

    public required convenience init?(coder: NSCoder) {
        guard let payload = coder.decodeObject(forKey: "payload") as? Data,
              let ecc = ECCVersion(rawValue: coder.decodeInteger(forKey: "ecc")) else { return nil }
        self.init(payload: payload, rowCount: coder.decodeInteger(forKey: "rows"), columnCount: coder.decodeInteger(forKey: "columns"),
                  eccVersion: ecc)
    }

    open override func encode(with coder: NSCoder) {
        coder.encode(payload, forKey: "payload")
        coder.encode(rows, forKey: "rows")
        coder.encode(columns, forKey: "columns")
        coder.encode(ecc.rawValue, forKey: "ecc")
    }

    open var errorCorrectedPayload: Data { payload }
    open var rowCount: Int { rows }
    open var columnCount: Int { columns }
    open var eccVersion: CIDataMatrixCodeDescriptor.ECCVersion { ecc }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? CIDataMatrixCodeDescriptor else { return false }
        return o.payload == payload && o.rows == rows && o.columns == columns && o.ecc == ecc
    }
    open override var hash: Int { payload.hashValue ^ rows }
}

extension NSUserActivity {
    /// The barcode that opened the app, from the system's code scanner. Android passes no such descriptor, so this
    /// is nil.
    public var detectedBarcodeDescriptor: CIBarcodeDescriptor? { nil }
}
