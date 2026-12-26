// Swift's value types over block buffers: a read-only one that is a collection of bytes (slices keep the base's
// indices, as with Data), a noncopyable mutable one that owns its memory, their contiguous regions, and a pool that
// recycles the memory of mutable ones. Each wraps a CMBlockBuffer, which `withUnsafeBlockBuffer` hands out.
// Pure Swift.
import Foundation
import Dispatch

extension CMBlockBuffer {
    /// The byte at an offset.
    func _byte(at offset: Int) -> UInt8 {
        var at = 0
        for p in pieces {
            if offset < at + p.length {
                _ = p.block.assure()
                return p.block.pointer!.load(fromByteOffset: p.offset + offset - at, as: UInt8.self)
            }
            at += p.length
        }
        preconditionFailure("Index out of range")
    }

    func _setByte(_ value: UInt8, at offset: Int) {
        var at = 0
        for p in pieces {
            if offset < at + p.length {
                _ = p.block.assure()
                p.block.pointer!.storeBytes(of: value, toByteOffset: p.offset + offset - at, as: UInt8.self)
                return
            }
            at += p.length
        }
        preconditionFailure("Index out of range")
    }

    /// The pieces of a range, each with the offset it starts at in this buffer.
    func _regions(_ range: Range<Int>) -> [(start: Int, piece: Piece)] {
        var out: [(Int, Piece)] = [], at = 0
        for p in pieces {
            defer { at += p.length }
            let lo = max(at, range.lowerBound), hi = min(at + p.length, range.upperBound)
            guard lo < hi else { continue }
            _ = p.block.assure()
            out.append((lo, Piece(block: p.block, offset: p.offset + lo - at, length: hi - lo)))
        }
        return out
    }

    /// A new buffer over a range of this one's pieces.
    func _referencing(_ range: Range<Int>) -> CMBlockBuffer {
        let b = CMBlockBuffer()
        b.pieces = _pieces(range)
        return b
    }

    /// A block of `count` bytes, from the source when there is one, allocated now.
    static func _block(count: Int, source: CMMutableDataBlockBuffer.BlockSource?) -> _MemoryBlock {
        guard let source else { return .owned(length: count, now: true) }
        let memory = source.allocate(count)
        precondition(memory.count >= count, "CMMutableDataBlockBuffer.BlockSource: the allocation is too small")
        return _MemoryBlock(pointer: memory.baseAddress, length: count, free: { _, _ in source.deallocate(memory) })
    }
}

// MARK: - Read-only

