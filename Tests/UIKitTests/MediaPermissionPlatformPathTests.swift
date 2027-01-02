import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct MediaPermissionPlatformPathTests {
        @Test func limitedPhotoGrantFromWorkerIsDeliveredOnMainQueue() async throws {
            let media = FakeMedia()
            media.answer = nil
            let previous = MediaServicesOverride.media
            let key = "AndroidKit.MediaPermissionAsked.photoLibrary"
            let asked = UserDefaults.standard.object(forKey: key)
            MediaServicesOverride.media = media
            defer {
                MediaServicesOverride.media = previous
                UserDefaults.standard.set(asked, forKey: key)
            }
            MediaPlatform.resetAsked(.photoLibrary)
            #expect(MediaPlatform.status(.photoLibrary) == .notDetermined)
            let replies = AsyncStream.makeStream(of: (MediaPermissionStatus, Bool).self)
            defer { replies.continuation.finish() }
            MediaPlatform.request(.photoLibrary) { state in
                replies.continuation.yield((state, MediaPlatform.isMainQueue))
            }
            #expect(media.requested == [.photoLibrary])
            guard let reply = media.pendingRequest else {
                Issue.record("Expected the media service to receive the permission request")
                return
            }
            media.pendingRequest = nil
            nonisolated(unsafe) let complete = reply
            DispatchQueue.global().async { complete(.limited) }
            var iterator = replies.stream.makeAsyncIterator()
            let result = await iterator.next()
            #expect(result?.0 == .limited)
            #expect(result?.1 == true)
            #expect(MediaPlatform.status(.photoLibrary) == .denied)
            media.grants[.photoLibrary] = .limited
            #expect(MediaPlatform.status(.photoLibrary) == .limited)
        }

        @Test func noGeocoderWhenNeitherOverrideNorPlatformSuppliesOne() {
            let platform = Platforms.current
            let previous = LocationServicesOverride.geocoder
            defer {
                LocationServicesOverride.geocoder = previous
                Platforms.current = platform
            }
            LocationServicesOverride.geocoder = nil
            Platforms.current = nil
            #expect(LocationServicesOverride.currentGeocoder == nil)
        }
    }
}
