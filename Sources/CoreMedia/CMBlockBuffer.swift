// Block buffers: a run of bytes made of pieces of memory blocks, which may belong to other block buffers. A buffer
// that refers to another shares its memory, as on iOS, so writes through one show in the other. Pure Swift.
import Foundation

/// A memory block a buffer's bytes live in: allocated when first needed unless one was given.
final class _MemoryBlock: @unchecked Sendable {
    private(set) var pointer: UnsafeMutableRawPointer?
    let length: Int
    private let allocate: ((Int) -> UnsafeMutableRawPointer?)?
    private let free: ((UnsafeMutableRawPointer, Int) -> Void)?

    init(pointer: UnsafeMutableRawPointer?, length: Int, allocate: ((Int) -> UnsafeMutableRawPointer?)? = nil,
         free: ((UnsafeMutableRawPointer, Int) -> Void)?) {
        self.pointer = pointer
        self.length = length
        self.allocate = allocate
        self.free = free
    }

    /// A block AndroidKit allocates and frees.
    static func owned(length: Int, now: Bool) -> _MemoryBlock {
        let block = _MemoryBlock(pointer: nil, length: length, allocate: { n in
            let p = UnsafeMutableRawPointer.allocate(byteCount: max(n, 1), alignment: 16)
            p.initializeMemory(as: UInt8.self, repeating: 0, count: max(n, 1))
            return p
        }, free: { p, _ in p.deallocate() })
        if now { _ = block.assure() }
        return block
    }

    /// Makes the memory if it isn't there yet.
    func assure() -> Bool {
        if pointer != nil { return true }
        guard let allocate, let p = allocate(length) else { return false }
        pointer = p
        return true
    }

    deinit {
        if let pointer, let free { free(pointer, length) }
    }
}

/// A buffer of bytes in one or more memory blocks.
public final class CMBlockBuffer: Hashable, _AttachmentBearing, CMAttachmentBearerProtocol, CMBlockBufferProtocol {
    struct Piece {
        var block: _MemoryBlock
        var offset: Int
        var length: Int
    }

    /// What a buffer and the buffers made by `init(referencing:)` from it share.
    final class _Shared {
        var pieces: [Piece] = []
        let attachments = _AttachmentStore()
    }

    let _shared: _Shared

    var pieces: [Piece] {
        get { _shared.pieces }
        _modify { yield &_shared.pieces }
        set { _shared.pieces = newValue }
    }

    var _attachmentStore: _AttachmentStore { _shared.attachments }

    init() { _shared = _Shared() }

    /// Another reference to the same buffer: it has the same bytes and attachments, changes to either show in
    /// both, and it compares equal.
    public init(referencing object: CMBlockBuffer) { _shared = object._shared }

    public static func == (left: CMBlockBuffer, right: CMBlockBuffer) -> Bool { left._shared === right._shared }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(_shared)) }

    public static var typeID: CFTypeID { 78 }

    public var owner: CMBlockBuffer { self }
    public var startIndex: Int { 0 }
    public var endIndex: Int { _length }

    var _length: Int { pieces.reduce(0) { $0 + $1.length } }

    public var isEmpty: Bool { pieces.isEmpty }

    public var attachments: CMAttachmentBearerAttachments {
        get { CMAttachmentBearerAttachments(store: _attachmentStore) }
        set {
            _attachmentStore.removeAll()
            for (k, v) in newValue.store.all() { _attachmentStore.set(k, v) }
        }
    }

    public func propagateAttachments<T>(to destination: T) where T: CMAttachmentBearerProtocol {
        _propagate(from: _attachmentStore, to: destination.attachments.store)
    }

    public typealias CustomBlockAllocator = (Int) -> UnsafeMutableRawPointer?
    public typealias CustomBlockDeallocator = (UnsafeMutableRawPointer, Int) -> Void

    /// Part of a block buffer, made by subscripting one with a range.
    public struct Slice: Sendable, CMBlockBufferProtocol {
        let buffer: _SendableBox
        public let startIndex: Int
        public let endIndex: Int
        public var owner: CMBlockBuffer { buffer.value }
    }

    public struct Error: Sendable {}

    public struct Flags: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
    }

    // MARK: Pieces

    /// Calls `body` with each piece's memory (made if needed) that overlaps the range, and where in it.
    func _walk(_ range: Range<Int>, _ body: (UnsafeMutableRawPointer, Int, Int) -> Void) -> OSStatus {
        guard range.lowerBound >= 0, range.upperBound <= _length else { return kCMBlockBufferBadOffsetParameterErr }
        var at = 0, done = range.lowerBound
        for p in pieces {
            defer { at += p.length }
            let lo = max(at, range.lowerBound), hi = min(at + p.length, range.upperBound)
            guard lo < hi else { continue }
            guard p.block.assure(), let base = p.block.pointer else { return kCMBlockBufferBlockAllocationFailedErr }
            body(base + p.offset + (lo - at), hi - lo, done - range.lowerBound)
            done += hi - lo
        }
        return _noErr
    }

    /// The pieces covering a range of this buffer.
    func _pieces(_ range: Range<Int>) -> [Piece] {
        var out: [Piece] = [], at = 0
        for p in pieces {
            defer { at += p.length }
            let lo = max(at, range.lowerBound), hi = min(at + p.length, range.upperBound)
            guard lo < hi else { continue }
            out.append(Piece(block: p.block, offset: p.offset + (lo - at), length: hi - lo))
        }
        return out
    }

    func _isContiguous(_ range: Range<Int>) -> Bool { _pieces(range).count <= 1 }
}

