import Dispatch
import Foundation
@testable import Network
import Testing
import UIKitPlatform

/// A connectivity service whose network the test sets.
final class FakeConnectivity: ConnectivityService, @unchecked Sendable {
    private let lock = NSLock()
    private var path: NetworkPathSnapshot?
    private var observers: [Int: @Sendable (NetworkPathSnapshot) -> Void] = [:]
    private var next = 1

    init(_ path: NetworkPathSnapshot?) { self.path = path }

    var observerCount: Int { lock.withLock { observers.count } }

    func currentPath() -> NetworkPathSnapshot? { lock.withLock { path } }

    func addObserver(_ handler: @escaping @Sendable (NetworkPathSnapshot) -> Void) -> Int {
        lock.withLock {
            defer { next += 1 }
            observers[next] = handler
            return next
        }
    }

    func removeObserver(_ token: Int) { _ = lock.withLock { observers.removeValue(forKey: token) } }

    func change(to snapshot: NetworkPathSnapshot) {
        let handlers = lock.withLock { () -> [@Sendable (NetworkPathSnapshot) -> Void] in
            path = snapshot
            return Array(observers.values)
        }
        for handler in handlers { handler(snapshot) }
    }
}

/// Collects what a monitor reports.
final class PathRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var paths: [NWPath] = []
    func append(_ path: NWPath) { lock.withLock { paths.append(path) } }
    var all: [NWPath] { lock.withLock { paths } }
}

private let wifi = NetworkPathSnapshot(isSatisfied: true, transports: [.wifi], interfaceName: "wlan0", hasIPv4: true, hasDNS: true)
private let cellular = NetworkPathSnapshot(isSatisfied: true, transports: [.cellular], interfaceName: "rmnet0",
                                           isExpensive: true, isConstrained: true, hasIPv4: true, hasIPv6: true, hasDNS: true)

@Suite struct NetworkTests {
    private func monitor(_ service: FakeConnectivity?, _ make: () -> NWPathMonitor = { NWPathMonitor() }) -> NWPathMonitor {
        let monitor = make()
        monitor.source = { service }
        return monitor
    }

    /// Waits until everything queued on `queue` so far has run.
    private func drain(_ queue: DispatchQueue) { queue.sync {} }

    @Test func reportsTheFirstPathAfterStartingThenChanges() {
        let service = FakeConnectivity(wifi)
        let monitor = monitor(service)
        let recorder = PathRecorder()
        let queue = DispatchQueue(label: "test.network.first")
        monitor.pathUpdateHandler = { recorder.append($0) }
        monitor.start(queue: queue)
        #expect(monitor.queue === queue)
        drain(queue)
        #expect(recorder.all.count == 1)
        #expect(recorder.all.first?.status == .satisfied)
        #expect(recorder.all.first?.usesInterfaceType(.wifi) == true)
        #expect(recorder.all.first?.isExpensive == false)

        service.change(to: cellular)
        drain(queue)
        #expect(recorder.all.count == 2)
        let path = recorder.all[1]
        #expect(path.usesInterfaceType(.cellular))
        #expect(!path.usesInterfaceType(.wifi))
        #expect(path.isExpensive && path.isConstrained && path.supportsIPv6)
        #expect(monitor.currentPath == path)
        #expect(path.availableInterfaces.first?.name == "rmnet0")
        monitor.cancel()
    }

    @Test func repeatsOfTheSamePathAreNotReported() {
        let service = FakeConnectivity(wifi)
        let monitor = monitor(service)
        let recorder = PathRecorder()
        let queue = DispatchQueue(label: "test.network.repeat")
        monitor.pathUpdateHandler = { recorder.append($0) }
        monitor.start(queue: queue)
        service.change(to: wifi)
        service.change(to: wifi)
        drain(queue)
        #expect(recorder.all.count == 1)
        monitor.cancel()
    }

    @Test func losingTheNetworkIsUnsatisfied() {
        let service = FakeConnectivity(wifi)
        let monitor = monitor(service)
        let recorder = PathRecorder()
        let queue = DispatchQueue(label: "test.network.lost")
        monitor.pathUpdateHandler = { recorder.append($0) }
        monitor.start(queue: queue)
        service.change(to: .none)
        drain(queue)
        #expect(recorder.all.last?.status == .unsatisfied)
        #expect(recorder.all.last?.availableInterfaces.isEmpty == true)
        #expect(recorder.all.last?.unsatisfiedReason == .notAvailable)
        monitor.cancel()
    }

    @Test func cancelStopsReportsAndCallsTheCancelHandler() {
        let service = FakeConnectivity(wifi)
        let monitor = monitor(service)
        let recorder = PathRecorder()
        let cancelled = PathRecorder()
        let queue = DispatchQueue(label: "test.network.cancel")
        monitor.pathUpdateHandler = { recorder.append($0) }
        monitor.cancelHandler = { cancelled.append(NWPath(status: .unsatisfied)) }
        monitor.start(queue: queue)
        drain(queue)
        #expect(service.observerCount == 1)
        monitor.cancel()
        #expect(service.observerCount == 0)
        service.change(to: cellular)
        drain(queue)
        #expect(recorder.all.count == 1)
        #expect(cancelled.all.count == 1)
        // Starting again does nothing.
        monitor.start(queue: queue)
        drain(queue)
        #expect(recorder.all.count == 1)
    }

