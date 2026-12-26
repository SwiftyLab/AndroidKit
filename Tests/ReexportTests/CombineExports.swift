import Combine

// This file imports only Combine. iOS's Combine doesn't re-export Foundation, so only Combine's own names and the
// standard library's are used here.

/// A value through a publisher chain, built with `import Combine` alone.
func valuesThroughCombine() -> [String] {
    var received: [String] = []
    let subject = CurrentValueSubject<Int, Never>(1)
    let cancellable = subject.map { String($0 * 2) }.sink { received.append($0) }
    subject.send(2)
    cancellable.cancel()
    return [String(describing: type(of: subject))] + received
}
