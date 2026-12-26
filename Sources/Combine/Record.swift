// Record: a publisher that replays a recorded list of values and a completion.

/// A publisher that sends each subscriber the same recorded values, as demand allows, and then the recorded
/// completion.
public struct Record<Output, Failure: Error>: Publisher {
    /// Recorded values and a completion. Record values with `receive(_:)` and finish with `receive(completion:)`.
    public struct Recording {
        public typealias Input = Output

        public private(set) var output: [Output]
        public private(set) var completion: Subscribers.Completion<Failure>
        private var isFinished: Bool

        /// An empty recording, open for values.
        public init() {
            output = []
            completion = .finished
            isFinished = false
        }

        /// A finished recording of `output` and then `completion`.
        public init(output: [Output], completion: Subscribers.Completion<Failure> = .finished) {
            self.output = output
            self.completion = completion
            isFinished = true
        }

        /// Records a value. The recording must not be finished yet.
        public mutating func receive(_ input: Output) {
            precondition(!isFinished, "Can't record a value after the completion")
            output.append(input)
        }

        /// Records the completion. The recording must not be finished yet.
        public mutating func receive(completion: Subscribers.Completion<Failure>) {
            precondition(!isFinished, "Can't record a second completion")
            self.completion = completion
            isFinished = true
        }
    }

    public let recording: Recording

    public init(recording: Recording) { self.recording = recording }

    /// Records with a closure. A recording the closure leaves open finishes normally.
    public init(record: (inout Recording) -> Void) {
        var recording = Recording()
        record(&recording)
        self.recording = Recording(output: recording.output, completion: recording.completion)
    }

    public init(output: [Output], completion: Subscribers.Completion<Failure>) {
        recording = Recording(output: output, completion: completion)
    }

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        SequenceSubscription.start(recording.output, then: recording.completion, downstream: subscriber)
    }
}

extension Record.Recording: Codable where Output: Codable, Failure: Codable {
    private enum CodingKeys: String, CodingKey {
        case output
        case completion
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            output: try container.decode([Output].self, forKey: .output),
            completion: try container.decode(Subscribers.Completion<Failure>.self, forKey: .completion)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(output, forKey: .output)
        try container.encode(completion, forKey: .completion)
    }

    /// The same as `encode(to:)`.
    public func encode(into encoder: any Encoder) throws {
        try encode(to: encoder)
    }
}

extension Record: Codable where Output: Codable, Failure: Codable {
    public init(from decoder: Decoder) throws {
        self.init(recording: try Recording(from: decoder))
    }

    public func encode(to encoder: Encoder) throws {
        try recording.encode(to: encoder)
    }
}
