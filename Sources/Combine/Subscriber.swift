// The Subscriber protocol, the Subscribers namespace and Subscribers.Completion.

/// A type that receives values, and then a completion, from a publisher.
///
/// A subscriber gets exactly one subscription first. It asks for values through it (`request(_:)`) or by returning
/// more demand from `receive(_:)`, and gets no more values than it asked for in total.
public protocol Subscriber<Input, Failure>: CustomCombineIdentifierConvertible {
    associatedtype Input
    associatedtype Failure: Error

    /// Called once, when the publisher accepts the subscriber. Keep the subscription to request values or cancel.
    func receive(subscription: Subscription)

    /// Called for each value. Return how many more values to add to the outstanding demand (`.none` for none).
    func receive(_ input: Input) -> Subscribers.Demand

    /// Called at most once, when the publisher finishes or fails. Nothing follows it.
    func receive(completion: Subscribers.Completion<Failure>)
}

extension Subscriber where Input == Void {
    /// Sends the subscriber an empty value.
    public func receive() -> Subscribers.Demand { receive(()) }
}

/// The namespace of subscriber types and of demand and completion.
public enum Subscribers {}

extension Subscribers {
    /// How a publisher stopped: normally, or with an error.
    public enum Completion<Failure: Error> {
        case finished
        case failure(Failure)
    }
}

extension Subscribers.Completion: Equatable where Failure: Equatable {
    public static func == (a: Subscribers.Completion<Failure>, b: Subscribers.Completion<Failure>) -> Bool {
        switch (a, b) {
        case (.finished, .finished): return true
        case let (.failure(x), .failure(y)): return x == y
        default: return false
        }
    }
}
extension Subscribers.Completion: Hashable where Failure: Hashable {
    public func hash(into hasher: inout Hasher) {
        switch self {
        case .finished:
            hasher.combine(0)
        case .failure(let error):
            hasher.combine(1)
            hasher.combine(error)
        }
    }
}
extension Subscribers.Completion: Sendable where Failure: Sendable {}

extension Subscribers.Completion: Codable where Failure: Codable {
    private enum CodingKeys: String, CodingKey {
        case success
        case error
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if try container.decode(Bool.self, forKey: .success) {
            self = .finished
        } else {
            self = .failure(try container.decode(Failure.self, forKey: .error))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .finished:
            try container.encode(true, forKey: .success)
        case .failure(let error):
            try container.encode(false, forKey: .success)
            try container.encode(error, forKey: .error)
        }
    }
}

extension Subscribers.Completion {
    /// The same completion with the failure type `Never` replaced, for operators that change the failure type of a
    /// publisher that can't fail. Internal helper.
    func eraseNeverFailure<NewFailure: Error>(to _: NewFailure.Type = NewFailure.self) -> Subscribers.Completion<NewFailure>
    where Failure == Never {
        .finished
    }

    /// The same completion with its error transformed. Internal helper.
    func mapError<NewFailure: Error>(_ transform: (Failure) -> NewFailure) -> Subscribers.Completion<NewFailure> {
        switch self {
        case .finished: return .finished
        case .failure(let error): return .failure(transform(error))
        }
    }
}
