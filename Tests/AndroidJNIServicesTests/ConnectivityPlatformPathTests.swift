@testable import AndroidJNIServices
import Dispatch
import Foundation
import Testing

@Suite struct ConnectivityPlatformPathTests {
    @Test func requestingConnectivityWithoutAnActivityDefersSetupAndKeepsPathUnknown() async {
        // The Android command-line test process has no NativeActivity or Java VM.
        let setup = AsyncStream.makeStream(of: Bool.self)
        defer { setup.continuation.finish() }
        let service = await Task.detached {
            let service = JNIConnectivity.shared(settingUpOnMain: {
                setup.continuation.yield(true)
                return nil
            })
            #expect(!service.supportsEmbeddedSubscriptions())
            return service
        }.value
        var iterator = setup.stream.makeAsyncIterator()
        let requested = await iterator.next()
        #expect(requested == true)
        #expect(service === JNIConnectivity.current)
        #expect(service.currentPath() == nil)
        #expect(service.cellularProvider() == nil && service.dataNetworkType() == nil)
    }
}
