[AndroidKit](../../README.md) / [Other frameworks](README.md)

# Network

`NWPathMonitor`, connections and listeners, TLS, WebSocket, framers, connection groups, the structured API, the `nw_*`
C API and Bonjour, on Android's sockets, `ConnectivityManager` and `NsdManager`.

<details>
<summary>Path monitoring</summary>

**Path monitoring.** `NWPathMonitor` (all three initializers, `pathUpdateHandler`, `cancelHandler`, `start(queue:)`,
`cancel()`, `currentPath`, `queue`, and its `AsyncSequence` of paths), `NWPath` (`status`, `unsatisfiedReason`,
`availableInterfaces`, `isExpensive`, `isConstrained`, `supportsIPv4`, `supportsIPv6`, `supportsDNS`,
`usesInterfaceType(_:)`, `localEndpoint`, `remoteEndpoint`, `gateways`, `linkQuality`) and `NWInterface` with its
`InterfaceType` and `RadioType`.

On Android, paths come from `ConnectivityManager`'s default network callback, which
[ConnectivityBridge.java](../../Android/java/com/soumyamahunt/androidkit/ConnectivityBridge.java) registers on the main
thread and AndroidJNIServices' [Connectivity.swift](../../Sources/AndroidJNIServices/Connectivity.swift) receives. The
app needs `<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />` in its manifest. A path is
satisfied when the default network has `NET_CAPABILITY_INTERNET` and isn't a captive portal. Its interfaces come from
the network's transports: Wi-Fi (and Wi-Fi Aware) as `.wifi`, cellular as `.cellular`, Ethernet as
`.wiredEthernet`, and VPN, Bluetooth and USB as `.other`. It's expensive when the network is metered (neither
`NOT_METERED` nor `TEMPORARILY_NOT_METERED`), and constrained when Data Saver restricts the app, Android's
counterpart of Low Data Mode. IPv4, IPv6 and DNS support come from the network's link properties. Each change
goes to the handler on the monitor's queue; a change that leaves the path the same isn't reported, and a new
default network is reported once Android has given its capabilities, not before. Monitors may be made and started
on any thread.

Without the services (`hasCode="false"`, no permission, `NDKPlatform.servicesFactory = nil`, or off Android), a
monitor reads the interfaces that are up from `getifaddrs` and names their type from the interface name (`wlan*`
Wi-Fi, `rmnet*` and `ccmni*` cellular, `eth*` wired). Tests can set `NetworkServices.connectivityOverride`
(UIKitPlatform) to a fake `ConnectivityService`.

</details>

<details>
<summary>Connections and listeners</summary>

**Connections and listeners.** `NWConnection` (to an `NWEndpoint` or a host and port; `start(queue:)`, `state` and
`stateUpdateHandler`, `send` with Data or any `DataProtocol` and both kinds of `SendCompletion`, `receive`,
`receiveMessage` and their `DispatchData` forms, `cancel()`, `forceCancel()`, `restart()`,
`cancelCurrentEndpoint()`, `batch(_:)`, `currentPath`, `pathUpdateHandler`, `maximumDatagramSize`,
`metadata(definition:)`, `ContentContext`, `requestEstablishmentReport(queue:completion:)` and
`startDataTransferReport()`) and `NWListener` (`init(using:on:)`, `newConnectionHandler`, `state`,
`stateUpdateHandler`, `port`, `newConnectionLimit`, `start(queue:)`, `cancel()`, and the `Service` value), over
POSIX sockets in [Sources/Network](../../Sources/Network): TCP, UDP (a listener hands over one connection per peer, as on
iOS) and Unix sockets. Android lets an app open internet sockets only with
`<uses-permission android:name="android.permission.INTERNET" />` in its manifest; without it they fail with `EACCES`. Names resolve with `getaddrinfo`, and each address is tried in turn. As on iOS, a
connection that's refused, has no network or whose name doesn't resolve goes to `.waiting` and tries again when the
default network changes or `restart()` is called; one that times out (`NWProtocolTCP.Options.connectionTimeout`) or
fails TLS goes to `.failed`. Sends made before `.ready` wait for it, completions run on the connection's queue, and
a started connection keeps itself until it's cancelled or fails. TCP's options set `TCP_NODELAY`, keepalive
(`SO_KEEPALIVE`, `TCP_KEEPCNT`, `TCP_KEEPIDLE`, `TCP_KEEPINTVL`), `TCP_MAXSEG` and `TCP_USER_TIMEOUT`; IP's the hop
limit, fragmentation and multicast loopback; the parameters' `requiredLocalEndpoint` and `allowLocalEndpointReuse`
bind the socket, `acceptLocalOnly` makes a listener refuse peers off the local network, and
`prohibitExpensivePaths`, `prohibitConstrainedPaths`, `requiredInterfaceType` and `prohibitedInterfaceTypes` make a
connection wait while the default network doesn't qualify. `NWProtocolTCP.Metadata` reads the socket's buffers
(`FIONREAD`, `TIOCOUTQ`) and sets `SO_MAX_PACING_RATE`.