/// A sendable reference to a block buffer, for slices.
struct _SendableBox: @unchecked Sendable {
    let value: CMBlockBuffer
}

/// A block buffer or part of one.
public protocol CMBlockBufferProtocol {
    var owner: CMBlockBuffer { get }
    var startIndex: Int { get }
    var endIndex: Int { get }
}

extension CMBlockBufferProtocol {
    public subscript(bounds: Range<Int>) -> CMBlockBuffer.Slice {
        CMBlockBuffer.Slice(buffer: _SendableBox(value: owner), startIndex: startIndex + bounds.lowerBound,
                            endIndex: startIndex + bounds.upperBound)
    }
    public subscript(bounds: ClosedRange<Int>) -> CMBlockBuffer.Slice { self[bounds.lowerBound..<(bounds.upperBound + 1)] }
    public subscript(bounds: PartialRangeUpTo<Int>) -> CMBlockBuffer.Slice { self[0..<bounds.upperBound] }
    public subscript(bounds: PartialRangeThrough<Int>) -> CMBlockBuffer.Slice { self[0..<(bounds.upperBound + 1)] }
    public subscript(bounds: PartialRangeFrom<Int>) -> CMBlockBuffer.Slice { self[bounds.lowerBound..<(endIndex - startIndex)] }
    public subscript(bounds: UnboundedRange) -> CMBlockBuffer.Slice { self[0..<(endIndex - startIndex)] }

    var _range: Range<Int> { startIndex..<endIndex }

    /// How many bytes it holds.
    public var dataLength: Int { endIndex - startIndex }

    /// Whether its bytes are in one piece of memory.
    public var isContiguous: Bool { owner._isContiguous(_range) }

    /// Calls `body` with its bytes in one piece of memory, copying them into one when they're in several.
    public func withContiguousStorage<R>(_ body: (UnsafeRawBufferPointer) throws -> R) throws -> R {
        let owner = owner
        if dataLength == 0 { return try body(UnsafeRawBufferPointer(start: nil, count: 0)) }
        if owner._isContiguous(_range) {
            var pointer: UnsafeMutableRawPointer?
            try _check(owner._walk(_range) { p, _, _ in pointer = p })
            return try body(UnsafeRawBufferPointer(start: pointer, count: dataLength))
        }
        let data = try dataBytes()
        return try data.withUnsafeBytes(body)
    }

    /// A copy of its bytes.
    public func dataBytes() throws -> Data {
        var data = Data(count: dataLength)
        try data.withUnsafeMutableBytes { try copyDataBytes(to: $0) }
        return data
    }

    public func copyDataBytes(to destination: UnsafeMutableRawBufferPointer) throws {
        guard destination.count >= dataLength else { throw CMBlockBuffer.Error.insufficientSpace }
        guard let base = destination.baseAddress else { return }
        try _check(owner._walk(_range) { p, n, at in (base + at).copyMemory(from: p, byteCount: n) })
    }

