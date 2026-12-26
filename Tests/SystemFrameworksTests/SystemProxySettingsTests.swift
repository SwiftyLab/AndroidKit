import Foundation
@testable import Network
import Testing

@Suite struct SystemProxySettingsTests {
    /// The settings as iOS code reads them: the proxy flags, and the interfaces under `__SCOPED__`.
    @Test func systemSettingsHaveTheProxyFlagsAndNoLoopback() throws {
        let settings = try #require(CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any])
        #expect(settings["HTTPEnable"] is Int)
        #expect(settings["HTTPSEnable"] is Int)
        let scoped = try #require(settings["__SCOPED__"] as? [String: Any])
        #expect(!scoped.keys.contains { $0.hasPrefix("lo") })
    }

    @Test func noProxyVariablesMeanNoProxy() throws {
        let settings = _proxySettings(environment: [:], interfaces: ["lo", "eth0", "tun1"])
        #expect(settings["HTTPEnable"] as? Int == 0)
        #expect(settings["HTTPSEnable"] as? Int == 0)
        #expect(settings["HTTPProxy"] == nil)
        let scoped = try #require(settings["__SCOPED__"] as? [String: Any])
        #expect(Set(scoped.keys) == ["eth0", "tun1"])
        let ethernet = try #require(scoped["eth0"] as? [String: Any])
        #expect(ethernet["HTTPEnable"] as? Int == 0)
    }

    @Test func proxyVariablesGiveHostAndPort() throws {
        let settings = _proxySettings(environment: ["http_proxy": "http://proxy.example:3128", "HTTPS_PROXY": "secure.example"],
                                      interfaces: ["wlan0"])
        #expect(settings["HTTPEnable"] as? Int == 1)
        #expect(settings["HTTPProxy"] as? String == "proxy.example")
        #expect(settings["HTTPPort"] as? Int == 3128)
        // The upper-case name is read too, and a bare host gets the default port.
        #expect(settings["HTTPSEnable"] as? Int == 1)
        #expect(settings["HTTPSProxy"] as? String == "secure.example")
        #expect(settings["HTTPSPort"] as? Int == 80)
        let scoped = try #require(settings["__SCOPED__"] as? [String: Any])
        let wireless = try #require(scoped["wlan0"] as? [String: Any])
        #expect(wireless["HTTPSEnable"] as? Int == 1)
    }
}
