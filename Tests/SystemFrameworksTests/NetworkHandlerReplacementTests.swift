import Dispatch
import Foundation
@testable import Network
import Testing
import UIKitPlatform

extension NetworkConnectionTests {
    @Suite(.serialized) struct NetworkHandlerReplacementTests {
        @Test func acceptedConnectionForwardsPathEventsInOrder() {
            let raw = NWConnection(host: "127.0.0.1", port: 9150, using: .tcp)
            let events = Inbox<String>()
            let channel = NetworkConnection<TCP>(accepted: raw)
                .onViabilityUpdate { _, usable in events.put(usable ? "online" : "offline") }
                .onBetterPathUpdate { _, better in events.put(better ? "better" : "unchanged") }
            defer { channel.cancel() }
            raw.viabilityUpdateHandler?(true)
            raw.betterPathUpdateHandler?(true)
            raw.viabilityUpdateHandler?(false)
            #expect(events.wait { $0 == "offline" } != nil)
            #expect(events.all == ["online", "better", "offline"])
        }

        @Test func removingOneBridgeHandlerLeavesTheOtherInstalled() {
            let raw = NWConnection(host: "127.0.0.1", port: 9150, using: .tcp)
            let bridge = NWCConnection.object(raw)
            let events = Inbox<Bool>()
            nw_connection_set_viability_changed_handler(bridge) { events.put($0) }
            nw_connection_set_better_path_available_handler(bridge) { events.put($0) }
            raw.viabilityUpdateHandler?(true)
            nw_connection_set_viability_changed_handler(bridge, nil)
            raw.viabilityUpdateHandler?(true)
            raw.betterPathUpdateHandler?(false)
            nw_connection_set_better_path_available_handler(bridge, nil)
            raw.betterPathUpdateHandler?(true)
            #expect(events.all == [true, false])
        }

        @Test(.sharedState) func replacingMonitorCallbacksAfterStart() {
            let network = FakeConnectivity(NetworkPathSnapshot(isSatisfied: true, transports: [.wifi],
                                                                interfaceName: "wlan0", hasIPv4: true, hasDNS: true))
            let saved = NetworkServices.connectivityOverride
            NetworkServices.connectivityOverride = network
            defer { NetworkServices.connectivityOverride = saved }
            let first = Inbox<Bool>()
            let second = Inbox<Bool>()
            let cancelled = Inbox<Bool>()
            let monitor = nw_path_monitor_create()
            nw_path_monitor_set_queue(monitor, DispatchQueue(label: "monitor.replacement"))
            nw_path_monitor_set_update_handler(monitor) { first.put(nw_path_is_expensive($0)) }
            nw_path_monitor_start(monitor)
            #expect(first.wait() == false)
            nw_path_monitor_set_update_handler(monitor) { second.put(nw_path_is_expensive($0)) }
            nw_path_monitor_set_cancel_handler(monitor) { cancelled.put(true) }
            network.change(to: NetworkPathSnapshot(isSatisfied: true, transports: [.cellular],
                                                    interfaceName: "rmnet0", isExpensive: true, hasIPv4: true, hasDNS: true))
            #expect(second.wait() == true)
            nw_path_monitor_cancel(monitor)
            #expect(cancelled.wait() == true)
            #expect(first.all == [false])
        }

        @Test func advertisedServiceRoundTripsItsDomainAndRegistration() throws {
            let interface = NWInterface(type: .wifi, name: "wlan0", index: 3)
            let host = NWEndpoint.Host.name("desk", interface)
            #expect(host.interface == interface)
            let browse = nw_browse_descriptor_create_bonjour_service("_desk._tcp", "local.")
            let domain = try #require(nw_browse_descriptor_get_bonjour_service_domain(browse))
            #expect(String(cString: domain) == "local.")
            let offer = try #require(nw_advertise_descriptor_create_bonjour_service("Desk", "_desk._tcp", domain))
            let listener = try NWListener(using: .tcp, on: 9151)
            let bridge = NWCObject(NWCListener(listener))
            nw_listener_set_advertise_descriptor(bridge, offer)
            #expect(listener.service?.domain == "local.")
            let registered = Inbox<Bool>()
            nw_listener_set_advertised_endpoint_changed_handler(bridge) { endpoint, added in
                #expect(String(cString: nw_endpoint_get_bonjour_service_name(endpoint)) == "Desk")
                registered.put(added)
            }
            let endpoint = NWEndpoint.service(name: "Desk", type: "_desk._tcp", domain: "local.", interface: interface)
            listener.serviceRegistrationUpdateHandler?(.add(endpoint))
            listener.serviceRegistrationUpdateHandler?(.remove(endpoint))
            #expect(registered.all == [true, false])
            nw_listener_set_advertise_descriptor(bridge, nil)
            #expect(listener.service == nil)
        }

        @Test func framerReleasesReplacedAndRemainingValuesExactlyOnce() {
            let released = Inbox<Int>()
            func storeValues() {
                let message = NWProtocolFramer.Message(definition: LengthPrefixFramer.definition)
                for value in [10, 11] {
                    let pointer = UnsafeMutableRawPointer.allocate(byteCount: MemoryLayout<Int>.size,
                                                                   alignment: MemoryLayout<Int>.alignment)
                    pointer.storeBytes(of: value, as: Int.self)
                    message.setRaw("counter", pointer) {
                        released.put($0.load(as: Int.self))
                        $0.deallocate()
                    }
                }
                withExtendedLifetime(message) { #expect(released.all == [10]) }
            }
            storeValues()
            #expect(released.all == [10, 11])
        }
    }
}