    /// Writes the bytes over its own, from its start.
    public func replaceDataBytes(with sourceBytes: UnsafeRawBufferPointer) throws {
        guard sourceBytes.count <= dataLength else { throw CMBlockBuffer.Error.insufficientSpace }
        guard let base = sourceBytes.baseAddress else { return }
        try _check(owner._walk(startIndex..<(startIndex + sourceBytes.count)) { p, n, at in p.copyMemory(from: base + at, byteCount: n) })
    }

    public func fillDataBytes(with fillByte: UInt8) throws {
        try _check(owner._walk(_range) { p, n, _ in p.initializeMemory(as: UInt8.self, repeating: fillByte, count: n) })
    }

    /// A new buffer with a copy of the bytes in one block.
    public func makeContiguous(allocator: CFAllocator? = kCFAllocatorDefault, flags: CMBlockBuffer.Flags = []) throws -> CMBlockBuffer {
        let b = try CMBlockBuffer(length: dataLength, flags: flags.union(.assureMemoryNow))
        try withContiguousStorage { try b.replaceDataBytes(with: $0) }
        return b
    }

    public func makeContiguous(allocator: @escaping CMBlockBuffer.CustomBlockAllocator,
                               deallocator: @escaping CMBlockBuffer.CustomBlockDeallocator,
                               flags: CMBlockBuffer.Flags = []) throws -> CMBlockBuffer {
        let b = try CMBlockBuffer(length: dataLength, allocator: allocator, deallocator: deallocator, flags: flags.union(.assureMemoryNow))
        try withContiguousStorage { try b.replaceDataBytes(with: $0) }
        return b
    }
}

extension CMBlockBuffer {
    /// An empty buffer to append to.
    public convenience init(capacity: Int = 0, flags: CMBlockBuffer.Flags = []) throws {
        self.init()
    }

    /// A buffer over the memory, which it frees when it's done with it.
    public convenience init(buffer: UnsafeMutableRawBufferPointer, allocator: CFAllocator? = kCFAllocatorDefault,
                            flags: CMBlockBuffer.Flags = []) throws {
        self.init()
        try append(buffer: buffer, allocator: allocator, flags: flags)
    }

    public convenience init(buffer: Swift.Slice<UnsafeMutableRawBufferPointer>, allocator: CFAllocator? = kCFAllocatorDefault,
                            flags: CMBlockBuffer.Flags = []) throws {
        self.init()
        try append(buffer: buffer, allocator: allocator, flags: flags)
    }

    /// A buffer of new memory, all of it or the range of it given.
    public convenience init(length: Int, allocator: CFAllocator? = kCFAllocatorDefault, range: Range<Int>? = nil,
                            flags: CMBlockBuffer.Flags = []) throws {
        self.init()
        try append(length: length, allocator: allocator, range: range, flags: flags)
    }

    public convenience init(buffer: UnsafeMutableRawBufferPointer, deallocator: @escaping CMBlockBuffer.CustomBlockDeallocator,
                            flags: CMBlockBuffer.Flags = []) throws {
        self.init()
        try append(buffer: buffer, deallocator: deallocator, flags: flags)
    }

    public convenience init(buffer: Swift.Slice<UnsafeMutableRawBufferPointer>, deallocator: @escaping CMBlockBuffer.CustomBlockDeallocator,
                            flags: CMBlockBuffer.Flags = []) throws {
        self.init()
        try append(buffer: buffer, deallocator: deallocator, flags: flags)
    }

    public convenience init(length: Int, allocator: @escaping CMBlockBuffer.CustomBlockAllocator,
                            deallocator: @escaping CMBlockBuffer.CustomBlockDeallocator, range: Range<Int>? = nil,
                            flags: CMBlockBuffer.Flags = []) throws {
        self.init()
        try append(length: length, allocator: allocator, deallocator: deallocator, range: range, flags: flags)
    }

    /// A buffer that shares another's bytes.
    public convenience init<T>(bufferReference: T, flags: CMBlockBuffer.Flags = []) throws where T: CMBlockBufferProtocol {
        self.init()
        try append(bufferReference: bufferReference, flags: flags)
    }

