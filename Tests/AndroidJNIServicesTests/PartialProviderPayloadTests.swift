@testable import AndroidJNIServices
import Foundation
import Testing
import UIKitPlatform

@Suite struct PartialProviderPayloadTests {
    @Test func partialCameraCatalogRetainsUsableSizesAndPhysicalIdentifiers() throws {
        let json = """
        [{"id":"external"},{"id":"paired","facing":42,"physical":["left",null,"right"],
          "fps":[60,15,24,60,120],"photo":[800,600,12],"video":[640,480]}, {"orientation":90}]
        """
        let cameras = JNICapture.cameras(json)
        #expect(cameras.count == 2)
        #expect(cameras.first == CameraInfo(identifier: "external", facing: .external, sensorOrientation: 0,
                                           focalLengths: [], apertures: [], sensorWidth: 0, sensorHeight: 0))
        let paired = try #require(cameras.last)
        #expect(paired.facing == .external && paired.physicalCameras == ["left", "right"])
        #expect(paired.frameRateRanges == [24...60])
        #expect(paired.photoSizes == [CameraSize(width: 800, height: 600)])
        #expect(paired.videoSizes == [CameraSize(width: 640, height: 480)])
        #expect(JNICapture.cameras("unavailable").isEmpty)
    }

    @Test func unmountedStorageAndUnnamedRoutesRemainIdentifiable() throws {
        let volumes = JNICapture.storageVolumes(#"[{},{"path":"/storage/sample","state":"removed"}]"#)
        let volume = try #require(volumes.first)
        #expect(volumes.count == 1 && volume.path == "/storage/sample" && !volume.isMounted)
        #expect(volume.identifier.isEmpty && volume.name.isEmpty && volume.freeBytes == 0 && volume.totalBytes == 0)
        let ports = JNIAudioRoutes.devices(json: """
        [{"id":1,"type":15},{"id":2,"type":2,"out":true,"name":"","channels":-1},
         {"id":3,"type":1,"out":true},{"id":4,"type":3},{"id":5,"type":999}]
        """)
        #expect(ports.map(\.name) == ["Microphone", "Speaker", "Receiver", AudioDeviceKind.headsetMic.rawValue])
        #expect(ports.map(\.isOutput) == [false, true, true, false])
        // Without a count (Android's "any"), each port gets its kind's usual count; a reported one is kept.
        #expect(ports.map(\.channelCount) == [1, 2, 1, 1])
        #expect(ports.allSatisfy { !$0.isSpatialized })
        let reported = JNIAudioRoutes.devices(json: #"[{"id":7,"type":4,"out":true,"channels":6},{"id":8,"type":8,"out":true}]"#)
        #expect(reported.map(\.channelCount) == [6, 2])
    }

    @Test func partialLibraryMetadataPreservesIdentityWithoutInventingTrackProperties() throws {
        let assets = JNIMedia.assets(#"[{"id":"17","mime":"image/png"},{"name":"orphan"}]"#)
        let asset = try #require(assets.first)
        #expect(assets.count == 1 && asset.identifier == "17" && asset.mimeType == "image/png")
        #expect(!asset.isVideo && !asset.isFavorite && asset.pixelWidth == 0 && asset.pixelHeight == 0)
        #expect(asset.duration == 0 && asset.creationDate == nil)
        let details = try #require(JNIMediaAssets.description(#"{"duration":-1,"tracks":[{"id":8}],"artwork":"AQID"}"#))
        #expect(details.artwork == Data([1, 2, 3]) && details.durationSeconds.isNaN)
        #expect(details.tracks.first?.id == 8 && details.tracks.first?.mimeType == "")
        #expect(JNIMediaAssets.description("{}")?.tracks.isEmpty == true)
        let tracks = JNIPlayer.tracks(#"[{},{"type":42},{"type":2,"language":"fra","selected":true}]"#)
        let unknown = MediaPlayerTrack(kind: .unknown, language: "und")
        #expect(tracks == [unknown, unknown, MediaPlayerTrack(kind: .audio, language: "fra", isSelected: true)])
    }

    @Test func sparseCalendarResultsPreserveOrderingAndAttendeeSlots() throws {
        let records = JNISystemApps.records("""
        [{"id":"17","attendees":[{},{"name":"Alex"}]},{"title":"orphan"},
         {"id":"19","calendar":"3","start":1250,"end":2250,"status":-1}]
        """)
        #expect(records.map(\.identifier) == ["17", "19"])
        let event = try #require(records.first)
        #expect(event.title.isEmpty && event.calendarIdentifier.isEmpty && event.start == 0 && event.end == 0)
        #expect(!event.isAllDay && event.alarmMinutes.isEmpty && event.attendees.map(\.name) == ["", "Alex"])
        #expect(event.attendees.allSatisfy { $0.email.isEmpty && $0.relationship == 0 && $0.status == 0 && $0.type == 0 })
        let timed = try #require(records.last)
        #expect(timed.start == 1.25 && timed.end == 2.25 && timed.status == nil && timed.attendees.isEmpty)
    }

    @Test func unknownCoordinatesAndMissingProviderFieldsDoNotInventAccuracy() throws {
        #expect(JNILocation.fix(#"{"lat":8}"#) == nil)
        let fix = try #require(JNILocation.fix(#"{"lat":8,"lon":11}"#))
        #expect(fix.horizontalAccuracy == -1 && fix.verticalAccuracy == nil && !fix.isSimulated)
        #expect(fix.timestamp.isFinite && fix.timestamp > 0)
        let card = JNIContacts.record(["identifier": "72", "instantMessageAddresses": [["value": ["service": "chat"]]]])
        let message = try #require(card.instantMessageAddresses.first)
        #expect(message.value.username.isEmpty && message.value.service == "chat")
        let picked = try #require(JNISystemApps.contact(["identifier": "72", "postalAddresses": [["value": ["city": "Hill"]]]]))
        #expect(picked.postalAddresses.first?.value.city == "Hill" && picked.postalAddresses.first?.value.street == "")
    }

    @Test func voicesAreSortedByLocaleThenIdentifierWithoutIncompleteEntries() {
        let voices = JNISpeech.voices("""
        [{"name":"one","language":"fr","network":true},{"language":"en"},
         {"name":"two","language":"en"},{"name":"one","language":"en","quality":400}]
        """)
        #expect(voices == [SpeechVoiceInfo(identifier: "one", language: "en", quality: 400),
                           SpeechVoiceInfo(identifier: "two", language: "en"),
                           SpeechVoiceInfo(identifier: "one", language: "fr", requiresNetwork: true)])
        #expect(JNISpeech.voices("null").isEmpty)
    }

    @Test func browserHistoryPreservesRedirectsAndMissingTitles() {
        let history = JNIWebView.history("""
        {"items":[{"url":"local:one"},{"url":"local:two","original":"local:start","title":"Next"},{}],"index":1}
        """)
        #expect(history.currentIndex == 1)
        #expect(history.entries.map(\.originalURL) == ["local:one", "local:start", ""])
        #expect(history.entries.map(\.title) == [nil, "Next", nil])
        #expect(JNIWebView.history("{}") == WebHistory())
    }

    @Test func serviceResolutionRetainsBinaryTXTValuesAndRejectsInvalidPorts() throws {
        let found = JNIServiceDiscovery.service(#"{"name":"Demo","type":"_demo._tcp"}"#)
        #expect(found == DiscoveredService(name: "Demo", type: "_demo._tcp"))
        #expect(JNIServiceDiscovery.service("{}") == nil)
        let record = try JNIServiceDiscovery.resolved("""
        {"host":"::1","port":8080,"attributes":{"v":"AP8=","flag":null}}
        """).get()
        #expect(record == ResolvedService(host: "::1", port: 8080, attributes: ["v": Data([0, 255]), "flag": nil]))
        let plain = try JNIServiceDiscovery.resolved(#"{"host":"127.0.0.1","port":7}"#).get()
        #expect(plain.attributes.isEmpty)
        for port in [-1, 0, 65536] {
            let invalid = JNIServiceDiscovery.resolved(#"{"host":"::1","port":\#(port)}"#)
            #expect(invalid == .failure(.noSuchName))
        }
    }
}
