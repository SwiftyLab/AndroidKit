import Foundation

/// A protocol of the app's own, written as a framer: it turns the bytes of the protocol below (TCP, TLS, UDP) into
/// messages and back. A connection whose parameters list framer options in their application protocols runs the
/// framer over its channel; each framer has a serial queue of its own, on which all its handlers run.
public class NWProtocolFramer: NWProtocol, @unchecked Sendable {
    /// What a framer is: its label and how to start an instance.
    public class Definition: NWProtocolDefinition, @unchecked Sendable {
        /// Sets an instance's handlers and says whether it's ready.
        let start: @Sendable (NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult

        init(label: String, start: @escaping @Sendable (NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult) {
            self.start = start
            super.init(name: label)
        }

        /// A framer run by instances of `implementation`, one per connection.
        public convenience init(implementation: any NWProtocolFramerImplementation.Type) {
            self.init(label: implementation.label) { instance in
                let made = implementation.init(framer: instance)
                instance.handlers = .init(
                    input: { made.handleInput(framer: $0) },
                    output: { made.handleOutput(framer: $0, message: $1, messageLength: $2, isComplete: $3) },
                    wakeup: { made.wakeup(framer: $0) },
                    stop: { made.stop(framer: $0) },
                    cleanup: { made.cleanup(framer: $0) },
                    owner: made)
                return made.start(framer: instance)
            }
        }
    }

    /// A framer's settings, with values the app keeps for its instances.
    public class Options: NWProtocolOptions, @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String: Any] = [:]

        public init(definition: NWProtocolFramer.Definition) { super.init(definition: definition) }

        var framerDefinition: NWProtocolFramer.Definition { definition as! NWProtocolFramer.Definition }

        public subscript(key: String) -> Any? {
            get { lock.withLock { values[key] } }
            set { lock.withLock { values[key] = newValue } }
        }
    }