    func _append(_ block: _MemoryBlock, range: Range<Int>?, flags: CMBlockBuffer.Flags) throws {
        let r = range ?? 0..<block.length
        guard r.lowerBound >= 0, r.upperBound <= block.length else { throw Error.badOffsetParameter }
        if flags.contains(.assureMemoryNow), !block.assure() { throw Error.blockAllocationFailed }
        if r.isEmpty { return }
        pieces.append(Piece(block: block, offset: r.lowerBound, length: r.count))
    }

    public func append(length: Int, allocator: CFAllocator? = kCFAllocatorDefault, range: Range<Int>? = nil,
                       flags: CMBlockBuffer.Flags = []) throws {
        guard length >= 0 else { throw Error.badLengthParameter }
        try _append(.owned(length: length, now: false), range: range, flags: flags)
    }

    public func append(buffer: UnsafeMutableRawBufferPointer, allocator: CFAllocator? = kCFAllocatorDefault,
                       flags: CMBlockBuffer.Flags = []) throws {
        try _append(_MemoryBlock(pointer: buffer.baseAddress, length: buffer.count, free: { p, _ in _cFree(p) }),
                    range: nil, flags: flags)
    }

    public func append(buffer: Swift.Slice<UnsafeMutableRawBufferPointer>, allocator: CFAllocator? = kCFAllocatorDefault,
                       flags: CMBlockBuffer.Flags = []) throws {
        try _append(_MemoryBlock(pointer: buffer.base.baseAddress, length: buffer.base.count, free: { p, _ in _cFree(p) }),
                    range: buffer.startIndex..<buffer.endIndex, flags: flags)
    }

    public func append(length: Int, allocator: @escaping CMBlockBuffer.CustomBlockAllocator,
                       deallocator: @escaping CMBlockBuffer.CustomBlockDeallocator, range: Range<Int>? = nil,
                       flags: CMBlockBuffer.Flags = []) throws {
        guard length >= 0 else { throw Error.badLengthParameter }
        try _append(_MemoryBlock(pointer: nil, length: length, allocate: allocator, free: deallocator), range: range, flags: flags)
    }

    public func append(buffer: UnsafeMutableRawBufferPointer, deallocator: @escaping CMBlockBuffer.CustomBlockDeallocator,
                       flags: CMBlockBuffer.Flags = []) throws {
        try _append(_MemoryBlock(pointer: buffer.baseAddress, length: buffer.count, free: deallocator), range: nil, flags: flags)
    }

    public func append(buffer: Swift.Slice<UnsafeMutableRawBufferPointer>, deallocator: @escaping CMBlockBuffer.CustomBlockDeallocator,
                       flags: CMBlockBuffer.Flags = []) throws {
        try _append(_MemoryBlock(pointer: buffer.base.baseAddress, length: buffer.base.count, free: deallocator),
                    range: buffer.startIndex..<buffer.endIndex, flags: flags)
    }

    public func append<T>(bufferReference: T, flags: CMBlockBuffer.Flags = []) throws where T: CMBlockBufferProtocol {
        let source = bufferReference.owner
        let r = bufferReference.startIndex..<bufferReference.endIndex
        guard r.lowerBound >= 0, r.upperBound <= source._length else { throw Error.badOffsetParameter }
        if r.isEmpty, !flags.contains(.permitEmptyReference) { return }
        pieces += source._pieces(r)
    }

    /// Makes the memory of every block that hasn't any yet.
    public func assureBlockMemory() throws {
        for p in pieces where !p.block.assure() { throw Error.blockAllocationFailed }
    }

    /// Calls `body` with its bytes from `offset` to the end of their piece of memory, which it may change.
    public func withUnsafeMutableBytes<R>(atOffset offset: Int = 0, _ body: (UnsafeMutableRawBufferPointer) throws -> R) throws -> R {
        var lengthAtOffset = 0
        var pointer: UnsafeMutablePointer<CChar>?
        try _check(CMBlockBufferGetDataPointer(self, atOffset: offset, lengthAtOffsetOut: &lengthAtOffset, totalLengthOut: nil,
                                               dataPointerOut: &pointer))
        return try body(UnsafeMutableRawBufferPointer(start: pointer, count: lengthAtOffset))
    }
}

