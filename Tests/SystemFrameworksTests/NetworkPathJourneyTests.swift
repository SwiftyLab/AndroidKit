import Dispatch
import Foundation
@testable import Network
import Testing

@Suite struct NetworkPathJourneyTests {
    @Test func pathInterfacesCanBeUsedToRestrictParameters() throws {
        let wifi = NWInterface(type: .wifi, name: "studio", index: 8)
        let cellular = NWInterface(type: .cellular, name: "backup", index: 9)
        let path = NWPath(status: .satisfied, availableInterfaces: [wifi, cellular], isExpensive: true,
                          isConstrained: true, supportsIPv4: false, supportsIPv6: true, supportsDNS: true,
                          localEndpoint: .hostPort(host: "::1", port: 8100), remoteEndpoint: .hostPort(host: "::1", port: 8101))
        let object = NWCObject(path)
        #expect(nw_path_is_equal(object, NWCObject(path)))
        #expect(nw_path_get_status(object) == nw_path_status_satisfied)
        #expect(nw_path_is_expensive(object) && nw_path_is_constrained(object) && !nw_path_is_ultra_constrained(object))
        #expect(!nw_path_has_ipv4(object) && nw_path_has_ipv6(object) && nw_path_has_dns(object))
        #expect(nw_path_uses_interface_type(object, nw_interface_type_wifi))
        #expect(nw_path_get_link_quality(object) == nw_link_quality_unknown)
        let local = try #require(nw_path_copy_effective_local_endpoint(object))
        let remote = try #require(nw_path_copy_effective_remote_endpoint(object))
        #expect(nw_endpoint_get_port(local) == 8100 && nw_endpoint_get_port(remote) == 8101)
        var gateways = 0
        nw_path_enumerate_gateways(object) { _ in gateways += 1; return true }
        #expect(gateways == 0)
        let params = nw_parameters_create()
        nw_path_enumerate_interfaces(object) { interface in
            if nw_interface_get_type(interface) == nw_interface_type_wifi {
                nw_parameters_require_interface(params, interface)
            } else {
                nw_parameters_prohibit_interface(params, interface)
            }
            return true
        }
        let required = try #require(nw_parameters_copy_required_interface(params))
        #expect(String(cString: nw_interface_get_name(required)) == "studio" && nw_interface_get_index(required) == 8)
        var blocked: [UInt32] = []
        nw_parameters_iterate_prohibited_interfaces(params) { blocked.append(nw_interface_get_index($0)); return true }
        #expect(blocked == [9])
        nw_parameters_clear_prohibited_interfaces(params)
        nw_parameters_require_interface(params, nil)
        #expect(nw_parameters_copy_required_interface(params) == nil)
        nw_parameters_iterate_prohibited_interfaces(params) { _ in Issue.record("Interface remained blocked"); return false }
        let denied = NWCObject(NWPath(status: .unsatisfied, unsatisfiedReason: .wifiDenied))
        #expect(nw_path_get_unsatisfied_reason(denied) == nw_path_unsatisfied_reason_wifi_denied)
        #expect(!nw_path_is_equal(denied, object))
    }

    @Test func monitorsDeliverInitialStateAndCancelOnceOnTheAssignedQueue() {
        let queue = DispatchQueue(label: "test.network.monitor")
        let filtered = nw_path_monitor_create()
        nw_path_monitor_prohibit_interface_type(filtered, nw_interface_type_cellular)
        for monitor in [filtered, nw_path_monitor_create_with_type(nw_interface_type_wifi), nw_path_monitor_create()] {
            var events: [String] = []
            nw_path_monitor_set_queue(monitor, queue)
            nw_path_monitor_set_update_handler(monitor) { _ in events.append("initial") }
            nw_path_monitor_set_cancel_handler(monitor) { events.append("cancel") }
            nw_path_monitor_start(monitor)
            nw_path_monitor_start(monitor)
            queue.sync {}
            nw_path_monitor_cancel(monitor)
            nw_path_monitor_cancel(monitor)
            queue.sync { #expect(events == ["initial", "cancel"]) }
        }
    }

    @Test func resolverAndProxySettingsAreSharedWithTheSwiftConfiguration() throws {
        let url = nw_endpoint_create_url("https://resolver.example.org/dns-query")
        #expect(nw_endpoint_get_type(url) == nw_endpoint_type_url)
        #expect(String(cString: nw_endpoint_get_url(url)) == "https://resolver.example.org/dns-query")
        let port = nw_endpoint_copy_port_string(url)
        defer { free(port) }
        #expect(String(cString: port) == "443")
        var length = 100
        let signature = nw_endpoint_get_signature(url, &length)
        #expect(signature == nil && length == 0)
        let resolver = nw_resolver_config_create_https(url)
        let server = nw_endpoint_create_host("resolver.example.org", "853")
        let tls = nw_resolver_config_create_tls(server)
        let context = nw_privacy_context_create("Preview")
        let swift: NWParameters.PrivacyContext = nwUnwrap(context)
        for configuration in [tls, resolver] {
            nw_resolver_config_add_server_address(configuration, nw_endpoint_create_host("192.0.2.1", "853"))
            nw_privacy_context_require_encrypted_name_resolution(context, true, configuration)
            nw_privacy_context_flush_cache(context)
        }
        let endpoint = nw_endpoint_create_host("proxy.example.org", "443")
        let proxies = [nw_proxy_config_create_socksv5(endpoint), nw_proxy_config_create_http_connect(endpoint, nw_tls_create_options())]
        for raw in proxies {
            var config = ProxyConfiguration(_nw: raw)
            nw_proxy_config_set_failover_allowed(raw, false)
            #expect(!config.allowFailover)
            config.allowFailover = true
            #expect(nw_proxy_config_get_failover_allowed(config._nw))
            nw_proxy_config_add_match_domain(raw, "example.org")
            nw_proxy_config_add_excluded_domain(raw, "static.example.org")
            #expect(config.matchDomains == ["example.org"] && config.excludedDomains == ["static.example.org"])
            config.matchDomains = ["a.example.org", "b.example.org"]
            config.excludedDomains = ["c.example.org"]
            var matches: [String] = [], excluded: [String] = []
            nw_proxy_config_enumerate_match_domains(raw) { matches.append(String(cString: $0)) }
            nw_proxy_config_enumerate_excluded_domains(raw) { excluded.append(String(cString: $0)) }
            #expect(matches == config.matchDomains && excluded == config.excludedDomains)
            nw_proxy_config_clear_match_domains(raw)
            nw_proxy_config_clear_excluded_domains(raw)
            #expect(config.matchDomains.isEmpty && config.excludedDomains.isEmpty)
            nw_privacy_context_add_proxy(context, raw)
        }
        #expect(swift.proxyConfigurations.count == 2)
        nw_privacy_context_clear_proxies(context)
        #expect(swift.proxyConfigurations.isEmpty)
    }
}