    /// A framed message's values, which the framer sets on the way in and the app on the way out.
    public class Message: NWProtocolMetadata, @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String: Any] = [:]
        private var disposers: [String: (UnsafeMutableRawPointer) -> Void] = [:]

        public init(definition: NWProtocolFramer.Definition) { super.init(definition: definition) }

        /// A message of the instance's framer.
        public convenience init(instance: NWProtocolFramer.Instance) { self.init(definition: instance.definition) }

        deinit {
            for (key, dispose) in disposers {
                if let pointer = values[key] as? UnsafeMutableRawPointer { dispose(pointer) }
            }
        }

        public subscript(key: String) -> Any? {
            get { lock.withLock { values[key] } }
            set {
                let disposed = lock.withLock { () -> ((UnsafeMutableRawPointer) -> Void, UnsafeMutableRawPointer)? in
                    defer { values[key] = newValue }
                    guard let dispose = disposers.removeValue(forKey: key), let old = values[key] as? UnsafeMutableRawPointer else { return nil }
                    return (dispose, old)
                }
                if let (dispose, old) = disposed { dispose(old) }
            }
        }

        /// A raw value of the C API, with what frees it when it's replaced or the message goes.
        func setRaw(_ key: String, _ value: UnsafeMutableRawPointer?, dispose: ((UnsafeMutableRawPointer) -> Void)?) {
            self[key] = value
            if let dispose, value != nil { lock.withLock { disposers[key] = dispose } }
        }
    }

    /// Whether an instance is ready when it starts, or calls `markReady()` later (after a handshake of its own).
    public enum StartResult: Hashable, Sendable {
        case ready
        case willMarkReady
    }

    /// A framer running on one connection: the calls its handlers make to read and write.
    public final class Instance: CustomDebugStringConvertible, @unchecked Sendable {
        /// When `wakeup` is next called.
        public enum WakeupTime: Sendable {
            case milliseconds(UInt64)
            case forever
        }

        struct Handlers {
            var input: ((Instance) -> Int)?
            var output: ((Instance, Message, Int, Bool) -> Void)?
            var wakeup: ((Instance) -> Void)?
            var stop: ((Instance) -> Bool)?
            var cleanup: ((Instance) -> Void)?
            /// What made the handlers, kept as long as the instance.
            var owner: AnyObject?
        }

        let definition: Definition
        let framerOptions: Options
        let queue: DispatchQueue
        private let queueKey = DispatchSpecificKey<Bool>()
        weak var channel: FramerChannel?
        var handlers = Handlers()
        private let connectionParameters: NWParameters?

        init(options: Options, parameters: NWParameters?) {
            definition = options.framerDefinition
            framerOptions = options
            connectionParameters = parameters
            queue = DispatchQueue(label: "Network.NWProtocolFramer.\(options.definition.name)")
            queue.setSpecific(key: queueKey, value: true)
        }

        var isOnQueue: Bool { DispatchQueue.getSpecific(key: queueKey) == true }

        /// Runs `body` on the framer's queue, at once when already there.
        func onQueue<T>(_ body: () -> T) -> T { isOnQueue ? body() : queue.sync(execute: body) }

        public final var debugDescription: String { "framer \(definition.name)" }

        public final func markReady() { channel?.markReady() }

        /// Fails the connection with `error`, or with `ECONNABORTED` when nil.
        public final func markFailed(error: NWError?) { channel?.markFailed(error ?? .posix(.ECONNABORTED)) }

        /// Looks at the input that has come in: `parse` sees at most `maximumLength` bytes (nil when fewer than
        /// `minimumIncompleteLength` are there) and returns how many it consumed. False when there weren't enough.
        public final func parseInput(minimumIncompleteLength: Int, maximumLength: Int,
                                     parse: (_ buffer: UnsafeMutableRawBufferPointer?, _ isComplete: Bool) -> Int) -> Bool {
            channel?.parseInput(minimum: minimumIncompleteLength, maximum: maximumLength, parse: parse) ?? false
        }

        /// Delivers a message's bytes, or a part of them, to the app.
        public final func deliverInput(data: Data, message: NWProtocolFramer.Message, isComplete: Bool) {
            channel?.deliver(data, message: message, isComplete: isComplete)
        }

        /// Delivers the next `length` bytes of the input as the message's. False when they haven't all come yet:
        /// the rest goes to the app as it arrives, before `handleInput` is called again.
        public final func deliverInputNoCopy(length: Int, message: NWProtocolFramer.Message, isComplete: Bool) -> Bool {
            channel?.deliverNoCopy(length: length, message: message, isComplete: isComplete) ?? false
        }

        /// Passes the input to the app as it comes, without calling `handleInput` again.
        public final func passThroughInput() { channel?.passThroughInput() }

        /// Looks at the message being sent, like `parseInput(minimumIncompleteLength:maximumLength:parse:)`.
        public final func parseOutput(minimumIncompleteLength: Int, maximumLength: Int,
                                      parse: (_ buffer: UnsafeMutableRawBufferPointer?, _ isComplete: Bool) -> Int) -> Bool {
            channel?.parseOutput(minimum: minimumIncompleteLength, maximum: maximumLength, parse: parse) ?? false
        }

        /// Writes bytes to the protocol below.
        public final func writeOutput(data: Data) { channel?.writeOutput(data) }

        public final func writeOutput<Output>(data: Output) where Output: DataProtocol { writeOutput(data: Data(data)) }

        /// Writes the next `length` bytes of the message being sent; throws when it has fewer left.
        public final func writeOutputNoCopy(length: Int) throws {
            guard let channel else { throw NWError.posix(.ENOTCONN) }
            if let error = channel.writeOutputNoCopy(length: length) { throw error }
        }

        /// Sends what the app sends as it is, without calling `handleOutput` again.
        public final func passThroughOutput() { channel?.passThroughOutput() }

        /// Calls `wakeup` on the framer's queue after the time; `.forever` cancels it.
        public final func scheduleWakeup(wakeupTime: NWProtocolFramer.Instance.WakeupTime) { channel?.scheduleWakeup(wakeupTime) }

        /// Runs `execute` on the framer's queue.
        public final func async(execute: @escaping () -> Void) {
            let block = UncheckedBlock(execute)
            queue.async { block.run() }
        }

        public final var remote: NWEndpoint? { channel?.remoteEndpoint }
        public final var local: NWEndpoint? { channel?.localEndpoint }
        public final var parameters: NWParameters? { connectionParameters }
        public final var options: NWProtocolFramer.Options { framerOptions }

        /// Adds a protocol over this framer. AndroidKit runs only the stack the parameters set up: this throws
        /// `EOPNOTSUPP`.
        public final func prependApplicationProtocol(options: NWProtocolOptions) throws { throw NWError.posix(.EOPNOTSUPP) }

        /// See `prependApplicationProtocol(options:)`.
        public final func prependApplicationProtocolIgnoringReady(options: NWProtocolOptions) throws { throw NWError.posix(.EOPNOTSUPP) }

        /// The framer's object for the C API.
        var object: nw_framer_t { NWCObject(self) }
    }
}