/// What frees a block's memory, and optionally allocates it.
public struct CMBlockBufferCustomBlockSource: @unchecked Sendable {
    public var version: UInt32
    public var AllocateBlock: ((UnsafeMutableRawPointer?, Int) -> UnsafeMutableRawPointer?)?
    public var FreeBlock: ((UnsafeMutableRawPointer?, UnsafeMutableRawPointer, Int) -> Void)?
    public var refCon: UnsafeMutableRawPointer?

    public init() {
        version = 0
        AllocateBlock = nil
        FreeBlock = nil
        refCon = nil
    }

    public init(version: UInt32, AllocateBlock: ((UnsafeMutableRawPointer?, Int) -> UnsafeMutableRawPointer?)?,
                FreeBlock: ((UnsafeMutableRawPointer?, UnsafeMutableRawPointer, Int) -> Void)?, refCon: UnsafeMutableRawPointer?) {
        self.version = version
        self.AllocateBlock = AllocateBlock
        self.FreeBlock = FreeBlock
        self.refCon = refCon
    }
}

/// Frees memory the caller handed over, as iOS's default allocator would.
func _cFree(_ p: UnsafeMutableRawPointer) { free(p) }

// MARK: - Functions

public func CMBlockBufferGetTypeID() -> CFTypeID { CMBlockBuffer.typeID }

private func _status(_ body: () throws -> Void) -> OSStatus {
    do {
        try body()
        return _noErr
    } catch let e as NSError {
        return OSStatus(truncatingIfNeeded: e.code)
    }
}

private func _block(memoryBlock: UnsafeMutableRawPointer?, length: Int,
                    customBlockSource: UnsafePointer<CMBlockBufferCustomBlockSource>?) -> _MemoryBlock {
    if let source = customBlockSource?.pointee {
        let refCon = source.refCon
        let allocate = source.AllocateBlock.map { f in { (n: Int) in f(refCon, n) } }
        let free = source.FreeBlock.map { f in { (p: UnsafeMutableRawPointer, n: Int) in f(refCon, p, n) } }
        if let memoryBlock { return _MemoryBlock(pointer: memoryBlock, length: length, free: free) }
        if allocate != nil { return _MemoryBlock(pointer: nil, length: length, allocate: allocate, free: free) }
        return .owned(length: length, now: false)
    }
    if let memoryBlock { return _MemoryBlock(pointer: memoryBlock, length: length, free: { p, _ in _cFree(p) }) }
    return .owned(length: length, now: false)
}

public func CMBlockBufferCreateEmpty(allocator structureAllocator: CFAllocator?, capacity subBlockCapacity: UInt32,
                                     flags: CMBlockBufferFlags, blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    blockBufferOut.pointee = CMBlockBuffer()
    return _noErr
}

/// A buffer over `dataLength` bytes from `offsetToData` of a memory block: the one given (freed with
/// `free()`, or the custom source's `FreeBlock`, when the buffer is done with it), or one allocated when needed.
public func CMBlockBufferCreateWithMemoryBlock(allocator structureAllocator: CFAllocator?, memoryBlock: UnsafeMutableRawPointer?,
                                               blockLength: Int, blockAllocator: CFAllocator?,
                                               customBlockSource: UnsafePointer<CMBlockBufferCustomBlockSource>?,
                                               offsetToData: Int, dataLength: Int, flags: CMBlockBufferFlags,
                                               blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    let b = CMBlockBuffer()
    let status = CMBlockBufferAppendMemoryBlock(b, memoryBlock: memoryBlock, length: blockLength, blockAllocator: blockAllocator,
                                                customBlockSource: customBlockSource, offsetToData: offsetToData,
                                                dataLength: dataLength, flags: flags)
    if status == _noErr { blockBufferOut.pointee = b }
    return status
}

public func CMBlockBufferCreateWithBufferReference(allocator structureAllocator: CFAllocator?, referenceBuffer bufferReference: CMBlockBuffer,
                                                   offsetToData: Int, dataLength: Int, flags: CMBlockBufferFlags,
                                                   blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    let b = CMBlockBuffer()
    let status = CMBlockBufferAppendBufferReference(b, targetBBuf: bufferReference, offsetToData: offsetToData,
                                                    dataLength: dataLength, flags: flags)
    if status == _noErr { blockBufferOut.pointee = b }
    return status
}

