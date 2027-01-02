#if os(Android)
import Dispatch
@testable import NDKPlatform
import Testing

@Suite struct ActivityAssetLifetimeTests {
    @Test func readersReleaseTheAssetManagerWhenAnActivityIsDetached() {
        weak var released: SharedAssetManager?
        do {
            let assets = SharedAssetManager()
            released = assets
            // Asset readers can run while the main thread drops the previous activity.
            // Both a missing manager at startup and repeated detachments must be safe.
            #expect(assets.read("AndroidKit/Bundle.index") == nil)
            DispatchQueue.concurrentPerform(iterations: 24) { index in
                if index.isMultiple(of: 3) {
                    assets.set(nil)
                } else {
                    #expect(assets.read("images/tile-\(index).png") == nil)
                }
            }
            #expect(assets.read("fonts/heading.ttf") == nil)
        }
        #expect(released == nil)
    }
}
#endif