/// A framer's code: one instance of it per connection. Every call comes on the framer's queue.
public protocol NWProtocolFramerImplementation: AnyObject {
    static var label: String { get }
    init(framer: NWProtocolFramer.Instance)
    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult
    /// Reads what came in; returns how many bytes it needs before it's called again (0 for any).
    func handleInput(framer: NWProtocolFramer.Instance) -> Int
    func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message, messageLength: Int, isComplete: Bool)
    func wakeup(framer: NWProtocolFramer.Instance)
    /// The connection is closing: true to close at once, false to call `markFailed(error: nil)` once done.
    func stop(framer: NWProtocolFramer.Instance) -> Bool
    func cleanup(framer: NWProtocolFramer.Instance)
}

/// A closure that's run on another queue though it isn't `Sendable`, as the framer API's are.
struct UncheckedBlock: @unchecked Sendable {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}

extension NWParameters {
    /// The framers of the stack, the one nearest the transport first.
    var framerOptions: [NWProtocolFramer.Options] {
        defaultProtocolStack.applicationProtocols.compactMap { $0 as? NWProtocolFramer.Options }.reversed()
    }
}

/// A connection's messages through a framer, over the channel below it.
final class FramerChannel: Channel, @unchecked Sendable {
    let base: any Channel
    let isDatagram = true
    let instance: NWProtocolFramer.Instance

    // Touched only on the framer's queue.
    private var input = Data()
    private var inputEnded = false
    private var passingInput = false
    private var passingOutput = false
    private var noCopyLeft = 0
    private var noCopyMessage: NWProtocolFramer.Message?
    private var noCopyComplete = false
    private var progress = 0
    private var output: Data?
    private var outputOffset = 0
    private var pendingOutput: Data?
    private var wakeupGeneration = 0

    // Guarded by `condition`.
    private let condition = NSCondition()
    private var ready = false
    private var failure: NWError?
    private var closed = false
    private var stopped = false
    private var inbox: [(Data, NWProtocolFramer.Message)] = []
    private var assembling: (Data, NWProtocolFramer.Message)?
    private var ended = false

    init(base: any Channel, options: NWProtocolFramer.Options, parameters: NWParameters) {
        self.base = base
        instance = NWProtocolFramer.Instance(options: options, parameters: parameters)
        instance.channel = self
    }

    /// Runs each framer of the parameters over `channel`, waiting until all are ready. Blocking.
    static func wrap(_ channel: any Channel, parameters: NWParameters) -> Result<any Channel, NWError> {
        var current = channel
        for options in parameters.framerOptions {
            let framer = FramerChannel(base: current, options: options, parameters: parameters)
            if let error = framer.start() {
                framer.close()
                return .failure(error)
            }
            current = framer
        }
        return .success(current)
    }

    /// Starts the framer and its reader; returns once it's ready or failed.
    func start() -> NWError? {
        let result = instance.queue.sync { instance.definition.start(instance) }
        if result == .ready { markReady() }
        Thread.detachNewThread { [self] in readLoop() }
        return condition.withLock {
            while !ready, failure == nil, !closed { condition.wait() }
            if let failure { return failure }
            return closed ? .cancelled : nil
        }
    }

    func markReady() {
        condition.withLock {
            ready = true
            condition.broadcast()
        }
    }

    func markFailed(_ error: NWError) {
        let first = condition.withLock { () -> Bool in
            defer { stopped = true; condition.broadcast() }
            if failure == nil { failure = error }
            return !stopped
        }
        if first { base.close() }
    }