public func CMBlockBufferCreateContiguous(allocator structureAllocator: CFAllocator?, sourceBuffer: CMBlockBuffer,
                                          blockAllocator: CFAllocator?, customBlockSource: UnsafePointer<CMBlockBufferCustomBlockSource>?,
                                          offsetToData: Int, dataLength: Int, flags: CMBlockBufferFlags,
                                          blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    let length = dataLength == 0 ? sourceBuffer._length - offsetToData : dataLength
    guard offsetToData >= 0, length >= 0, offsetToData + length <= sourceBuffer._length else { return kCMBlockBufferBadOffsetParameterErr }
    let range = offsetToData..<(offsetToData + length)
    let alwaysCopy = flags & kCMBlockBufferAlwaysCopyDataFlag != 0
    if !alwaysCopy, sourceBuffer._isContiguous(range) {
        return CMBlockBufferCreateWithBufferReference(allocator: structureAllocator, referenceBuffer: sourceBuffer,
                                                      offsetToData: offsetToData, dataLength: length, flags: flags,
                                                      blockBufferOut: blockBufferOut)
    }
    let b = CMBlockBuffer()
    let block = _block(memoryBlock: nil, length: length, customBlockSource: customBlockSource)
    guard block.assure(), let base = block.pointer else { return kCMBlockBufferBlockAllocationFailedErr }
    let status = sourceBuffer._walk(range) { p, n, at in (base + at).copyMemory(from: p, byteCount: n) }
    guard status == _noErr else { return status }
    b.pieces = length > 0 ? [.init(block: block, offset: 0, length: length)] : []
    blockBufferOut.pointee = b
    return _noErr
}

public func CMBlockBufferAppendMemoryBlock(_ theBuffer: CMBlockBuffer, memoryBlock: UnsafeMutableRawPointer?, length blockLength: Int,
                                           blockAllocator: CFAllocator?, customBlockSource: UnsafePointer<CMBlockBufferCustomBlockSource>?,
                                           offsetToData: Int, dataLength: Int, flags: CMBlockBufferFlags) -> OSStatus {
    guard blockLength >= 0, dataLength >= 0 else { return kCMBlockBufferBadLengthParameterErr }
    guard offsetToData >= 0, offsetToData + dataLength <= blockLength else { return kCMBlockBufferBadOffsetParameterErr }
    let block = _block(memoryBlock: memoryBlock, length: blockLength, customBlockSource: customBlockSource)
    return _status {
        try theBuffer._append(block, range: offsetToData..<(offsetToData + dataLength), flags: CMBlockBuffer.Flags(rawValue: flags))
    }
}

public func CMBlockBufferAppendBufferReference(_ theBuffer: CMBlockBuffer, targetBBuf: CMBlockBuffer, offsetToData: Int,
                                               dataLength: Int, flags: CMBlockBufferFlags) -> OSStatus {
    // A length of zero means up to the end, unless empty references are allowed.
    let permitEmpty = flags & kCMBlockBufferPermitEmptyReferenceFlag != 0
    let length = dataLength == 0 && !permitEmpty ? targetBBuf._length - offsetToData : dataLength
    guard offsetToData >= 0, length >= 0, offsetToData + length <= targetBBuf._length else { return kCMBlockBufferBadOffsetParameterErr }
    theBuffer.pieces += targetBBuf._pieces(offsetToData..<(offsetToData + length))
    return _noErr
}

public func CMBlockBufferAssureBlockMemory(_ theBuffer: CMBlockBuffer) -> OSStatus { _status { try theBuffer.assureBlockMemory() } }

public func CMBlockBufferCopyDataBytes(_ theSourceBuffer: CMBlockBuffer, atOffset offsetToData: Int, dataLength: Int,
                                       destination: UnsafeMutableRawPointer) -> OSStatus {
    guard offsetToData >= 0, dataLength >= 0, offsetToData + dataLength <= theSourceBuffer._length else {
        return kCMBlockBufferBadOffsetParameterErr
    }
    return theSourceBuffer._walk(offsetToData..<(offsetToData + dataLength)) { p, n, at in (destination + at).copyMemory(from: p, byteCount: n) }
}

