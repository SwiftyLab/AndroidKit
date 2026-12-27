[AndroidKit](../../README.md) / [Other frameworks](README.md)

# Combine

`UIKit` re-exports this module, and the toolchain's `Observation`, because iOS's Foundation makes `ObservableObject`,
`@Published` and `@Observable` visible to files that import only UIKit. Files that import only Foundation still need
`import Combine` or `import Observation` here: Android's Foundation can't re-export them.

<details>
<summary>More about Combine</summary>

A Swift implementation of Combine for Android and Linux: publishers, subscribers and `Subscribers.Demand`,
`AnyCancellable`, subjects, `ObservableObject` and `@Published`, `Just`, `Future`, `Deferred`, `Empty`, `Fail`,
`Record` and the sequence, `Optional` and `Result` publishers, the operators (transforming, filtering, reducing,
error handling, debugging, encoding and decoding, combining, sharing and timing), the `Scheduler` protocol with
`ImmediateScheduler` and the `DispatchQueue`, `RunLoop` and `OperationQueue` schedulers, `Timer.publish`,
`NotificationCenter.publisher(for:object:)`, `URLSession.dataTaskPublisher(for:)` and `values` for
`for await`, `buffer(size:prefetch:whenFull:)`, `collect(_:options:)` by time or by time and count, `Future`'s
`async` `value` and `Cancellable.store(in:)`. The publishers and values compare with `==` and hash as on iOS, and
`AnyPublisher`, `AnySubscriber`, `Sink` and `Assign` describe themselves to debuggers and playgrounds. As on iOS,
`Just`, `Optional.Publisher`, `Result.Publisher` and `Publishers.Sequence` have their own versions of the operators,
which work on the values at once and return the simpler publisher (`Just(1).map { $0 + 1 }` is a `Just<Int>`,
`[1, 2].publisher.filter { $0 > 1 }` a `Publishers.Sequence<[Int], Never>`); `Map.map`, `Filter.filter`,
`CompactMap.compactMap` and their throwing kinds fold into one operator; a merge merged with more publishers is one
wider merge; and `merge(with:)` of a publisher of the same type is a `MergeMany`. It's pure
Swift on Foundation and Dispatch: nothing in it needs Android. It has no Objective-C runtime, so there are no KVO
publishers (`publisher(for: \.keyPath)`). No Combine API is unavailable on Android.

The default `objectWillChange` is kept in a table keyed by the object's identity, as Android has no associated
objects; a weak reference tells a live object's entry from a dead one's. The first time it's read, reflection hands
it to the object's `@Published` properties, its superclasses' included. A class that declares its own
`objectWillChange` (of any type) isn't sent anything by `@Published`, as on iOS.

On Android the main thread runs Android's looper, not a `RunLoop`. So `RunLoop.main`'s scheduler methods and
`Timer.publish(..., on: .main, ...)` use the main dispatch queue (the timer a `DispatchSourceTimer`), whatever the
mode. Other run loops use Foundation timers, which fire only while their thread runs its run loop.

</details>

<details>
<summary>Limits (23 items)</summary>

- **`objectWillChange` without `@Published`.** A class with no `@Published` properties gets the same publisher each
  time it reads `objectWillChange`, so sending it by hand works.
- **`@Published`** sends `objectWillChange` first, then the new value to `$property` subscribers, then stores it: a
  subscriber reads the old value from the property, and `didSet` runs afterwards. Setting an equal value publishes
  again.
- **Demand.** `$property` and `CurrentValueSubject` send the current value once a subscriber has demand; one that
  ran out of demand gets the latest value when it asks again, not every value it missed. `PassthroughSubject` drops
  values for subscribers without demand. Requesting `.none` does nothing rather than trapping, and demand
  arithmetic saturates (past `Int.max` is `.unlimited`, below zero `.none`).
- **Completion.** A completed subject sends new subscribers `Subscriptions.empty` and the completion; values sent
  after it, including setting `CurrentValueSubject.value`, are ignored. `Publishers.Sequence` and `Record` finish
  right after the last element without waiting for demand, and an empty sequence finishes on subscription.
  `prefix(0)` and an empty `output(in:)` range finish, cancelling upstream, as soon as the subscriber attaches.
- **Threads.** Deliveries to a subscriber are serialized with a recursive lock: re-entrant `send`, `request` and
  `cancel` on one thread work, and, as on iOS, a subscriber that blocks in `receive` waiting on another thread that
  sends to it deadlocks. `AnyCancellable` and the subjects aren't `Sendable` (the module builds in Swift 5 mode).
- **`Future`** runs its closure in `init`. A failure is sent without waiting for demand, a value waits for it. The
  promise keeps the `Future` alive.
- **Reducing operators** (`reduce`, `collect()`, `count`, `contains`, `allSatisfy`, `min`, `max`, `first`, `last`)
  ask upstream for unlimited values once the subscriber has its subscription. The result waits for the subscriber's
  first request; a failure is sent at once.
