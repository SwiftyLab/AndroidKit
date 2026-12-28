import Foundation
@testable import Network
import Testing

@Suite struct NetworkBuilderJourneyTests {
    @Test func parameterProviderAndDirectConfigurationApplyTheSamePolicy() {
        let local = NWInterface(type: .loopback, name: "lo")
        let blocked = NWInterface(type: .cellular, name: "mobile")
        let endpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
        let direct = NWParameters.tcp.requiredInterface(local).requiredInterfaceType(.loopback)
            .prohibitedInterfaces([blocked]).prohibitedInterfaceTypes([.cellular])
            .expensivePathsProhibited(true).constrainedPathsProhibited(true).noProxiesPreferred(true)
            .localEndpoint(endpoint).localEndpointReuseAllowed(true).localOnly(true)
            .peerToPeerIncluded(false).dnssecValidationRequired(true).serviceClass(.responsiveData)
            .multipathServiceType(.handover).fastOpenAllowed(true).expiredDNSBehavior(.prohibit)
            .ultraConstrainedPathsAllowed(false)
        let provider = NWParametersBuilder.parameters { TCP() }
            .requiredInterface(local).requiredInterfaceType(.loopback)
            .prohibitedInterfaces([blocked]).prohibitedInterfaceTypes([.cellular])
            .expensivePathsProhibited(true).constrainedPathsProhibited(true).noProxiesPreferred(true)
            .localEndpoint(endpoint).localEndpointReuseAllowed(true).localOnly(true)
            .peerToPeerIncluded(false).dnssecValidationRequired(true).serviceClass(.responsiveData)
            .multipathServiceType(.handover).fastOpenAllowed(true).expiredDNSBehavior(.prohibit)
            .ultraConstrainedPathsAllowed(false)
        #expect(direct.parameters === direct)
        for policy in [direct.parameters, provider.parameters] {
            #expect(policy.requiredInterface == local && policy.requiredInterfaceType == .loopback)
            #expect(policy.prohibitedInterfaces == [blocked] && policy.prohibitedInterfaceTypes == [.cellular])
            #expect(policy.requiredLocalEndpoint == endpoint && policy.allowLocalEndpointReuse && policy.acceptLocalOnly)
            #expect(policy.prohibitExpensivePaths && policy.prohibitConstrainedPaths && policy.preferNoProxies)
            #expect(!policy.includePeerToPeer && policy.requiresDNSSECValidation && policy.expiredDNSBehavior == .prohibit)
            #expect(policy.serviceClass == .responsiveData && policy.multipathServiceType == .handover)
            #expect(policy.allowFastOpen && !policy.allowUltraConstrainedPaths)
        }
    }

    @Test func rebuildingAnIPStackKeepsTheOriginalTransportIndependent() throws {
        let ip = IP().version(.v4).localAddressPreference(.stable).fragmentationDisabled(true)
            .minimumMTU(true).multicastLoopbackDisabled(true).receiveTimeCalculated(true)
        let original = NWParametersBuilder<UDP>(auto: { UDP { ip } }).localOnly(true).parameters
        let rebuilt = NWParametersBuilder.parameters(initialParameters: original) {
            TCP { ip }.noPush(true).noOptions(true).keepalive(idleTimeInSeconds: 30, count: 3, intervalInSeconds: 4)
                .maximumSegmentSize(1200).persistTimeout(7).retransmitConnectionDropTime(12).retransmitFinDrop(true)
                .ackStretchingDisabled(true).fastOpenAllowed(true).ecnDisabled(true)
        }.parameters
        #expect(original !== rebuilt && rebuilt.acceptLocalOnly)
        #expect(original.defaultProtocolStack.transportProtocol is NWProtocolUDP.Options)
        let tcp = try #require(rebuilt.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options)
        #expect(tcp.noPush && tcp.noOptions && tcp.enableKeepalive)
        #expect(tcp.keepaliveIdle == 30 && tcp.keepaliveCount == 3 && tcp.keepaliveInterval == 4)
        #expect(tcp.maximumSegmentSize == 1200 && tcp.persistTimeout == 7 && tcp.connectionDropTime == 12)
        #expect(tcp.retransmitFinDrop && tcp.disableAckStretching && tcp.enableFastOpen && tcp.disableECN)
        for params in [original, rebuilt] {
            let options = try #require(params.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)
            #expect(options.version == .v4 && options.localAddressPreference == .stable)
            #expect(options.disableFragmentation && options.useMinimumMTU)
            #expect(options.disableMulticastLoopback && options.shouldCalculateReceiveTime)
        }
    }

    @Test func webSocketConfigurationKeepsTLSPreferencesAndHandshakeHeadersSeparate() throws {
        let basic = TLS()
        let secure = basic.applicationProtocols(["http/1.1"]).earlyDataEnabled(false).ticketsEnabled(true)
            .peerAuthentication(.required).version(min: .TLSv12, max: .TLSv13)
        #expect(basic.alpn.isEmpty && !basic.tickets && basic.peerAuthenticationPreference == nil)
        #expect(secure.alpn == ["http/1.1"] && !secure.earlyData && secure.tickets)
        #expect(secure.peerAuthenticationPreference == .required && secure.versions.min == .TLSv12 && secure.versions.max == .TLSv13)
        let params = NWParametersBuilder.parameters {
            WebSocket { secure }.additionalHeaders([("X-Client", "schedule")]).maximumMessageSize(8192).skipHandshake(false)
        }.parameters
        let stack = params.defaultProtocolStack.applicationProtocols
        let socket = try #require(stack.first as? NWProtocolWebSocket.Options)
        #expect(stack.last is NWProtocolTLS.Options && params.defaultProtocolStack.transportProtocol is NWProtocolTCP.Options)
        #expect(socket.additionalHeaders.first?.name == "X-Client" && socket.additionalHeaders.first?.value == "schedule")
        #expect(socket.maximumMessageSize == 8192 && !socket.skipHandshake)
    }
}