    private func readLoop() {
        while true {
            let read = base.readWithMetadata(maximum: 65_536).0
            let more = instance.queue.sync { () -> Bool in
                switch read {
                case .data(let data):
                    input.append(data)
                case .end:
                    inputEnded = true
                case .failed(let error):
                    condition.withLock {
                        if failure == nil, !closed { failure = error }
                        ended = true
                        condition.broadcast()
                    }
                    return false
                }
                handleInput()
                if inputEnded {
                    condition.withLock {
                        ended = true
                        condition.broadcast()
                    }
                    return false
                }
                return true
            }
            if !more { break }
        }
    }

    /// Gives the input to the framer while it makes progress. On the framer's queue.
    private func handleInput() {
        while true {
            if feedNoCopy() { return }
            if passingInput {
                if !input.isEmpty {
                    let message = NWProtocolFramer.Message(definition: instance.definition)
                    deliver(input, message: message, isComplete: true)
                    input.removeAll()
                }
                return
            }
            guard let handler = instance.handlers.input, !input.isEmpty || inputEnded else { return }
            let before = progress
            let wanted = handler(instance)
            if passingInput { continue }
            if progress == before || input.isEmpty || input.count < max(wanted, 1) { return }
        }
    }

    /// Gives the rest of a `deliverInputNoCopy` message what has come; true while it still waits for more.
    private func feedNoCopy() -> Bool {
        guard noCopyLeft > 0, let message = noCopyMessage else { return false }
        let count = min(noCopyLeft, input.count)
        if count > 0 {
            noCopyLeft -= count
            let part = input.prefix(count)
            input.removeFirst(count)
            deliver(Data(part), message: message, isComplete: noCopyLeft == 0 && noCopyComplete)
        }
        if noCopyLeft == 0 { noCopyMessage = nil }
        return noCopyLeft > 0
    }

    func parseInput(minimum: Int, maximum: Int, parse: (UnsafeMutableRawBufferPointer?, Bool) -> Int) -> Bool {
        guard input.count >= max(minimum, 0), !(input.isEmpty && minimum > 0) else {
            _ = parse(nil, inputEnded)
            return false
        }
        let count = min(input.count, max(maximum, 0))
        var window = [UInt8](input.prefix(count))
        let complete = inputEnded && count == input.count
        let consumed = window.withUnsafeMutableBytes { parse($0, complete) }
        let taken = min(max(consumed, 0), count)
        if taken > 0 {
            input.removeFirst(taken)
            progress += 1
        }
        return true
    }

    func deliver(_ data: Data, message: NWProtocolFramer.Message, isComplete: Bool) {
        progress += 1
        condition.withLock {
            if var partial = assembling {
                partial.0.append(data)
                assembling = isComplete ? nil : partial
                if isComplete { inbox.append((partial.0, message)) }
            } else if isComplete {
                inbox.append((data, message))
            } else {
                assembling = (data, message)
            }
            condition.broadcast()
        }
    }

    func deliverNoCopy(length: Int, message: NWProtocolFramer.Message, isComplete: Bool) -> Bool {
        let count = min(max(length, 0), input.count)
        let part = Data(input.prefix(count))
        input.removeFirst(count)
        if count == length {
            deliver(part, message: message, isComplete: isComplete)
            return true
        }
        if count > 0 { deliver(part, message: message, isComplete: false) } else { progress += 1 }
        noCopyLeft = length - count
        noCopyMessage = message
        noCopyComplete = isComplete
        return false
    }

    func passThroughInput() {
        passingInput = true
        progress += 1
    }

    func parseOutput(minimum: Int, maximum: Int, parse: (UnsafeMutableRawBufferPointer?, Bool) -> Int) -> Bool {
        guard let output else {
            _ = parse(nil, true)
            return false
        }
        let left = output.count - outputOffset
        guard left >= max(minimum, 0) else {
            _ = parse(nil, true)
            return false
        }
        let count = min(left, max(maximum, 0))
        var window = [UInt8](output[(output.startIndex + outputOffset)..<(output.startIndex + outputOffset + count)])
        let consumed = window.withUnsafeMutableBytes { parse($0, count == left) }
        outputOffset += min(max(consumed, 0), count)
        return true
    }