public func CMBlockBufferReplaceDataBytes(with sourceBytes: UnsafeRawPointer, blockBuffer destinationBuffer: CMBlockBuffer,
                                          offsetIntoDestination: Int, dataLength: Int) -> OSStatus {
    guard offsetIntoDestination >= 0, dataLength >= 0, offsetIntoDestination + dataLength <= destinationBuffer._length else {
        return kCMBlockBufferBadOffsetParameterErr
    }
    return destinationBuffer._walk(offsetIntoDestination..<(offsetIntoDestination + dataLength)) { p, n, at in
        p.copyMemory(from: sourceBytes + at, byteCount: n)
    }
}

public func CMBlockBufferFillDataBytes(with fillByte: CChar, blockBuffer destinationBuffer: CMBlockBuffer, offsetIntoDestination: Int,
                                       dataLength: Int) -> OSStatus {
    guard offsetIntoDestination >= 0, dataLength >= 0, offsetIntoDestination + dataLength <= destinationBuffer._length else {
        return kCMBlockBufferBadOffsetParameterErr
    }
    return destinationBuffer._walk(offsetIntoDestination..<(offsetIntoDestination + dataLength)) { p, n, _ in
        p.initializeMemory(as: UInt8.self, repeating: UInt8(bitPattern: fillByte), count: n)
    }
}

public func CMBlockBufferGetDataLength(_ theBuffer: CMBlockBuffer) -> Int { theBuffer._length }

public func CMBlockBufferIsEmpty(_ theBuffer: CMBlockBuffer) -> Bool { theBuffer.isEmpty }

public func CMBlockBufferIsRangeContiguous(_ theBuffer: CMBlockBuffer, atOffset offset: Int, length: Int) -> Bool {
    let n = length == 0 ? theBuffer._length - offset : length
    guard offset >= 0, n >= 0, offset + n <= theBuffer._length else { return false }
    return theBuffer._isContiguous(offset..<(offset + n))
}

/// A pointer to the bytes at `offset`, how many follow it in the same piece of memory, and the buffer's length.
public func CMBlockBufferGetDataPointer(_ theBuffer: CMBlockBuffer, atOffset offset: Int, lengthAtOffsetOut: UnsafeMutablePointer<Int>?,
                                        totalLengthOut: UnsafeMutablePointer<Int>?,
                                        dataPointerOut: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> OSStatus {
    let total = theBuffer._length
    guard offset >= 0, offset < total || (offset == 0 && total == 0) else { return kCMBlockBufferBadOffsetParameterErr }
    totalLengthOut?.pointee = total
    var at = 0
    for p in theBuffer.pieces {
        defer { at += p.length }
        guard offset < at + p.length else { continue }
        guard p.block.assure(), let base = p.block.pointer else { return kCMBlockBufferBlockAllocationFailedErr }
        lengthAtOffsetOut?.pointee = at + p.length - offset
        dataPointerOut?.pointee = (base + p.offset + (offset - at)).assumingMemoryBound(to: CChar.self)
        return _noErr
    }
    lengthAtOffsetOut?.pointee = 0
    dataPointerOut?.pointee = nil
    return total == 0 ? kCMBlockBufferEmptyBBufErr : kCMBlockBufferBadOffsetParameterErr
}

/// Like `CMBlockBufferGetDataPointer`, but when the range isn't in one piece of memory, copies it into
/// `temporaryBlock` and points there.
public func CMBlockBufferAccessDataBytes(_ theBuffer: CMBlockBuffer, atOffset offset: Int, length: Int, temporaryBlock: UnsafeMutableRawPointer,
                                         returnedPointerOut: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> OSStatus {
    guard offset >= 0, length >= 0, offset + length <= theBuffer._length else { return kCMBlockBufferBadOffsetParameterErr }
    if theBuffer._isContiguous(offset..<(offset + length)) {
        return CMBlockBufferGetDataPointer(theBuffer, atOffset: offset, lengthAtOffsetOut: nil, totalLengthOut: nil,
                                           dataPointerOut: returnedPointerOut)
    }
    let status = CMBlockBufferCopyDataBytes(theBuffer, atOffset: offset, dataLength: length, destination: temporaryBlock)
    if status == _noErr { returnedPointerOut.pointee = temporaryBlock.assumingMemoryBound(to: CChar.self) }
    return status
}
