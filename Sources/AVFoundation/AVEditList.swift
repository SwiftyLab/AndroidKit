import Foundation
import CoreMedia

/// A segment of a track: the part of a source track's media that plays over a range of the track's timeline, or an
/// empty stretch.
open class AVAssetTrackSegment: NSObject, @unchecked Sendable {
    let _timeMapping: CMTimeMapping
    let _isEmpty: Bool

    init(_timeMapping timeMapping: CMTimeMapping, isEmpty: Bool) {
        _timeMapping = timeMapping
        _isEmpty = isEmpty
        super.init()
    }

    /// Whether the segment plays nothing.
    open var isEmpty: Bool { _isEmpty }
    /// The range of the source media (invalid for an empty segment) and the range of the track it plays over.
    open var timeMapping: CMTimeMapping { _timeMapping }

    open override var description: String {
        let m = timeMapping
        return isEmpty ? "<\(type(of: self)) empty target=\(m.target)>" : "<\(type(of: self)) source=\(m.source) target=\(m.target)>"
    }
}

/// One edit of a composition or movie track.
struct _Edit: @unchecked Sendable {
    /// The range of the source media; nil for an empty edit.
    var source: CMTimeRange?
    /// Where it plays in the track.
    var target: CMTimeRange
    /// The file the source media is in, and its track there.
    var url: URL?
    var trackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid
    /// What the source track is (codec, size, rates), for the composed track's properties.
    var sourceInfo: _TrackInfo?

    static func empty(_ target: CMTimeRange) -> _Edit { _Edit(source: nil, target: target) }

    var isEmpty: Bool { source == nil }

    var mapping: CMTimeMapping {
        source.map { CMTimeMapping(source: $0, target: target) } ?? CMTimeMapping(source: .invalid, target: target)
    }
}

/// `t` × `numerator` ÷ `denominator`, exact when the two are equal.
func _scaled(_ t: CMTime, _ numerator: CMTime, _ denominator: CMTime) -> CMTime {
    if numerator == denominator || t == .zero { return t }
    let scale = max(t.timescale, numerator.timescale, denominator.timescale, 600)
    return CMTime(seconds: t.seconds * numerator.seconds / denominator.seconds, preferredTimescale: scale)
}

/// The edits of a track, in target order: AVFoundation's composition and movie editing operations.
struct _EditList: Sendable {
    var edits: [_Edit] = []

    /// Where the last edit ends.
    var end: CMTime { edits.last?.target.end ?? .zero }

    var timeRange: CMTimeRange { CMTimeRange(start: .zero, duration: end) }

    /// Splits the edit that spans `time` into the part before it and the part from it.
    mutating func split(at time: CMTime) {
        guard let i = edits.firstIndex(where: { $0.target.start < time && time < $0.target.end }) else { return }
        let edit = edits[i]
        var first = edit
        var second = edit
        first.target = CMTimeRange(start: edit.target.start, end: time)
        second.target = CMTimeRange(start: time, end: edit.target.end)
        if let source = edit.source {
            let cut = source.start + _scaled(time - edit.target.start, source.duration, edit.target.duration)
            first.source = CMTimeRange(start: source.start, end: cut)
            second.source = CMTimeRange(start: cut, end: source.end)
        }
        edits.replaceSubrange(i...i, with: [first, second])
    }

    /// Moves every edit that starts at or after `time` by `offset`.
    private mutating func shift(from time: CMTime, by offset: CMTime) {
        for i in edits.indices where edits[i].target.start >= time {
            edits[i].target.start = edits[i].target.start + offset
        }
    }

    /// Inserts edits (whose targets start at zero) at `time`, moving what's there later by `duration`. A time past
    /// the end leaves an empty edit before the new ones.
    mutating func insert(_ new: [_Edit], at time: CMTime, duration: CMTime) {
        if time > end { edits.append(.empty(CMTimeRange(start: end, end: time))) }
        split(at: time)
        shift(from: time, by: duration)
        let index = edits.firstIndex { $0.target.start >= time + duration } ?? edits.endIndex
        let placed = new.map { edit -> _Edit in
            var e = edit
            e.target.start = e.target.start + time
            return e
        }
        edits.insert(contentsOf: placed, at: index)
    }

    mutating func insertEmpty(_ range: CMTimeRange) {
        insert([.empty(CMTimeRange(start: .zero, duration: range.duration))], at: range.start, duration: range.duration)
    }

    /// Removes what plays in the range, moving what follows earlier.
    mutating func remove(_ range: CMTimeRange) {
        let range = range.intersection(timeRange)
        guard range.isValid, range.duration > .zero else { return }
        split(at: range.start)
        split(at: range.end)
        edits.removeAll { $0.target.start >= range.start && $0.target.end <= range.end }
        shift(from: range.end, by: .zero - range.duration)
    }