    func writeOutput(_ data: Data) {
        if pendingOutput != nil {
            pendingOutput!.append(data)
        } else if let error = base.write(data) {
            markFailed(error)
        }
    }

    func writeOutputNoCopy(length: Int) -> NWError? {
        guard let output, length >= 0, outputOffset + length <= output.count else { return .posix(.EINVAL) }
        let start = output.startIndex + outputOffset
        writeOutput(Data(output[start..<(start + length)]))
        outputOffset += length
        return nil
    }

    func passThroughOutput() { passingOutput = true }

    func scheduleWakeup(_ time: NWProtocolFramer.Instance.WakeupTime) {
        instance.onQueue {
            wakeupGeneration += 1
            guard case .milliseconds(let milliseconds) = time else { return }
            let generation = wakeupGeneration
            instance.queue.asyncAfter(deadline: .now() + .milliseconds(Int(clamping: milliseconds))) { [weak self] in
                guard let self, self.wakeupGeneration == generation, !self.isStopped else { return }
                self.instance.handlers.wakeup?(self.instance)
            }
        }
    }

    private var isStopped: Bool { condition.withLock { stopped || closed } }

    // MARK: Channel

    var descriptor: Int32? { base.descriptor }
    var localEndpoint: NWEndpoint? { base.localEndpoint }
    var remoteEndpoint: NWEndpoint? { base.remoteEndpoint }

    func readMessage() -> (ChannelRead, [NWProtocolMetadata]) {
        condition.withLock {
            while inbox.isEmpty, failure == nil, !closed, !ended { condition.wait() }
            if !inbox.isEmpty {
                let (data, message) = inbox.removeFirst()
                return (.data(data), [message])
            }
            if closed { return (.failed(.cancelled), []) }
            if let failure { return (.failed(failure), []) }
            return (.end, [])
        }
    }

    func read(maximum: Int) -> ChannelRead { readMessage().0 }

    func write(_ data: Data) -> NWError? { writeMessage(data, metadata: []) }

    func writeMessage(_ data: Data, metadata: [NWProtocolMetadata]) -> NWError? {
        let message = metadata.lazy.compactMap { $0 as? NWProtocolFramer.Message }.first { $0.definition == instance.definition }
            ?? NWProtocolFramer.Message(definition: instance.definition)
        // The framer turns the message into bytes on its queue; they're written after, so a write that waits for
        // the peer doesn't hold up the framer's input.
        let framed = instance.queue.sync { () -> Result<Data, NWError> in
            if let failure = condition.withLock({ failure }) { return .failure(failure) }
            if passingOutput || instance.handlers.output == nil { return .success(data) }
            output = data
            outputOffset = 0
            pendingOutput = Data()
            instance.handlers.output?(instance, message, data.count, true)
            let bytes = pendingOutput ?? Data()
            pendingOutput = nil
            output = nil
            return .success(bytes)
        }
        switch framed {
        case .failure(let error): return error
        case .success(let bytes): return bytes.isEmpty ? nil : base.write(bytes)
        }
    }

    func shutdownWrite() { base.shutdownWrite() }

    func close() {
        let first = condition.withLock { () -> Bool in
            defer { closed = true; condition.broadcast() }
            return !closed
        }
        guard first else { return }
        instance.queue.async { [self] in
            let alreadyStopped = condition.withLock { stopped }
            if !alreadyStopped, let stop = instance.handlers.stop, !stop(instance) {
                // It finishes on its own and calls markFailed(error: nil); give it a moment.
                instance.queue.asyncAfter(deadline: .now() + 1) { [self] in finish() }
                return
            }
            finish()
        }
    }

    private func finish() {
        condition.withLock { stopped = true }
        instance.handlers.cleanup?(instance)
        instance.handlers = .init()
        base.close()
    }
}

extension FramerChannel {
    /// The channel under the framers and other message protocols.
    static func transport(of channel: any Channel) -> any Channel {
        if let framer = channel as? FramerChannel { return transport(of: framer.base) }
        if let socket = channel as? WebSocketChannel { return transport(of: socket.base) }
        return channel
    }
}
