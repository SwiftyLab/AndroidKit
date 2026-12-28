import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct PageTranslation: GeometryEffect {
    typealias Body = Never
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: animatableData * size.width, y: 0))
    }
}

private struct PageMotion: KeyframeTrackContent {
    typealias Value = PageTranslation

    var body: some KeyframeTrackContent<PageTranslation> {
        LinearKeyframe(PageTranslation(animatableData: 1), duration: 2)
        LinearKeyframe(PageTranslation(animatableData: 0), duration: 1)
    }
}

private struct PageTracks: Keyframes {
    typealias Value = PageTranslation

    var body: some Keyframes<PageTranslation> {
        KeyframeTrack(\PageTranslation.self) { PageMotion() }
    }
}

private struct ChapterSchedule: TimelineSchedule {
    var dates: [Date]
    func entries(from startDate: Date, mode: TimelineScheduleMode) -> [Date] { dates }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct KeyframeTimelineAndPathCodingTests {
    @Test func compositeKeyframesUpdateAnEffectWithoutChangingTheLayoutSize() {
        let initial = PageTranslation(animatableData: 0)
        let timeline = KeyframeTimeline(initialValue: initial) { PageTracks() }
        #expect(timeline.duration == 3)
        var translated = initial.ignoredByLayout()
        for (time, expected) in [(0.0, 0.0), (1, 0.5), (2, 1), (2.5, 0.5), (3, 0)] {
            translated.animatableData = timeline.value(time: time).animatableData
            #expect(abs(Double(translated.animatableData) - expected) < 0.001)
            let projected = translated.effectValue(size: CGSize(width: 120, height: 20))
            #expect(abs(Double(projected.m31) - expected * 120) < 0.01)
        }
        let host = Hosted(Text("Page").frame(width: 120, height: 20).modifier(translated))
        #expect(host.texts.contains("Page"))
        #expect(host.controller.sizeThatFits(in: CGSize(width: 300, height: 120)) == CGSize(width: 120, height: 20))
    }

    @Test func springDurationDefaultsToSettlingAndAChainedTrackEndsAtItsFinalValue() {
        let spring = Spring()
        let track = KeyframeTimeline(initialValue: 0.0) {
            SpringKeyframe(4.0, spring: spring)
            CubicKeyframe(8.0, duration: 0.5)
        }
        #expect(abs(track.duration - spring.settlingDuration - 0.5) < 0.00001)
        #expect(track.value(time: spring.settlingDuration + 0.25).isFinite)
        #expect(abs(track.value(progress: 1) - 8) < 0.001)
        let steps = _KeyframeSequence(segments: [LinearKeyframe(2.0, duration: 1).segment,
                                                   LinearKeyframe(6.0, duration: 2).segment])
        let movement = KeyframeTimeline(initialValue: 0.0) { steps.body }
        #expect(movement.value(time: 2) == 4)
    }

    @Test func persistedNavigationPathsPreserveTypedRouteIdentity() throws {
        var path = NavigationPath()
        path.append("Library")
        path.append(8)
        let original = try #require(path.codable)
        let bytes = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(NavigationPath.CodableRepresentation.self, from: bytes)
        #expect(original == decoded)
        let restored = NavigationPath(decoded)
        #expect(restored.count == 2)
        let old = _AnyEquatable(decoded)
        #expect(old == _AnyEquatable(original))
        path.removeLast()
        path.append("8")
        let changed = try #require(path.codable)
        #expect(changed != original)
        #expect(old != _AnyEquatable(changed))
        #expect(old != _AnyEquatable(8))
    }
}
}
