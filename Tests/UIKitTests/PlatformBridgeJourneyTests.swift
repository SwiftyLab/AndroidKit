import Foundation
import Testing
import UIKitPlatform
import Compositor
import Rasterizer
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PlatformBridgeJourneyTests {
        private final class Client: PlatformClient {
            var frames: [Double] = []
            var touches: [PlatformTouch] = []
            func platformWindowDidAppear(_ display: DisplayInfo) {}
            func platformWindowDidChange(_ display: DisplayInfo) {}
            func platformWindowDidDisappear() {}
            func platformFrame(timestamp: Double, targetTimestamp: Double) { frames.append(timestamp) }
            func platformTouches(_ touches: [PlatformTouch]) { self.touches += touches }
            func platformKey(_ key: PlatformKey) -> Bool { false }
            func platformLifecycle(_ event: PlatformLifecycle) {}
            func platformMemoryWarning() {}
            func platformBack() -> Bool { false }
        }

        @Test func alreadyLoadedBundleKeepsItsLocation() {
            let initial = Bundle.main.bundleURL
            #expect(!MainBundle.makeMain(initial.appendingPathComponent("other.bundle").path))
            #expect(Bundle.main.bundleURL == initial)
        }

        @Test func headlessFramesAndTouchShareAClock() {
            let host = HeadlessPlatform(display: DisplayInfo(width: 16, height: 10, scale: 1))
            let client = Client()
            host.start(client: client)
            client.platformSettingsDidChange()
            #expect(!host.deliverFrame())
            host.requestFrame()
            #expect(host.deliverFrame(advancing: 0.25))
            host.touch(id: 2, .began, x: 4, y: 8)
            host.touch(id: 2, .ended, x: 4, y: 8)
            #expect(client.frames == [0.25])
            #expect(client.touches.map(\.timestamp) == [0.25, 0.25])
            #expect(client.touches.map(\.id) == [2, 2])
            host.present([], clear: .white)
            #expect(host.lastFrame?.width == 16 && host.lastFrame?.height == 10)
            host.setSoftKeyboardVisible(true)
            #expect(host.isSoftKeyboardVisible)
            host.finish()
        }

        private final class BasicPlatform: Platform, DeviceFeatureServicesProviding, NetworkServicesProviding,
            TelephonyService, CaptureServices, AccessibilityService, TextInputService, ConnectivityService, NetworkSlicingService {
            func currentPath() -> NetworkPathSnapshot? { nil }
            func addObserver(_ handler: @escaping @Sendable (NetworkPathSnapshot) -> Void) -> Int { 0 }
            func removeObserver(_ token: Int) {}
            func availableSlices() -> Set<NetworkSliceKind>? { nil }
            func activate(_ kind: NetworkSliceKind, completion: @escaping @Sendable (Result<String, NetworkSliceFailure>) -> Void) {
                completion(.failure(.unsupported))
            }
            func deactivate() {}
            let display: DisplayInfo? = nil
            func start(client: any PlatformClient) {}
            func requestFrame() {}
            func present(_ items: [DrawItem], clear: Rasterizer.Color) {}
            func now() -> Double { 0 }
            func fontFiles() -> [FontFile] { [] }
            func asset(named path: String) -> [UInt8]? { nil }
            func decodeImage(_ data: [UInt8]) -> Bitmap? { nil }
            func log(_ level: LogLevel, _ message: String) {}
            func setSoftKeyboardVisible(_ visible: Bool) {}
            func finish() {}
            var connectivity: (any ConnectivityService)? { nil }
            var telephony: (any TelephonyService)? { self }
            func cellularProvider() -> CellularProviderDetails? { nil }
            func dataNetworkType() -> Int32? { nil }
            func cameras() -> [CameraInfo] { [] }
            let hasMicrophone = false
            func setTorch(camera: String, on: Bool, level: Float) -> Bool { false }
            func makeCameraSession() -> (any CameraSessionHandle)? { nil }
            func currentSettings() -> AccessibilitySettings { .init() }
            func announce(_ text: String) {}
            func setKeyboardVisible(_ visible: Bool) -> Bool { false }
            func characters(for event: KeyEventDetails) -> KeyCharacters {
                KeyCharacters(characters: "", charactersIgnoringModifiers: "")
            }
        }

        @Test func basicPlatformDoesNotClaimOptionalCapabilities() {
            let host = BasicPlatform()
            #expect(host.systemFontFile() == nil && host.accessibility == nil)
            #expect(host.textInput == nil && host.pasteboard == nil)
            #expect(host.focusStatus == nil && host.credentials == nil && host.faceDetection == nil)
            #expect(host.storageVolumes().isEmpty && host.committedText(nativeEvent: 0) == nil)
            #expect(!host.supportsEmbeddedSubscriptions())
            #expect(host.tls == nil && host.serviceDiscovery == nil && host.callState == nil && host.slicing == nil)
            #expect(ServiceDiscoveryError(androidFailure: 3) == .alreadyRegistered)
            #expect(ServiceDiscoveryError(androidFailure: 4) == .notInitialized)
            #expect(ServiceDiscoveryError(androidFailure: 6) == .badParam)
            #expect(ServiceDiscoveryError(androidFailure: -1) == .unknown)
            let previous = NetworkServices.telephonyOverride
            defer { NetworkServices.telephonyOverride = previous }
            NetworkServices.telephonyOverride = host
            #expect(NetworkServices.telephonyOverride === host)
            let connectivity = NetworkServices.connectivityOverride
            let slicing = NetworkServices.slicingOverride
            defer {
                NetworkServices.connectivityOverride = connectivity
                NetworkServices.slicingOverride = slicing
            }
            NetworkServices.connectivityOverride = host
            NetworkServices.slicingOverride = host
            #expect(NetworkServices.connectivityOverride === host && NetworkServices.slicingOverride === host)
        }

        @Test func accessibilityTreeReplacementAndMinimalService() {
            let list = AccessibilityNode(id: 1, children: [2], role: .list)
            let row = AccessibilityNode(id: 2, parent: 1, label: "Row")
            let tree = AccessibilityTree(roots: [1], nodes: [1: list, 2: row])
            #expect(list.isScrollContainer && !row.isScrollContainer)
            #expect(tree.children(of: AccessibilityTree.rootID) == [1])
            #expect(tree.children(of: 1) == [2])
            let store = AccessibilityTreeStore()
            #expect(store.replace(with: tree))
            #expect(store.tree == tree && store.node(2) == row)
            let service = BasicPlatform()
            service.treeClient = nil
            service.update(tree)
            service.send(.focus(2))
            #expect(service.treeClient == nil && !service.exposesElements)
            #expect(store.replace(with: AccessibilityTree()))
            #expect(store.node(2) == nil)
        }

        @Test func optionalMediaAndContactOperationsDeclineWithoutProviders() {
            let media = FakeMedia()
            #expect(media.location(identifier: "absent") == nil)
            #expect(!media.copyOriginal(identifier: "absent", to: "/unused"))
            let contacts = FakeCalendarProvider()
            let started = contacts.editContact(PickedContact(identifier: "sample"), mode: .insert) { _ in
                Issue.record("Unsupported edit completed")
            }
            #expect(!started)
        }
    }
}