</details>

<details>
<summary>TLS</summary>

**TLS** (`NWParameters.tls`, `init(tls:tcp:)`) goes through the platform: on Android
AndroidJNIServices' [TLSSockets.swift](../../Sources/AndroidJNIServices/TLSSockets.swift) connects a `java.net.Socket`
with the connection's timeout, wraps it with the default `SSLSocketFactory` (the system's trusted roots, the host as
SNI), runs the handshake and checks the host with the default `HostnameVerifier`. It uses framework classes only, so
it needs no Java helper. An untrusted or mismatched certificate fails the connection with `NWError.tls(-9807)`
(`errSSLXCertChainInvalid`), another handshake failure with `-9824`. Off Android there's no TLS: such connections fail
with `NWError.tls(-9810)`; tests can set `NetworkServices.tlsOverride` to a `TLSService` of their own.

</details>

<details>
<summary>WebSocket</summary>

**WebSocket.** `NWProtocolWebSocket` (`Options` with `autoReplyPing`, `maximumMessageSize`, `skipHandshake`,
`setAdditionalHeaders(_:)`, `setSubprotocols(_:)` and `setClientRequestHandler(_:handler:)`; `Metadata` with
`opcode`, `closeCode`, `setPongHandler(_:handler:)`, `selectedSubprotocol` and `additionalServerHeaders`;
`Opcode`, `CloseCode`, `Response`) in a TCP or TLS stack: Network runs RFC 6455's opening handshake (a client
connects to a `.url` endpoint such as `ws://` or `wss://`, or a host and port with path `/`; a listener answers each
client, asking the request handler if there is one), and frames, masks and reassembles messages itself. A message's
`ContentContext` carries its opcode as metadata; pings are answered when `autoReplyPing` says so, and a pong
completes the ping's pong handler.

</details>

<details>
<summary>Values</summary>

**Values.** `NWEndpoint` (all its cases, `Host`, `Port` with the well-known ports and service names, `interface`,
`init(copying:newPort:)`), `IPv4Address` and `IPv6Address` (parsing with an optional `%interface`, the well-known
addresses, loopback, link-local, multicast and its scope, unique local, 6to4, IPv4-mapped and `asIPv4`), `NWError`
(its POSIX, DNS, TLS and Wi-Fi Aware cases, `CustomNSError`), `NWTXTRecord` (DNS-SD's wire form both ways,
entries, the dictionary views, case-insensitive keys, `Collection`), `NWParameters` (every setting, the builder
methods and `NWParametersProvider`, `copy()`, `defaultProtocolStack`), `NWProtocolDefinition` and the protocols'
options and metadata (`NWProtocolTCP`, `NWProtocolUDP`, `NWProtocolIP`, `NWProtocolTLS`, `NWProtocolWebSocket`).
`DNSServiceErrorType` is `Int32`, and `import Network` brings Dispatch and Security, as on iOS.

</details>

<details>
<summary>Framers</summary>