/// Bytes in one or more blocks of memory that don't change.
public struct CMReadOnlyDataBlockBuffer: @unchecked Sendable, CMSampleBuffer.MultiSampleContent,
    CMSampleBuffer.ContentWithFormatDescription, RandomAccessCollection, DataProtocol {
    public typealias Element = UInt8
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<CMReadOnlyDataBlockBuffer>
    public typealias SubSequence = CMReadOnlyDataBlockBuffer
    public typealias Regions = [CMReadOnlyDataBlockBuffer.BlockRegion]

    /// The buffer, which nothing changes once it's here; `range` is the part of it this value covers, in the
    /// indices of the value it was sliced from.
    let _buffer: CMBlockBuffer
    let _base: Int
    public let startIndex: Int
    public let endIndex: Int

    init(_buffer: CMBlockBuffer, base: Int = 0, range: Range<Int>? = nil) {
        self._buffer = _buffer
        _base = base
        let r = range ?? base..<(base + _buffer._length)
        startIndex = r.lowerBound
        endIndex = r.upperBound
    }

    /// The range of `_buffer` this value covers.
    var _range: Range<Int> { (startIndex - _base)..<(endIndex - _base) }

    public init(subBlockCapacity: Int = 0) { self.init(_buffer: CMBlockBuffer()) }

    public init(_ data: Data) {
        let block = _MemoryBlock.owned(length: data.count, now: true)
        if let p = block.pointer { data.copyBytes(to: p.assumingMemoryBound(to: UInt8.self), count: data.count) }
        let b = CMBlockBuffer()
        if !data.isEmpty { b.pieces = [.init(block: block, offset: 0, length: data.count)] }
        self.init(_buffer: b)
    }

    public init(_ dispatchData: DispatchData) {
        self.init(Data(dispatchData))
    }

    public init(_ source: consuming CMMutableDataBlockBuffer) {
        self.init(_buffer: source._take())
    }

    /// Wraps a block buffer, which nothing may change afterwards.
    public init(unsafeBlockBuffer: sending CMBlockBuffer) {
        self.init(_buffer: unsafeBlockBuffer)
    }

    public var count: Int { endIndex - startIndex }
    public var isEmpty: Bool { startIndex == endIndex }
    public var indices: Range<Int> { startIndex..<endIndex }

    public func index(after i: Int) -> Int { i + 1 }
    public func index(before i: Int) -> Int { i - 1 }

    public subscript(position: CMReadOnlyDataBlockBuffer.Index) -> UInt8 {
        precondition(position >= startIndex && position < endIndex, "Index out of range")
        return _buffer._byte(at: position - _base)
    }

    public subscript(range: Range<CMReadOnlyDataBlockBuffer.Index>) -> CMReadOnlyDataBlockBuffer {
        precondition(range.lowerBound >= startIndex && range.upperBound <= endIndex, "Range out of bounds")
        return CMReadOnlyDataBlockBuffer(_buffer: _buffer, base: _base, range: range)
    }

    /// Whether the bytes are in one block of memory.
    public var isContiguous: Bool { _buffer._isContiguous(_range) }

    /// The runs of bytes that are each in one block of memory.
    public var regions: [CMReadOnlyDataBlockBuffer.BlockRegion] {
        _buffer._regions(_range).map { BlockRegion(startIndex: $0.start + _base, piece: $0.piece) }
    }

    public func withContiguousStorageIfAvailable<R>(_ body: (UnsafeBufferPointer<UInt8>) throws -> R) rethrows -> R? {
        guard isContiguous else { return nil }
        guard let region = regions.first else { return try body(UnsafeBufferPointer(start: nil, count: 0)) }
        return try region.withUnsafeBytes { try body($0.bindMemory(to: UInt8.self)) }
    }

    public func withContiguousStorageIfAvailable<R>(_ body: (UnsafeRawBufferPointer) throws -> sending R) rethrows -> sending R? {
        guard isContiguous else { return nil }
        guard let region = regions.first else { return try body(UnsafeRawBufferPointer(start: nil, count: 0)) }
        return try region.withUnsafeBytes(body)
    }

    /// Calls `body` with a block buffer of these bytes, which it must not change.
    public func withUnsafeBlockBuffer<R>(_ body: (CMBlockBuffer) throws -> sending R) rethrows -> sending R where R: ~Copyable {
        if _range == 0..<_buffer._length { return try body(_buffer) }
        return try body(_buffer._referencing(_range))
    }

    /// Adds another's bytes at the end, sharing their memory.
    public mutating func append(referenceOf other: CMReadOnlyDataBlockBuffer, optimizeDepth: Bool = true) {
        let b = _buffer._referencing(_range)
        b.pieces += other._buffer._pieces(other._range)
        self = CMReadOnlyDataBlockBuffer(_buffer: b, base: startIndex)
    }

    public mutating func append(referenceOf other: consuming CMMutableDataBlockBuffer, optimizeDepth: Bool = true) {
        append(referenceOf: CMReadOnlyDataBlockBuffer(other), optimizeDepth: optimizeDepth)
    }

    public static func + (a: CMReadOnlyDataBlockBuffer, b: CMReadOnlyDataBlockBuffer) -> CMReadOnlyDataBlockBuffer {
        var out = a
        out.append(referenceOf: b)
        return out
    }

    public static func + (a: CMReadOnlyDataBlockBuffer, b: consuming CMMutableDataBlockBuffer) -> CMReadOnlyDataBlockBuffer {
        a + CMReadOnlyDataBlockBuffer(b)
    }

    public static func += (lhs: inout CMReadOnlyDataBlockBuffer, rhs: CMReadOnlyDataBlockBuffer) {
        lhs.append(referenceOf: rhs)
    }

    public static func += (lhs: inout CMReadOnlyDataBlockBuffer, rhs: consuming CMMutableDataBlockBuffer) {
        lhs.append(referenceOf: rhs)
    }

    /// Bytes in one block of memory.
    public struct BlockRegion: @unchecked Sendable, RandomAccessCollection, DataProtocol, ContiguousBytes {
        public typealias Element = UInt8
        public typealias Index = CMReadOnlyDataBlockBuffer.Index
        public typealias Indices = CMReadOnlyDataBlockBuffer.Indices
        public typealias Iterator = IndexingIterator<CMReadOnlyDataBlockBuffer.BlockRegion>
        public typealias SubSequence = Slice<CMReadOnlyDataBlockBuffer.BlockRegion>
        public typealias Regions = CollectionOfOne<CMReadOnlyDataBlockBuffer.BlockRegion>

        let block: _MemoryBlock
        let offset: Int
        public let startIndex: Int
        public let count: Int

        init(startIndex: Int, piece: CMBlockBuffer.Piece) {
            self.startIndex = startIndex
            block = piece.block
            offset = piece.offset
            count = piece.length
        }

        public var endIndex: Int { startIndex + count }
        public var regions: CollectionOfOne<CMReadOnlyDataBlockBuffer.BlockRegion> { CollectionOfOne(self) }

        public func index(after i: Int) -> Int { i + 1 }
        public func index(before i: Int) -> Int { i - 1 }

        public subscript(position: CMReadOnlyDataBlockBuffer.BlockRegion.Index) -> UInt8 {
            precondition(position >= startIndex && position < endIndex, "Index out of range")
            return block.pointer!.load(fromByteOffset: offset + position - startIndex, as: UInt8.self)
        }

        public func withUnsafeBytes<ResultType>(_ body: (UnsafeRawBufferPointer) throws -> ResultType) rethrows -> ResultType {
            try body(UnsafeRawBufferPointer(start: block.pointer.map { $0 + offset }, count: count))
        }

        public func withContiguousStorageIfAvailable<R>(_ body: (UnsafeBufferPointer<UInt8>) throws -> R) rethrows -> R? {
            try withUnsafeBytes { try body($0.bindMemory(to: UInt8.self)) }
        }
    }
}

