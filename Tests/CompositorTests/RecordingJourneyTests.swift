import Rasterizer
import Testing
@testable import Compositor

@Suite struct RecordingJourneyTests {
    @Test func recordedFramesCanBeReplayedAfterTheSceneChanges() throws {
        let recorder = RecordingRenderer()
        #expect(recorder.lastFrame.isEmpty)
        var scene = [DrawItem(transform: .identity, rect: SIMD4(0, 0, 6, 6), color: .white)]
        recorder.record(scene)
        scene.removeAll()
        recorder.record(scene)
        try #require(recorder.frames.count == 2)
        #expect(recorder.lastFrame.isEmpty)
        var renderer = SoftwareRenderer()
        var bitmap = Bitmap(width: 8, height: 8)
        renderer.render(recorder.frames[0], into: &bitmap, clear: .black)
        #expect(bitmap.color(x: 2, y: 2) == .white)
        #expect(bitmap.color(x: 7, y: 7) == .black)
        renderer.render(recorder.lastFrame, into: &bitmap, clear: .black)
        #expect(bitmap.color(x: 2, y: 2) == .black)
    }
}