**Framers.** `NWProtocolFramer` (`Definition(implementation:)`, `Options` and `Message` with their values,
`Instance` with `parseInput`, `deliverInput`, `deliverInputNoCopy`, `passThroughInput`, `parseOutput`,
`writeOutput`, `writeOutputNoCopy`, `passThroughOutput`, `markReady`, `markFailed`, `scheduleWakeup`, `async`)
and `NWProtocolFramerImplementation`: framer options in the stack's application protocols run the app's framer
over the TCP, TLS, UDP or WebSocket channel below it, on connections and on a listener's. Each instance has a serial
queue of its own, on which every handler runs; the connection becomes ready once every framer is, and a framer that
fails fails the connection. Messages go up whole with their `NWProtocolFramer.Message` as metadata (a receive
smaller than the message gets it in parts), and a send's message is the one in its context's metadata.

</details>

<details>
<summary>Connection groups</summary>

**Connection groups.** `NWConnectionGroup` with `NWMulticastGroup` (IPv4 and IPv6 groups, a source filter,
`disableUnicast`): one UDP socket bound to the groups' port (`SO_REUSEADDR`, `SO_REUSEPORT`) that joins each group
(`MCAST_JOIN_GROUP`, or `MCAST_JOIN_SOURCE_GROUP` with a source), `setReceiveHandler` with the sender and receiver
of each message, `send(content:to:message:completion:)` to the groups or to one endpoint, `reply`,
`extract(connectionTo:using:)` and `reinsert`, `NWConnection(message:)` and `NWConnection(from:to:using:)`.

</details>

<details>
<summary>Privacy contexts and proxies</summary>

**Privacy contexts and proxies.** `NWParameters.PrivacyContext` (`default`, `init(description:)`,
`requireEncryptedNameResolution`, `proxyConfigurations`, `flushCache()`, `disableLogging()`) and
`setPrivacyContext(_:)`; `ProxyConfiguration` (SOCKSv5, with a user name and password, and HTTP CONNECT, with
Basic authentication; `allowFailover`, `matchDomains`, `excludedDomains`, `applyCredential`): a plain TCP
connection whose privacy context has a proxy for its host is tunnelled through it, and `preferNoProxies` makes it
go direct.

</details>

<details>
<summary>The structured API</summary>