- **Debugging.** `breakpoint` and `breakpointOnError` run their closures but never stop the process (iOS stops in the
  debugger when one returns true), since a trap would kill an app with no debugger attached; put a debugger
  breakpoint in the closure instead. `print(_:to:)` without a stream writes to standard output, which logcat doesn't
  show: pass a `TextOutputStream` that writes to the log. Its lines follow Apple's format (`tag: receive value:
  (5)`), unchecked against a device. `assertNoFailure`'s message is worded differently.
- **`retry`** starts each attempt from inside the failing one, so with a publisher that fails synchronously the stack
  grows by a level per attempt. Keep the number of attempts modest for those.
- **`TopLevelEncoder` and `TopLevelDecoder`** are this module's own protocols; `JSONEncoder`, `JSONDecoder`,
  `PropertyListEncoder` and `PropertyListDecoder` adopt them.
- **Schedulers.** `DispatchQueue`'s one-shot `schedule(after:tolerance:options:)` ignores tolerance; the repeating
  form uses it as a `DispatchSourceTimer`'s leeway, and runs once for a zero or negative interval. Deadlines at or
  past `Int64.max` nanoseconds never fire. `OperationQueue`'s delayed actions wait on a dispatch timer and then add
  an operation, ignoring tolerance for one-shot ones. The `RunLoop` and `OperationQueue` schedulers ignore their
  (empty) options. `ImmediateScheduler`'s clock never moves: every stride is zero.
- **`DispatchQueue.SchedulerTimeType.Stride`** literals are seconds, and `Stride * Stride` multiplies nanosecond
  counts. To scale a duration, multiply by an `Int` value: a bare literal is a stride in seconds, so
  `.milliseconds(250) * 4` multiplies by 4 seconds.
- **Timing operators.** `debounce` drops a value still waiting when upstream completes, and delivers the completion
  through the scheduler; `throttle` sends a waiting value and then the completion. Cancelling `delay` or
  `receive(on:)` after upstream completed but before the completion is delivered drops it. `timeout`'s clock starts
  at subscription and restarts at the first downstream request and at each value.
- **Combining operators.** `merge`, `combineLatest` and `zip` pass each piece of downstream demand to every upstream.
  `merge` buffers extra values until there's demand; a failure is sent at once and the buffer dropped.
  `combineLatest` keeps only the latest combination while there's no demand, and finishes when every upstream has,
  or when one finishes without sending a value. `zip` finishes when an upstream has finished and its queued values
  are used. `flatMap` asks each inner publisher for one value at a time, buffering at most one each, and asks
  upstream for `maxPublishers` at the start and one more as each inner publisher finishes. `switchToLatest` asks
  upstream for unlimited values, gives each new inner publisher the demand still outstanding, and ignores values from
  a replaced one.
- **`drop(untilOutputFrom:)` and `prefix(untilOutputFrom:)`** subscribe to the trigger before handing the subscriber
  its subscription, so a trigger that sends at once lets every value through `drop` and finishes `prefix` before
  any value. When the trigger finishes without a value, `drop` drops until upstream completes; `prefix` ignores the
  trigger's completion either way. These cases aren't checked against iOS.
- **Sharing.** `share()` asks upstream for unlimited values through a `PassthroughSubject`, so a subscriber without
  demand at that moment misses the value. When the last subscriber cancels, the upstream subscription is cancelled,
  and the next subscriber subscribes again; once upstream has completed, later subscribers get only the completion.
  `Multicast.connect()` while connected returns the existing connection, and after it's cancelled subscribes again
  with the same subject.
- **`values`** asks for one value per `next()`. Cancelling the waiting task cancels the subscription and `next()`
  returns nil (the throwing form doesn't throw `CancellationError`). A failure is thrown once, then `next()` returns
  nil. Calling `next()` while a call is waiting is a precondition failure, and dropping the iterator cancels.
- **Lifetimes, as on iOS.** A subject's subscription keeps the subject alive until it's cancelled or completes, and a
  `Timer.publish` connection keeps its publisher, and the timer, running until it's cancelled.
- **`buffer`.** `.keepFull` asks upstream for `size` values at once and one more as each buffered value goes
  downstream; `.byRequest` asks for unlimited values and keeps at most `size`. A full buffer drops the new value
  (`.dropNewest`), the oldest (`.dropOldest`), or cancels upstream and fails with the closure's error once the
  values already buffered are delivered (`.customError`). An upstream failure drops what's buffered.
- **`collect` by time** asks upstream for unlimited values (`byTime`) or for `count` values per array downstream
  wants (`byTimeOrCount`), and sends an interval's values on the scheduler's repeating timer. An interval without
  values sends nothing; one that ends while downstream has no demand keeps its values for the next. Finishing sends
  what's left, a failure drops it.
- **`Future.value`** subscribes once per read and waits for the promise; the throwing form throws the failure.
- **`ImmediateScheduler.SchedulerTimeType.Stride`** encodes as a single integer.
- **Foundation publishers.** `NotificationCenter.Publisher` delivers on the posting thread and drops notifications
  posted while the subscriber has no demand. `URLSession.DataTaskPublisher` turns an `NSError` in the URL error
  domain into a `URLError` with the same code, any other error into `URLError(.unknown)` and a missing response into
  `URLError(.badServerResponse)`.

</details>