    @Test func requiredAndProhibitedInterfaceTypes() {
        let service = FakeConnectivity(cellular)
        let wifiOnly = monitor(service) { NWPathMonitor(requiredInterfaceType: .wifi) }
        #expect(wifiOnly.currentPath.status == .unsatisfied)
        let noCellular = monitor(service) { NWPathMonitor(prohibitedInterfaceTypes: [.cellular]) }
        #expect(noCellular.currentPath.status == .unsatisfied)
        let any = monitor(service)
        #expect(any.currentPath.status == .satisfied)
        service.change(to: wifi)
        #expect(wifiOnly.currentPath.status == .satisfied)
    }

    @Test func pathsFromAndroidFlags() {
        let flags: NetworkPathSnapshot.AndroidFlags = [.satisfied, .wifi, .other, .ipv4, .dns]
        let snapshot = NetworkPathSnapshot(androidFlags: flags, interfaceName: "tun0")
        #expect(snapshot.transports == [.wifi, .other])
        #expect(snapshot.isSatisfied && !snapshot.isExpensive && !snapshot.isConstrained)
        let path = NWPath(snapshot, required: nil, prohibited: [])
        #expect(path.usesInterfaceType(.wifi) && path.usesInterfaceType(.other))
        #expect(path.supportsIPv4 && !path.supportsIPv6 && path.supportsDNS)

        let saver = NetworkPathSnapshot(androidFlags: [.constrained], interfaceName: nil)
        #expect(!saver.isSatisfied && saver.isConstrained && saver.transports.isEmpty)
    }

    @Test func aVPNsTunnelIsItsOwnInterface() {
        let snapshot = NetworkPathSnapshot(androidFlags: [.satisfied, .wifi, .other, .ipv4, .dns], interfaceName: "tun0")
        let path = NWPath(snapshot, required: nil, prohibited: [], interfaceNamed: { $0 == .wifi ? "wlan0" : nil })
        #expect(path.availableInterfaces.map(\.type) == [.wifi, .other])
        #expect(path.availableInterfaces.map(\.name) == ["wlan0", "tun0"])

        let plain = NWPath(wifi, required: nil, prohibited: [], interfaceNamed: { _ in "wlan1" })
        #expect(plain.availableInterfaces.map(\.name) == ["wlan0"])
    }

    @Test func interfaceNamesMapToTypes() {
        #expect(InterfaceScan.transport(forInterfaceNamed: "wlan0") == .wifi)
        #expect(InterfaceScan.transport(forInterfaceNamed: "rmnet_data0") == .cellular)
        #expect(InterfaceScan.transport(forInterfaceNamed: "eth0") == .wiredEthernet)
        #expect(InterfaceScan.transport(forInterfaceNamed: "lo") == .loopback)
        #expect(InterfaceScan.transport(forInterfaceNamed: "tun0") == .other)
    }

    @Test func withoutAServiceTheInterfacesDecide() {
        let monitor = monitor(nil)
        let path = monitor.currentPath
        // Whatever the machine has, a satisfied path never goes over loopback alone.
        if path.status == .satisfied {
            #expect(!path.availableInterfaces.isEmpty)
            #expect(!path.availableInterfaces.allSatisfy { $0.type == .loopback })
        }
    }

    @Test func pathsAsAnAsyncSequence() async {
        let service = FakeConnectivity(wifi)
        let monitor = monitor(service)
        var iterator = monitor.makeAsyncIterator()
        let first = await iterator.next()
        #expect(first?.usesInterfaceType(.wifi) == true)
        service.change(to: cellular)
        let second = await iterator.next()
        #expect(second?.usesInterfaceType(.cellular) == true)
    }

    @Test func iteratingAStartedMonitorLeavesItAlone() async {
        let service = FakeConnectivity(wifi)
        let monitor = monitor(service, { NWPathMonitor(requiredInterfaceType: .cellular) })
        let recorder = PathRecorder()
        let queue = DispatchQueue(label: "test")
        monitor.pathUpdateHandler = { recorder.append($0) }
        monitor.start(queue: queue)
        drain(queue)

        var iterator: NWPathMonitor.Iterator? = monitor.makeAsyncIterator()
        var other = monitor.makeAsyncIterator()
        // Each iteration gets the current path first, with the monitor's interface type.
        #expect(await iterator?.next()?.status == .unsatisfied)
        #expect(await other.next()?.status == .unsatisfied)
        service.change(to: cellular)
        #expect(await iterator?.next()?.status == .satisfied)
        #expect(await other.next()?.status == .satisfied)

        // Ending one iteration stops neither the other nor the monitor, which kept its handler.
        iterator = nil
        service.change(to: wifi)
        #expect(await other.next()?.status == .unsatisfied)
        drain(queue)
        #expect(recorder.all.map(\.status) == [.unsatisfied, .satisfied, .unsatisfied])
        #expect(monitor.queue === queue)
    }
}