**The structured API.** `NetworkConnection` and `NetworkChannel` (sends and receives as async calls: `send`,
`sendIdempotent`, `receive(atLeast:atMost:)`, `receive(exactly:)`, `receive(as:)` for big-endian integers,
`receive()` and `messages` for message protocols, `state`, `onStateUpdate`, `onPathUpdate`, `onViabilityUpdate`,
`onBetterPathUpdate`, `establishmentReport()`, `dataTransferReport()`, `tryNextEndpoint()`), `NetworkListener`
(`run(_:)`, which runs a task per connection, `port`, `newConnectionLimit`, `onStateUpdate`),
`withNetworkConnection`, the protocol values `IP`, `TCP`, `UDP`, `TLS`, `WebSocket` (with `ping`, `pong`, `close`,
`startSend` and `startReceive`), `TLV`, `Framer` (with `FramerProtocol`) and `Coder` (with `NetworkJSONCoder`,
`NetworkPropertyListCoder` and `NetworkCoder`), `ProtocolStackBuilder`, `ProtocolMetadataBuilder`,
`NWParametersBuilder` and `UnexpectedEndpointType`. A stack becomes `NWParameters` (`TLS { TCP { IP() } }`), and
the connection is an `NWConnection` underneath; it starts at its first send or receive, and is cancelled when it's
released (or, for `withNetworkConnection` and a listener's connections, when the handler returns).

</details>

<details>
<summary>The nw_* C API</summary>

**The nw_* C API** is a layer over the Swift types: each `nw_*_t` object wraps the Swift value it stands for, and
the functions for connections, listeners, groups, parameters and the protocol stack, protocol options and metadata
(TCP, UDP, IP, TLS, WebSocket and its requests and responses), endpoints, interfaces, paths and path monitors,
content contexts, errors, establishment and data transfer reports, framers, multicast group descriptors, privacy
contexts, resolver configurations and proxy configurations call into it. The constants (`nw_connection_state_ready`
and the others), `_nw_content_context_default_message` and the other C macros' values
(`NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT`, `NW_PARAMETERS_DISABLE_PROTOCOL`, `NW_DEFAULT_PRIVACY_CONTEXT`, …) have
iOS's values. Passing an object of the wrong kind traps, as it does on iOS. `dispatch_data_t` is `DispatchData`.

</details>

<details>
<summary>Bonjour</summary>

**Bonjour.** `NWBrowser` (`.bonjour` and `.bonjourWithTXTRecord` descriptors, `start(queue:)`, `cancel()`, `state`
and `stateUpdateHandler`, `browseResults` and `browseResultsChangedHandler` with each change, `Result` with its
endpoint and `Metadata`, `Result.Change` and its flags), advertising a listener (`NWListener(service:using:)`,
`service`, `serviceRegistrationUpdateHandler`) and connecting to a browsed `.service` endpoint, on Android's
`NsdManager` through
[ServiceDiscoveryBridge.java](../../Android/java/com/soumyamahunt/androidkit/ServiceDiscoveryBridge.java) and
AndroidJNIServices' [ServiceDiscovery.swift](../../Sources/AndroidJNIServices/ServiceDiscovery.swift). A browser reports
`.ready` once discovery has started; with TXT records, each service found is resolved first and its result carries
`.bonjour(record)`, which the endpoint's `txtRecord` then returns too. A listener with a service registers it on its
port once it's ready (without a name, Android's device name) and reports `.add` with the name it got, then
`.remove` when it's cancelled; its TXT record is sent with the service. A connection to a `.service` endpoint
resolves it to an address and port first (for up to 10 seconds), and waits like a name that doesn't resolve when it
can't. The app needs `<uses-permission android:name="android.permission.INTERNET" />`. Tests can set
`NetworkServices.serviceDiscoveryOverride` (UIKitPlatform) to a fake `ServiceDiscoveryService`. The C API has the
same over `NWBrowser` and `NWListener`: `nw_browse_descriptor_*`, `nw_browser_*` (the results handler is called
once per change, with an empty result on the missing side of an addition or removal, which
`nw_browse_result_get_changes` reads as iOS does), `nw_browse_result_*`, `nw_advertise_descriptor_*` with
`nw_listener_set_advertise_descriptor` and `nw_listener_set_advertised_endpoint_changed_handler`, the Bonjour
endpoint calls, and `nw_txt_record_*` (dictionaries and wire bytes, over `NWTXTRecord`).

</details>

<details>
<summary>Limits (22 items)</summary>