// MARK: - Mutable

/// Bytes in one or more blocks of memory that this value owns and may change.
public struct CMMutableDataBlockBuffer: ~Copyable, @unchecked Sendable {
    public typealias Index = Int
    public typealias Indices = Range<Int>

    var _buffer: CMBlockBuffer
    let _source: BlockSource?

    init(_buffer: CMBlockBuffer, source: BlockSource?) {
        self._buffer = _buffer
        _source = source
    }

    /// The buffer, for a value that takes this one over.
    consuming func _take() -> CMBlockBuffer { _buffer }

    public init(count: Int = 0, blockSource: CMMutableDataBlockBuffer.BlockSource? = nil) {
        precondition(count >= 0, "CMMutableDataBlockBuffer: negative count")
        let b = CMBlockBuffer()
        if count > 0 { b.pieces = [.init(block: CMBlockBuffer._block(count: count, source: blockSource), offset: 0, length: count)] }
        self.init(_buffer: b, source: blockSource)
    }

    public init(subBlockCapacity: Int, blockSource: CMMutableDataBlockBuffer.BlockSource? = nil) {
        self.init(_buffer: CMBlockBuffer(), source: blockSource)
    }

    /// The bytes of each of the list's buffers, one after the other.
    public init(copying audioBuffers: UnsafePointer<AudioBufferList>, blockSource: CMMutableDataBlockBuffer.BlockSource? = nil) {
        let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: audioBuffers))
        let total = list.reduce(0) { $0 + Int($1.mDataByteSize) }
        self.init(count: total, blockSource: blockSource)
        var at = 0
        for buffer in list where buffer.mDataByteSize > 0 {
            if let data = buffer.mData {
                _write(UnsafeRawBufferPointer(start: data, count: Int(buffer.mDataByteSize)), at: at)
            }
            at += Int(buffer.mDataByteSize)
        }
    }

    /// Wraps a block buffer that nothing else uses.
    public init(unsafeBlockBuffer: sending CMBlockBuffer) {
        self.init(_buffer: unsafeBlockBuffer, source: nil)
    }

    public var count: Int { _buffer._length }
    public var isEmpty: Bool { _buffer.pieces.isEmpty || count == 0 }
    public var startIndex: Int { 0 }
    public var endIndex: Int { count }
    public var indices: CMMutableDataBlockBuffer.Indices { 0..<count }

    public subscript(position: Int) -> UInt8 {
        get {
            precondition(position >= 0 && position < count, "Index out of range")
            return _buffer._byte(at: position)
        }
        set {
            precondition(position >= 0 && position < count, "Index out of range")
            _buffer._setByte(newValue, at: position)
        }
    }

    public var isContiguous: Bool { _buffer._isContiguous(0..<count) }

    public func isRangeContiguous(_ range: Range<Int>) -> Bool {
        precondition(range.lowerBound >= 0 && range.upperBound <= count, "Range out of bounds")
        return _buffer._isContiguous(range)
    }

    /// Adds `count` bytes at the end, in new memory.
    public mutating func extend(by count: Int) {
        precondition(count >= 0, "CMMutableDataBlockBuffer: negative count")
        guard count > 0 else { return }
        _buffer.pieces.append(.init(block: CMBlockBuffer._block(count: count, source: _source), offset: 0, length: count))
    }

    /// Adds another's bytes, or a range of them, at the end, taking over their memory.
    public mutating func append(referenceOf other: consuming CMMutableDataBlockBuffer, range: Range<Int>? = nil, optimizeDepth: Bool = true) {
        let source = other._take()
        let r = range ?? 0..<source._length
        precondition(r.lowerBound >= 0 && r.upperBound <= source._length, "Range out of bounds")
        _buffer.pieces += source._pieces(r)
    }

    public static func += (lhs: inout CMMutableDataBlockBuffer, rhs: consuming CMMutableDataBlockBuffer) {
        lhs.append(referenceOf: rhs)
    }

    func _write(_ bytes: UnsafeRawBufferPointer, at offset: Int) {
        guard let base = bytes.baseAddress, !bytes.isEmpty else { return }
        _ = _buffer._walk(offset..<(offset + bytes.count)) { p, n, at in p.copyMemory(from: base + at, byteCount: n) }
    }

    /// Copies all the bytes to the start of `destination`, which must hold them.
    public func copyBytes(to destination: UnsafeMutableRawBufferPointer) {
        copyBytes(to: destination, from: 0..<count)
    }

    public func copyBytes<R>(to destination: UnsafeMutableRawBufferPointer, from range: R) where R: RangeExpression, R.Bound == Int {
        let r = range.relative(to: 0..<count)
        precondition(r.lowerBound >= 0 && r.upperBound <= count, "Range out of bounds")
        precondition(destination.count >= r.count, "CMMutableDataBlockBuffer.copyBytes: the destination is too small")
        guard let base = destination.baseAddress else { return }
        _ = _buffer._walk(r) { p, n, at in (base + at).copyMemory(from: p, byteCount: n) }
    }

    public mutating func replaceAll(repeating byte: UInt8) {
        replaceSubrange(0..<count, repeating: byte)
    }

    /// Writes the bytes over all of them; there must be as many.
    public mutating func replaceAll(with bytes: UnsafeRawBufferPointer) {
        replaceSubrange(0..<count, with: bytes)
    }

    public mutating func replaceAll(with bytes: some DataProtocol) {
        replaceSubrange(0..<count, with: bytes)
    }

    public mutating func replaceSubrange(_ range: Range<Int>, repeating byte: UInt8) {
        precondition(range.lowerBound >= 0 && range.upperBound <= count, "Range out of bounds")
        _ = _buffer._walk(range) { p, n, _ in p.initializeMemory(as: UInt8.self, repeating: byte, count: n) }
    }

    /// Writes the bytes over the range, which must be as long.
    public mutating func replaceSubrange(_ range: Range<Int>, with bytes: UnsafeRawBufferPointer) {
        precondition(range.lowerBound >= 0 && range.upperBound <= count, "Range out of bounds")
        precondition(bytes.count == range.count, "CMMutableDataBlockBuffer: the bytes and the range differ in length")
        _write(bytes, at: range.lowerBound)
    }

    public mutating func replaceSubrange(_ range: Range<Int>, with bytes: some DataProtocol) {
        precondition(range.lowerBound >= 0 && range.upperBound <= count, "Range out of bounds")
        precondition(bytes.count == range.count, "CMMutableDataBlockBuffer: the bytes and the range differ in length")
        var at = range.lowerBound
        for region in bytes.regions {
            region.withUnsafeBytes { _write($0, at: at) }
            at += region.count
        }
    }

    public func withContiguousStorageIfAvailable<R>(in range: Range<Int>? = nil,
                                                    _ body: (UnsafeRawBufferPointer) throws -> sending R) rethrows -> sending R? {
        let r = range ?? 0..<count
        precondition(r.lowerBound >= 0 && r.upperBound <= count, "Range out of bounds")
        guard _buffer._isContiguous(r) else { return nil }
        guard let region = _buffer._regions(r).first else { return try body(UnsafeRawBufferPointer(start: nil, count: 0)) }
        return try body(UnsafeRawBufferPointer(start: region.piece.block.pointer! + region.piece.offset, count: region.piece.length))
    }

    public mutating func withContiguousMutableStorageIfAvailable<R>(
        in range: Range<Int>? = nil, _ body: (UnsafeMutableRawBufferPointer) throws -> sending R) rethrows -> sending R? {
        let r = range ?? 0..<count
        precondition(r.lowerBound >= 0 && r.upperBound <= count, "Range out of bounds")
        guard _buffer._isContiguous(r) else { return nil }
        guard let region = _buffer._regions(r).first else { return try body(UnsafeMutableRawBufferPointer(start: nil, count: 0)) }
        return try body(UnsafeMutableRawBufferPointer(start: region.piece.block.pointer! + region.piece.offset, count: region.piece.length))
    }

    public func withUnsafeBlockBuffer<R>(_ body: (CMBlockBuffer) throws -> sending R) rethrows -> sending R where R: ~Copyable {
        try body(_buffer)
    }

    public func withUnsafeBlockRegions<R>(_ body: ([CMReadOnlyDataBlockBuffer.BlockRegion]) throws -> sending R) rethrows -> sending R {
        try body(_buffer._regions(0..<count).map { CMReadOnlyDataBlockBuffer.BlockRegion(startIndex: $0.start, piece: $0.piece) })
    }

    public mutating func withUnsafeMutableBlockRegions<R>(_ body: ([CMMutableDataBlockBuffer.BlockRegion]) throws -> sending R)
        rethrows -> sending R {
        try body(_buffer._regions(0..<count).map { BlockRegion(startIndex: $0.start, piece: $0.piece) })
    }

    /// Bytes in one block of memory, which may be changed.
    public struct BlockRegion: @unchecked Sendable, RandomAccessCollection, DataProtocol, ContiguousBytes {
        public typealias Element = UInt8
        public typealias Index = CMMutableDataBlockBuffer.Index
        public typealias Indices = CMMutableDataBlockBuffer.Indices
        public typealias Iterator = IndexingIterator<CMMutableDataBlockBuffer.BlockRegion>
        public typealias SubSequence = Slice<CMMutableDataBlockBuffer.BlockRegion>
        public typealias Regions = CollectionOfOne<CMMutableDataBlockBuffer.BlockRegion>

        let block: _MemoryBlock
        let offset: Int
        public let startIndex: Int
        public let count: Int

        init(startIndex: Int, piece: CMBlockBuffer.Piece) {
            self.startIndex = startIndex
            block = piece.block
            offset = piece.offset
            count = piece.length
        }

        public var endIndex: Int { startIndex + count }
        public var regions: CollectionOfOne<CMMutableDataBlockBuffer.BlockRegion> { CollectionOfOne(self) }

        public func index(after i: Int) -> Int { i + 1 }
        public func index(before i: Int) -> Int { i - 1 }

        public subscript(position: CMMutableDataBlockBuffer.BlockRegion.Index) -> UInt8 {
            get {
                precondition(position >= startIndex && position < endIndex, "Index out of range")
                return block.pointer!.load(fromByteOffset: offset + position - startIndex, as: UInt8.self)
            }
            set {
                precondition(position >= startIndex && position < endIndex, "Index out of range")
                block.pointer!.storeBytes(of: newValue, toByteOffset: offset + position - startIndex, as: UInt8.self)
            }
        }

        public func withUnsafeBytes<ResultType>(_ body: (UnsafeRawBufferPointer) throws -> ResultType) rethrows -> ResultType {
            try body(UnsafeRawBufferPointer(start: block.pointer.map { $0 + offset }, count: count))
        }

        public func withUnsafeMutableBytes<ResultType>(_ body: (UnsafeMutableRawBufferPointer) throws -> ResultType) rethrows -> ResultType {
            try body(UnsafeMutableRawBufferPointer(start: block.pointer.map { $0 + offset }, count: count))
        }
    }

    /// Where a mutable buffer's memory comes from and goes back to.
    public struct BlockSource: Sendable {
        public var allocate: @Sendable (Int) -> UnsafeMutableRawBufferPointer
        public var deallocate: @Sendable (UnsafeMutableRawBufferPointer) -> Void

        public init(allocate: @escaping @Sendable (Int) -> UnsafeMutableRawBufferPointer,
                    deallocate: @escaping @Sendable (UnsafeMutableRawBufferPointer) -> Void) {
            self.allocate = allocate
            self.deallocate = deallocate
        }
    }

    /// Recycles the memory of the buffers it makes: memory a buffer is done with is kept for the next buffer of the
    /// same size, and freed once it has gone unused for the age-out duration.
    public final class MemoryPool: @unchecked Sendable {
        private let lock = NSLock()
        private let ageOutDuration: TimeInterval
        private var free: [Int: [(memory: UnsafeMutableRawBufferPointer, since: TimeInterval)]] = [:]

        public init(ageOutDuration: TimeInterval = 0.5) {
            self.ageOutDuration = ageOutDuration
        }

        deinit { flush() }

        private static func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

        /// Frees the memory that has waited too long; the caller holds the lock.
        private func ageOut(_ now: TimeInterval) {
            for (size, entries) in free {
                let kept = entries.filter { now - $0.since < ageOutDuration }
                for e in entries where now - e.since >= ageOutDuration { e.memory.deallocate() }
                free[size] = kept.isEmpty ? nil : kept
            }
        }

        private func take(_ count: Int) -> UnsafeMutableRawBufferPointer {
            lock.withLock {
                let now = Self.now()
                ageOut(now)
                if let m = free[count]?.popLast()?.memory { return m }
                return UnsafeMutableRawBufferPointer.allocate(byteCount: max(count, 1), alignment: 16)
            }
        }

        private func give(_ memory: UnsafeMutableRawBufferPointer, size: Int) {
            lock.withLock {
                let now = Self.now()
                ageOut(now)
                free[size, default: []].append((memory, now))
            }
        }

        var _source: BlockSource {
            BlockSource(allocate: { [self] n in UnsafeMutableRawBufferPointer(rebasing: take(n)[0..<n]) },
                        deallocate: { [self] m in
                            give(UnsafeMutableRawBufferPointer(start: m.baseAddress, count: max(m.count, 1)), size: m.count)
                        })
        }

        /// Frees all the memory it keeps.
        public final func flush() {
            lock.withLock {
                for entries in free.values { for e in entries { e.memory.deallocate() } }
                free.removeAll()
            }
        }

        public final func makeBlockBuffer(count: Int) -> CMMutableDataBlockBuffer {
            CMMutableDataBlockBuffer(count: count, blockSource: _source)
        }

        public final func makeBlockBuffer(copying audioBuffers: UnsafePointer<AudioBufferList>) -> CMMutableDataBlockBuffer {
            CMMutableDataBlockBuffer(copying: audioBuffers, blockSource: _source)
        }
    }
}
