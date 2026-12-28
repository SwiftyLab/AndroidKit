import Foundation
@testable import Network
import Testing

@Suite struct ProxySettingsJourneyTests {
    @Test func parameterCopiesShareProxyRulesButKeepTheirOwnBypassSetting() {
        let context = nw_privacy_context_create("Report preview")
        let primary = nw_proxy_config_create_socksv5(nw_endpoint_create_host("primary.example.org", "1080"))
        nw_proxy_config_add_match_domain(primary, ".Reports.Example.Org.")
        nw_proxy_config_add_excluded_domain(primary, "images.reports.example.org")
        let fallback = nw_proxy_config_create_http_connect(nw_endpoint_create_host("fallback.example.org", "8080"), nil)
        nw_proxy_config_add_match_domain(fallback, "example.org")
        nw_privacy_context_add_proxy(context, primary)
        nw_privacy_context_add_proxy(context, fallback)

        let original = nw_parameters_create_secure_tcp(_nw_parameters_configure_protocol_disable,
                                                       _nw_parameters_configure_protocol_default_configuration)
        nw_parameters_set_privacy_context(original, context)
        let duplicate = nw_parameters_copy(original)
        let first: NWParameters = nwUnwrap(original)
        let second: NWParameters = nwUnwrap(duplicate)
        #expect(first.privacyContext === second.privacyContext)
        let reports = ProxyConfiguration(_nw: primary)
        let general = ProxyConfiguration(_nw: fallback)
        #expect(Connector.proxy(for: "daily.reports.example.org", parameters: first) === reports.state)
        #expect(Connector.proxy(for: "images.reports.example.org", parameters: second) === general.state)
        #expect(Connector.proxy(for: "otherreports.example.org", parameters: first) === general.state)
        nw_parameters_set_prefer_no_proxy(duplicate, true)
        #expect(second.preferNoProxies && !nw_parameters_get_prefer_no_proxy(original))
        #expect(Connector.proxy(for: "reports.example.org", parameters: second) == nil)
        #expect(Connector.proxy(for: "reports.example.org", parameters: first) === reports.state)

        second.preferNoProxies = false
        first.privacyContext.proxyConfigurations = [general, reports]
        #expect(Connector.proxy(for: "reports.example.org", parameters: second) === general.state)
        nw_privacy_context_clear_proxies(context)
        #expect(first.privacyContext.proxyConfigurations.isEmpty && second.privacyContext.proxyConfigurations.isEmpty)
    }

    @Test func credentialReplacementThroughEitherAPIUpdatesTheSharedProxy() {
        let proxy = ProxyConfiguration(socksv5Proxy: .hostPort(host: "preview.example.org", port: 1080))
        let handle = proxy._nw
        let copy = ProxyConfiguration(_nw: handle)
        proxy.applyCredential(username: "preview-reader", password: "sample-value")
        let initial = copy.state.lock.withLock { copy.state.credential }
        #expect(initial?.user == "preview-reader" && initial?.password == "sample-value")
        nw_proxy_config_set_username_and_password(handle, "editor", "replacement")
        let updated = proxy.state.lock.withLock { proxy.state.credential }
        #expect(updated?.user == "editor" && updated?.password == "replacement")
        nw_proxy_config_set_username_and_password(handle, "guest", nil)
        let guest = proxy.state.lock.withLock { proxy.state.credential }
        #expect(guest?.user == "guest" && guest?.password == "")
    }
}