- **Unavailable on Android** (a compile error naming the reason): QUIC (`NWProtocolQUIC`, `NWParameters(quic:)`,
  `quic(alpn:)`, `quicDatagram(alpn:)` and the newer `QUIC`, `QUICStream` and `QUICDatagram`), as Android gives apps
  no QUIC transport (and there's no QUIC written in Swift to build one on); DTLS (`NWParameters.dtls` and `DTLS`), as Android's TLS has none (`init(dtls:udp:)` with options
  makes connections that fail with `NWError.tls`); and the Ethernet channel's types, as apps can't send raw frames.
- **Also unavailable:** `NWMultiplexGroup` and `nw_group_descriptor_create_multiplex` (multiplex groups are QUIC's),
  privacy relays (`ProxyConfiguration.RelayHop`, `init(relayHops:)`, the Oblivious HTTP relay and their nw_*
  functions), as Android has no relay service, and application services (`NWParameters.applicationService`,
  `NWListener(applicationService:using:)`, `nw_parameters_create_application_service`), as Android has none.
- **Not here yet** (they trap): `NetworkBrowser` and the structured API's Bonjour pieces (`NetworkListener.service`
  and `onServiceRegistrationUpdate`), `NWProtocolTLS.Options.securityProtocolOptions` and the `sec_protocol_*` side
  of the C API (Network doesn't hand out or apply Security's `sec_protocol_options_t`), and `TLS`'s
  `certificateValidator`, `cipherSuites`, `cipherSuiteGroups` and `localIdentity`.
- **Bonjour is `NsdManager`'s.** Only the `local.` domain is browsed and advertised, whatever the descriptor says,
  and results have no interfaces (Android doesn't say which interface saw a service). TXT values are advertised as
  UTF-8 text (`NsdServiceInfo` takes strings), so binary values that aren't UTF-8 change on the way; keys alone and
  empty values go as they are. Android renames a service whose name is taken whatever `noAutoRename` says, resolves
  one service at a time, and gives the TXT record only when a service is resolved, so a `.bonjour` browse's results
  carry no metadata. A TXT record that changes after a service was found isn't seen until it's found again. A
  browser for an `.applicationService` (Wi-Fi Aware), and one made with
  `nw_browse_descriptor_create_application_service`, fails with `kDNSServiceErr_Unsupported`;
  `nw_advertise_descriptor_create_application_service` is unavailable, as `NWListener.Service(applicationService:)` is; without the services
  (`hasCode="false"`, `NDKPlatform.servicesFactory = nil`, or off Android) browsers, advertised listeners and
  `.service` connections fail with `kDNSServiceErr_ServiceNotRunning` (-65563).
- **Framers:** `prependApplicationProtocol` and `prependApplicationProtocolIgnoringReady` throw
  `NWError.posix(.EOPNOTSUPP)` (`nw_framer_prepend_application_protocol` returns false): a framer can't add a
  protocol above itself. A framer goes above WebSocket, not below it. `stop` that returns false gets a second to
  call `markFailed(error: nil)` before the framer is cleaned up.
- **Connection groups:** the group's socket gets everything sent to its port, so two groups on one port share what
  they receive (as `SO_REUSEPORT` sockets do). An app on Wi-Fi may need a `WifiManager.MulticastLock` (Java, with
  the `CHANGE_WIFI_MULTICAST_STATE` permission) to receive multicast at all; AndroidKit doesn't take one.
  `NWListener.newConnectionGroupHandler` is kept but never called (only QUIC listeners make groups), and
  `nw_listener_create_with_connection` returns nil.
- **Privacy contexts:** connections resolve names with the system's resolver (Android's Private DNS decides whether
  that's encrypted), whatever `requireEncryptedNameResolution` says, and `flushCache()` does nothing (Android keeps
  the cache).
- **Proxies carry plain TCP only** (and WebSocket over it): TLS connections are made in Java and UDP has no tunnel,
  so they go direct, as does an HTTP CONNECT proxy with `tlsOptions` (Android can't put TLS under the tunnel). The
  first proxy whose domain rules cover the host is used (an address matches only when there are no match domains);
  when it fails, the connection goes direct if `allowFailover` says so and fails otherwise. The connection's
  endpoints and establishment report are the proxy's (`usedProxy` stays false), and Android's own proxy setting
  isn't read.
- **The structured API's own framing:** `TLV` puts a 4-byte big-endian type and a 4-byte big-endian length before
  each message (other sizes with `init(type:length:_:)`), and `Coder` over a stream a 4-byte big-endian length
  before each encoded value (over UDP each value is a datagram). `WebSocket`'s `startSend` gathers the parts and
  sends one message, and `startReceive` reads the whole message and gives it in parts. A stream's `receive` at the
  end of the stream returns what's left, perhaps nothing, with `endOfStream` set; a message protocol's `receive`
  throws `NWError.posix(.ENODATA)` once the peer has ended, where `messages` ends. A `Connectable` that isn't an
  endpoint AndroidKit knows makes a connection that fails with `NWError.posix(.EAFNOSUPPORT)`. Handlers
  (`onStateUpdate` and the others) run one at a time, in order, on a task of their own.
- **Receives pending when a connection is cancelled** complete with `NWError.posix(.ECANCELED)`, where iOS
  completes them with no data, no error and `isComplete` set. A receive made after the cancellation fails with
  `ECANCELED` on both.
- **TXT records that change:** a record read from the network gives back its bytes as they came until it's
  changed; then it's written again from its entries, so an entry it couldn't read (one cut short) is left out, where
  iOS keeps it.
- **C API:** the radio type in data transfer reports is `nw_interface_radio_type_unknown`, and C strings a `get`
  function returns live as long as the object.
- **TLS has the platform's defaults:** no ALPN, client certificates, pinning or custom verification (they go
  through `sec_protocol_options_t`; `TLS`'s `applicationProtocols`, `version`, `peerAuthentication`,
  `ticketsEnabled` and `earlyDataEnabled` are kept, not applied), and a listener can't serve TLS (it has no identity): `NWListener(using: .tls)`
  throws `NWError.posix(.EINVAL)`. TLS connections resolve and connect in Java, so the interface rules and
  `requiredLocalEndpoint` don't apply to them, and they can't half-close: a final message is sent when they close.
- **Interfaces:** `requiredInterface` isn't applied (binding a socket to an interface needs Android's `Network`
  object), and a connection's path doesn't change once it's ready, so `viabilityUpdateHandler` and
  `betterPathUpdateHandler` are never called. `NWPath.gateways` is empty (Android hides the routing table),
  `linkQuality` is `.unknown`, `isUltraConstrained` false, and `radioType` in reports nil.
