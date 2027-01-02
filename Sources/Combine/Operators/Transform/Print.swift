// print(_:to:): log every event of a stream, one line each, to standard output or a text stream.

extension Publishers {
    /// A publisher that writes one line per event (subscription, request, value, completion, cancel) and passes
    /// each event on unchanged.
    ///
    /// Lines look like `prefix: receive value: (42)`; without a prefix they start at the event. Demand a subscriber
    /// returns from a value is logged with `(synchronous)` after it. Lines go to `stream` if given, otherwise to
    /// standard output (on Android, standard output isn't shown in logcat; pass a stream that forwards to the log
    /// to see them there).
    public struct Print<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure

        public let upstream: Upstream
        public let prefix: String
        public let stream: TextOutputStream?

        public init(upstream: Upstream, prefix: String, to stream: TextOutputStream? = nil) {
            self.upstream = upstream
            self.prefix = prefix
            self.stream = stream
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            let log = PrintLog(prefix: prefix, stream: stream)
            upstream.subscribe(
                EventTap(
                    downstream: subscriber,
                    name: "Print",
                    hooks: EventTap.Hooks(
                        subscription: { log.write("receive subscription: (\($0))") },
                        output: { log.write("receive value: (\($0))") },
                        completion: { completion in
                            switch completion {
                            case .finished: log.write("receive finished")
                            case .failure(let error): log.write("receive error: (\(error))")
                            }
                        },
                        cancel: { log.write("receive cancel") },
                        request: { demand, synchronous in
                            let amount = demand.max.map { "max: (\($0))" } ?? "unlimited"
                            log.write("request \(amount)" + (synchronous ? " (synchronous)" : ""))
                        }
                    )
                )
            )
        }
    }
}

/// The output of one `Print` subscription. Each subscription writes to its own copy of the stream, one line at a
/// time.
private final class PrintLog {
    private let prefix: String
    private var stream: TextOutputStream?
    // Recursive, as writing is the only thing done under it and a stream that logs again from inside `write`
    // shouldn't deadlock.
    private let lock = CombineRecursiveLock()

    init(prefix: String, stream: TextOutputStream?) {
        self.prefix = prefix.isEmpty ? "" : "\(prefix): "
        self.stream = stream
    }

    func write(_ event: String) {
        let line = prefix + event
        lock.withLock {
            if stream != nil {
                stream!.write(line + "\n")
            } else {
                Swift.print(line)
            }
        }
    }
}

extension Publisher {
    /// Logs every event of the stream, one line each, starting with `prefix`, to `stream` or standard output.
    public func print(_ prefix: String = "", to stream: TextOutputStream? = nil) -> Publishers.Print<Self> {
        Publishers.Print(upstream: self, prefix: prefix, to: stream)
    }
}