    /// Plays what's in the range over `duration` instead, moving what follows.
    mutating func scale(_ range: CMTimeRange, to duration: CMTime) {
        let range = range.intersection(timeRange)
        guard range.isValid, range.duration > .zero, duration.isNumeric, duration > .zero else { return }
        split(at: range.start)
        split(at: range.end)
        let change = duration - range.duration
        for i in edits.indices {
            let target = edits[i].target
            if target.start >= range.end {
                edits[i].target.start = target.start + change
            } else if target.start >= range.start {
                edits[i].target = CMTimeRange(start: range.start + _scaled(target.start - range.start, duration, range.duration),
                                              duration: _scaled(target.duration, duration, range.duration))
            }
        }
    }

    /// The edits that play in the range, with targets from zero: what inserting it into another track copies.
    func extract(_ range: CMTimeRange) -> [_Edit] {
        var copy = self
        copy.split(at: range.start)
        copy.split(at: range.end)
        return copy.edits.filter { $0.target.start >= range.start && $0.target.end <= range.end }.map { edit in
            var e = edit
            e.target.start = e.target.start - range.start
            return e
        }
    }

    /// Why the segments can't be a track's, if they can't: AVFoundation's rules for `validateSegments(_:)`.
    static func problem(_ edits: [_Edit]) -> AVError? {
        func error(_ code: AVError.Code, _ reason: String) -> AVError {
            AVError(code, userInfo: [NSLocalizedDescriptionKey: "The segments aren't valid", NSLocalizedFailureReasonErrorKey: reason])
        }
        var previousEnd: CMTime?
        for (i, edit) in edits.enumerated() {
            let target = edit.target
            guard target.isValid, target.start.isNumeric, target.duration.isNumeric, target.duration > .zero else {
                return error(.invalidCompositionTrackSegmentDuration, "Segment \(i) has no duration")
            }
            if let source = edit.source {
                guard source.start.isNumeric, source.start >= .zero else {
                    return error(.invalidCompositionTrackSegmentSourceStartTime, "Segment \(i) starts before its source")
                }
                guard source.duration.isNumeric, source.duration > .zero else {
                    return error(.invalidCompositionTrackSegmentSourceDuration, "Segment \(i)'s source has no duration")
                }
            }
            if let end = previousEnd, end != target.start {
                return error(.compositionTrackSegmentsNotContiguous, "Segment \(i) doesn't start where segment \(i - 1) ends")
            }
            previousEnd = target.end
        }
        return nil
    }

    /// The source tracks' descriptions, in order, once each.
    var sources: [_TrackInfo] { edits.compactMap(\.sourceInfo) }
}

/// The edits that inserting `range` of `track` makes: the track's own edits for a composition or movie track (so that
/// compositions nest), else one edit of its media.
func _edits(of track: AVAssetTrack, in range: CMTimeRange) throws -> [_Edit] {
    func failure(_ code: AVError.Code, _ reason: String) -> AVError {
        AVError(code, userInfo: [NSLocalizedDescriptionKey: "The operation could not be completed", NSLocalizedFailureReasonErrorKey: reason])
    }
    guard range.isValid, range.start.isNumeric, range.duration.isNumeric, range.duration > .zero else {
        throw failure(.invalidSourceMedia, "The time range is empty or not numeric")
    }
    if let edited = track as? _EditedTrack {
        let list = edited._editList
        let clipped = range.intersection(list.timeRange)
        guard clipped.isValid, clipped.duration > .zero else { throw failure(.invalidSourceMedia, "The time range is outside the track") }
        return list.extract(clipped)
    }
    let available = track._info.timeRange
    let clipped = available.isValid && available.duration.isNumeric && available.duration > .zero ? range.intersection(available) : range
    guard clipped.isValid, clipped.duration > .zero else { throw failure(.invalidSourceMedia, "The time range is outside the track") }
    guard let url = track.asset?._source else {
        throw failure(.invalidSourceMedia, "The track's asset has no media file or URL")
    }
    return [_Edit(source: clipped, target: CMTimeRange(start: .zero, duration: clipped.duration), url: url, trackID: track.trackID,
                  sourceInfo: track._info)]
}

/// A track made of edits: composition and movie tracks.
protocol _EditedTrack: AVAssetTrack {
    var _editList: _EditList { get }
}

extension _TrackInfo {
    /// The description of a track of edits: its own settings, with the codec and media properties of its first source.
    mutating func adopt(_ list: _EditList) {
        timeRange = list.timeRange
        guard let first = list.sources.first else { return }
        if codec == nil { codec = first.codec }
        if naturalSize == .zero { naturalSize = first.naturalSize }
        if nominalFrameRate == 0 { nominalFrameRate = first.nominalFrameRate }
        if !minFrameDuration.isValid { minFrameDuration = first.minFrameDuration }
        if estimatedDataRate == 0 { estimatedDataRate = first.estimatedDataRate }
        if sampleRate == 0 { sampleRate = first.sampleRate }
        if channelCount == 0 { channelCount = first.channelCount }
        requiresFrameReordering = list.sources.contains { $0.requiresFrameReordering }
        totalSampleDataLength = list.edits.reduce(Int64(0)) { sum, edit in
            guard let info = edit.sourceInfo, let source = edit.source, info.timeRange.duration.isNumeric,
                  info.timeRange.duration > .zero else { return sum }
            return sum + Int64(Double(info.totalSampleDataLength) * source.duration.seconds / info.timeRange.duration.seconds)
        }
    }
}