- **Kept but not applied:** `serviceClass`, `multipathServiceType` (no Multipath TCP for apps), `allowFastOpen`,
  `expiredDNSBehavior`, `requiresDNSSECValidation`, `includePeerToPeer`, `attribution`, and the TCP options Linux lacks (`noPush`, `noOptions`, `persistTimeout`,
  `retransmitFinDrop`, `disableAckStretching`, `enableFastOpen`, `disableECN`).
- **Reports** count what the app sent and received; RTTs, retransmissions and DNS details are 0 or `.unknown`, and an
  establishment report has one resolution and a handshake entry per protocol.
- **The default network only.** The path describes the network Android routes the app's traffic over. A VPN's
  underlying Wi-Fi or cellular network shows only where Android lists it among the VPN's transports, and
  `availableInterfaces` has one entry per transport, the first named after the network's interface.
- **`unsatisfiedReason`** is always `.notAvailable`, and `.requiresConnection` is never reported: Android doesn't
  tell the app it was denied a network.
- **Without the services there are no changes,** no cost or Data Saver information, and the type is guessed from
  the interface's name. A monitor's first path then comes from `getifaddrs` too, as does `currentPath` until the
  connectivity service has reported once (soon after the services start). Interface `index` is 0 on a monitor's
  paths.
- **`CFNetworkCopySystemProxySettings` knows no system proxy on Android.** It returns the dictionary iOS code reads
  (`takeRetainedValue() as? [String: Any]`), with `HTTPEnable` and `HTTPSEnable` 0 unless the `http_proxy` or
  `https_proxy` environment variables name one (Linux), and under `__SCOPED__` an entry for each interface that's up
  (`wlan0`, `rmnet0`, `tun0` for a VPN), read with `getifaddrs`. It's `Unmanaged<NSDictionary>`, not
  `Unmanaged<CFDictionary>`, and the `__SCOPED__` value and its entries are Swift dictionaries. Android's per-network HTTP proxy (Java's `ProxySelector`) isn't read.
- **The module is named `Network`, which other packages test with `#if canImport(Network)`.** SwiftPM puts every
  module of a build in one folder, so in a build that includes this product, packages such as
  swift-nio-transport-services and async-http-client (its NIOTransportServices code), and with them anything built on
  them (grpc-swift's NIOTS transport, for one), see `canImport(Network)` true on Android and compile their
  `NWConnection`, `NWParameters` and `NWProtocolTLS` code against a module that has only part of what they use
  (`sec_protocol_options_t` and the `sec_protocol_*` functions). That fails, and since it depends on build
  order, it may fail only some of the time. Don't depend on the `Network` product in a package graph that has them;
  their other transports (NIOPosix) don't need it.
- **Each `for await` over a monitor uses a monitor of its own,** with the same interface types, started for the
  iteration and cancelled when it ends: iterating doesn't start the monitor, replace its `pathUpdateHandler` or
  cancel it.

</details>
