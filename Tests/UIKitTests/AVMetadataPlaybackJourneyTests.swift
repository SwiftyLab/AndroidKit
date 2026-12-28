@testable import AVFoundation
import CoreMedia
import Foundation
import Testing

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVMetadataPlaybackJourneyTests {
    @Test func lazyMetadataLoadsOnceAndRetainsItsLocaleAndPosition() async throws {
        let item = AVMutableMetadataItem()
        let language = Locale(identifier: "fr_CA")
        let date = Date(timeIntervalSince1970: 1_600_000_000)
        let second = CMTime(value: 1, timescale: 1)
        item.keySpace = .common
        item.key = "title" as NSString
        item.value = "Original score" as NSString
        item.dataType = "com.apple.metadata.datatype.UTF-8"
        item.extraAttributes = [.info: "Score"]
        item.locale = language
        item.startDate = date
        item.time = second
        item.duration = second
        #expect(item.key as? NSString == "title" && item.identifier == .commonIdentifierTitle)
        #expect(item.value as? NSString == "Original score")
        #expect(item.dataType?.contains("UTF-8") == true && item.extraAttributes?[.info] as? String == "Score")
        #expect(item.locale == language && item.startDate == date && item.time == second && item.duration == second)
        let loaded = AVMetadataItem(propertiesOfMetadataItem: item) { request in
            request.respond(value: "42" as NSString)
        }
        #expect(loaded.statusOfValue(forKey: "value", error: nil) == .unknown)
        await loaded.loadValues(forKeys: ["value"])
        #expect(loaded.statusOfValue(forKey: "value", error: nil) == .loaded)
        let (number, bytes, attributes) = try await loaded.load(.numberValue, .dataValue, .extraAttributes)
        #expect(number?.intValue == 42 && bytes == Data("42".utf8))
        #expect(attributes?[.info] as? String == "Score" && loaded.extraAttributes?[.info] as? String == "Score")
        #expect(loaded.value as? NSString == "42" && loaded.numberValue == number)
        #expect(loaded.time == second && loaded.duration == second && loaded.startDate == date)
        #expect(loaded.locale == language)
        let edited = try #require(loaded.mutableCopy(with: nil) as? AVMutableMetadataItem)
        edited.locale = Locale(identifier: "en_GB")
        edited.value = date as NSDate
        let changed = try await edited.load(.dateValue)
        #expect(changed == date && edited.dateValue == date)
        let matching = AVMetadataItem.metadataItems(from: [edited, loaded], with: language)
        #expect(matching.count == 1 && matching.first === loaded)
        let base = AVMetadataGroup(items: [loaded, edited])
        #expect(base.items.count == 2 && base.classifyingLabel == nil && base.uniqueID == nil)
        let dates = AVDateRangeMetadataGroup(items: base.items, startDate: date, endDate: date.addingTimeInterval(2))
        let fixed = try #require(dates.copy(with: nil) as? AVDateRangeMetadataGroup)
        let draft = try #require(dates.mutableCopy() as? AVMutableDateRangeMetadataGroup)
        draft.startDate = date.addingTimeInterval(1)
        #expect(draft.startDate == date.addingTimeInterval(1) && fixed.startDate == date)
        let timed = AVTimedMetadataGroup(items: [loaded], timeRange: CMTimeRange(start: second, duration: second))
        let translated = try #require(timed.mutableCopy(with: nil) as? AVMutableTimedMetadataGroup)
        translated.items = [edited]
        #expect(translated.items.first === edited && timed.items.first === loaded && timed.timeRange == translated.timeRange)
    }

    private func seekWithoutCallbacks(_ item: AVPlayerItem, date: Date) {
        item.seek(to: .zero)
        item.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        #expect(!item.seek(to: date))
    }

    @Test func detachedItemsPreservePreloadKeysAndRejectAllSeekModes() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset, automaticallyLoadedAssetKeys: [.duration, .tracks])
        let copy = try #require(item.copy() as? AVPlayerItem)
        let alternative = try #require(item.copy(with: nil) as? AVPlayerItem)
        #expect(copy.asset === asset && alternative.template === item)
        #expect(copy.automaticallyLoadedAssetKeys == ["duration", "tracks"] && alternative.automaticallyLoadedAssetKeys == copy.automaticallyLoadedAssetKeys)
        #expect(!item.recommendedTimeOffsetFromLive.isValid && item.interstitialEventIdentifier == nil)
        #expect(!item.canPlayFastReverse && !item.canPlaySlowReverse && !item.canPlayReverse)
        #expect(!item.canPlayFastForward && !item.canPlaySlowForward)
        #expect(!item.canStepForward && !item.canStepBackward && item.tracks.isEmpty)
        #expect(item.seekableTimeRanges.isEmpty && item.loadedTimeRanges.isEmpty && AVPlayerItemTrack().assetTrack == nil)
        let date = Date(timeIntervalSince1970: 100)
        seekWithoutCallbacks(item, date: date)
        let second = CMTime(value: 1, timescale: 1)
        let direct = await item.seek(to: second)
        let exact = await item.seek(to: second, toleranceBefore: .zero, toleranceAfter: .zero)
        let byDate = await item.seek(to: date)
        let requested: Bool = await withCheckedContinuation { done in
            _ = item.seek(to: date) { done.resume(returning: $0) }
        }
        #expect(!direct && !exact && !byDate && !requested)
        item.step(byCount: 3)
        item.cancelPendingSeeks()
        #expect(item.currentTime() == .zero && item.currentDate() == nil)
        let empty = AVFragmentedAssetMinder()
        #expect(empty.assets.isEmpty)
        let movie = AVFragmentedMovie(url: url)
        let added = AVFragmentedMovie(url: url)
        let minder = AVFragmentedMovieMinder(movie: movie, mindingInterval: 120)
        minder.add(added)
        minder.add(added)
        #expect(minder.movies.count == 2 && minder.movies.last === added)
        minder.remove(added)
        minder.remove(movie)
        #expect(minder.movies.isEmpty)
    }

    @Test func playbackDiagnosticsKeepOneSessionThroughFailureAndSnapshotEarlierEvents() async throws {
        let url = URL(fileURLWithPath: "/fixture.mp4")
        let item = AVPlayerItem(url: url)
        _ = item._log.loading(uri: url.absoluteString, isLocal: true, isStream: false, offset: 2, bitRates: (800000, 64000))
        item._log.prepared(isLive: false)
        item._log.playing(true)
        item._log.sought()
        item._log.stalled()
        item._log.playing(false)
        let snapshot: AVPlayerItemAccessLog? = await withCheckedContinuation { done in
            item.fetchAccessLog { done.resume(returning: $0) }
        }
        let access = try #require(snapshot?.copy(with: nil) as? AVPlayerItemAccessLog)
        _ = item._log.failed(uri: url.absoluteString, what: 1, extra: -1004, comment: "Media unavailable")
        item._log.ended()
        let failures: AVPlayerItemErrorLog? = await withCheckedContinuation { done in
            item.fetchErrorLog { done.resume(returning: $0) }
        }
        let errors = try #require(failures?.copy(with: nil) as? AVPlayerItemErrorLog)
        let event = try #require(access.events.first)
        #expect(event.playbackStartDate != nil && event.playbackStartOffset == 2)
        #expect(event.serverAddress == nil && event.numberOfServerAddressChanges == 0 && event.mediaRequestsWWAN == 0)
        #expect(event.numberOfStalls == 1 && event.numberOfMediaRequests == 1)
        #expect(event.durationWatched >= 0 && event.startupTime >= 0)
        #expect(event.indicatedBitrate == 864000 && event.indicatedAverageBitrate == event.averageVideoBitrate + event.averageAudioBitrate)
        #expect(event.segmentsDownloadedDuration < 0 && event.numberOfBytesTransferred < 0 && event.transferDuration < 0)
        #expect(event.observedBitrate < 0 && event.downloadOverdue == 0 && event.switchBitrate < 0)
        #expect(event.observedMinBitrate < 0 && event.observedMaxBitrate < 0 && event.observedBitrateStandardDeviation < 0)
        let failure = try #require(errors.events.first?.copy(with: nil) as? AVPlayerItemErrorLogEvent)
        #expect(failure.playbackSessionID == event.playbackSessionID && failure.date != nil && failure.uri == event.uri)
        #expect(failure.serverAddress == nil && failure.allHTTPResponseHeaderFields == nil)
        #expect(failure.errorDomain == "android.media.MediaPlayer" && failure.errorComment == "Media unavailable")
        #expect(errors.extendedLogDataStringEncoding == access.extendedLogDataStringEncoding)
        let data = try #require(errors.extendedLogData())
        let text = try #require(String(data: data, encoding: String.Encoding(rawValue: errors.extendedLogDataStringEncoding)))
        #expect(text.contains("-1004") && text.contains("\"Media unavailable\""))
    }
}
}
