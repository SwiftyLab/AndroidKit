[AndroidKit](../../README.md) / [Other frameworks](README.md)

# Core Media, AVFoundation and AVKit

Times and sample buffers, playback over `MediaPlayer`, camera capture over Camera2, audio over AAudio, and
`AVPlayerViewController`.

On this page:

- [Core Media](#core-media)
- [AVFoundation](#avfoundation)
- [AVKit](#avkit)

## Core Media

Core Media is pure Swift over Foundation, so it behaves the same on Android and on hosts.

<details>
<summary>More about Core Media</summary>

- **Times.** `CMTime` (values over a timescale, with the invalid, indefinite and infinite flags), its arithmetic,
  comparison, rounding and conversion functions (`CMTimeAdd`, `CMTimeCompare`, `CMTimeConvertScale` and the rest),
  `CMTimeRange`, `CMTimeMapping`, clamping and folding into ranges, mapping between ranges, the dictionary forms
  (`CMTimeCopyAsDictionary` and the `MakeFromDictionary` functions) and the descriptions. Times compare exactly
  across timescales, and equal times hash equally.
- **Format descriptions.** `CMFormatDescription` with its media type, subtype and extensions (the typed
  `Extensions` collection and the `kCMFormatDescriptionExtension_…` keys), video dimensions, presentation
  dimensions (pixel aspect ratio and clean aperture), equality that can ignore extension keys, time code and text
  descriptions, and H.264 and HEVC descriptions made from parameter sets, whose picture size is read from the
  sequence parameter set.
- **Block buffers.** `CMBlockBuffer` as a list of pieces over memory blocks: blocks allocated on first use, memory
  handed over with a deallocator or a `CMBlockBufferCustomBlockSource`, references to other buffers (which share
  their memory), contiguous copies, and the copy, replace, fill and access functions.
- **Sample buffers.** `CMSampleBuffer` with its data buffer, format description, timing and size entries (one entry
  stands for every sample), data readiness (the make-data-ready handler, tracking another buffer and the
  `dataBecameReady` and `dataFailed` notifications), invalidation, copies with new timing or for a range of
  samples, single-sample buffers, output times from the trim and speed attachments, and per-sample attachments.
  Attachments (`CMSetAttachment`, `CMPropagateAttachments`, the `attachments` view) work on block buffers, sample
  buffers, clocks and timebases.
- **Clocks and timebases.** `CMClock.hostTimeClock` (the device's uptime clock), `CMTimebase` over a clock or
  another timebase, with time, rate and anchors, `effectiveRateChanged` and `timeJumped` notifications, and timers
  (`Timer` and `DispatchSourceTimer`) whose next fire date follows the timebase; `CMSyncConvertTime` and the other
  `CMSync` functions.
- **Queues.** `CMBufferQueue` (unsorted or sorted by output time, with triggers, end of data and validation),
  `CMSimpleQueue` and `CMMemoryPool`.
- **Constants.** The error codes, media types, codec and pixel types, and string keys have their iOS values.
- **Core Audio types.** `AudioStreamBasicDescription`, `AudioStreamPacketDescription`, `AudioBuffer`,
  `AudioBufferList` with `UnsafeMutableAudioBufferListPointer`, `AudioChannelLayout` and its descriptions, bitmaps
  and tags (`AudioChannelLayoutTag_GetNumberOfChannels`), `AudioTimeStamp`, `SMPTETime`, and the `kAudioFormat…`,
  format flag, channel label, layout tag and error constants, with iOS's values (iOS has them in CoreAudioTypes).
- **Audio.** Audio format descriptions (`CMAudioFormatDescriptionCreate`, the stream description, channel layout,
  magic cookie and format list, and equality that compares them), audio sample buffers with packet descriptions
  (timing from the frames per packet), copying linear PCM into an `AudioBufferList`, the buffer list of a sample
  buffer's data (`withAudioBufferList`) and making a data buffer from one.
- **Sample properties.** `CMSampleBuffer.SampleAttachments` (typed sync, dependency, display and HEVC attachments over
  the attachment dictionary), `HEVCTemporalInfo`, `SampleProperties`, `SamplePropertiesCollection` and the
  `SizePerSample` and `TimingPerSample` forms.
- **Tags and tagged buffers.** `CMTag` and `CMTypedTag` with their categories (media type, track, channel, video
  layer, pixel format, packing, projection and stereo view), tag searches over sequences, `CMTaggedBuffer`,
  `CMTaggedDynamicBuffer` and tagged buffer group format descriptions (`matchesTaggedBufferGroup` ignores the
  order of tags and buffers).
- **Ready sample buffers and data block buffers.** `CMReadySampleBuffer` for data, sample references, markers,
  tagged buffers and dynamic content, with its typed timing, sample properties, splitting and attachments;
  `CMReadOnlyDataBlockBuffer` (a collection of bytes whose slices keep their indices), the noncopyable
  `CMMutableDataBlockBuffer` with its regions, block sources and memory pool, and `CMCustomNotificationInfo`.
- **Metadata.** Identifiers from key spaces and keys and back, the data type registry with the base and
  QuickTime types, and boxed metadata format descriptions from keys, specifications or by merging.
- **Sample descriptions.** Image, sound (versions 0, 1 and 2, and ISO sample entries), 3GPP text, time code,
  closed caption and boxed metadata descriptions to and from the big-endian bytes movie and MP4 files store, and
  the `CMSwap…` functions that swap their fixed fields.
- **More format values.** `ContentColorVolume`, the camera calibration lens collection, `appleLog2`,
  `CMAudioFormatDescriptionCreateSummary` and `CMTextFormatDescriptionGetFontName`.

</details>

<details>
<summary>Limits (12 items)</summary>

- **No decoding.** Format descriptions and sample buffers carry media; nothing in Core Media decodes or plays it.
- **No image buffers.** The `CVImageBuffer` and `CVPixelBuffer` API waits for Core Video types and isn't there:
  sample buffers' image buffers, `CMTaggedBuffer.Buffer.pixelBuffer` and `CMReadySampleBuffer`'s pixel buffer
  content, the `CVAttachment`-based attachment typealiases and the raw attachment values of `CMTime`,
  `CMTimeRange` and the other attachment types, and `CMSampleBufferAttachmentKeyDefinitions`. An audio
  description's format list has one entry, its own format: there are no layered (HE-AAC) formats.
- **No `simd_float3x3`.** `CMCameraIntrinsicMatrix.matrix` and the camera calibration's `intrinsicMatrix` (and the
  calibration initializer that takes one) aren't there; a calibration is made from its dictionary, which keeps the
  matrix's 48 bytes.
- **Multi-layer video.** `CMFormatDescription.tagCollections` is a generated stub: iOS reads the tag collections of
  multi-layer HEVC from its configuration, which isn't parsed here. `audioChannelLayout` (a
  `ManagedAudioChannelLayout`) isn't there.
- **Not yet ported:** timebase timers on `CFRunLoopTimer`, which needs Core Foundation run loop types; `Timer` and
  dispatch source timers (also through `CMTimebaseAddTimerDispatchSource`, which takes a `DispatchSource`) work.
- **Clocks.** The host time clock is the device's uptime clock. `CMAudioClockCreate` makes a clock that runs with
  it, as Android doesn't hand out the audio output's own clock, and reports that it might drift from other clocks
  as an audio clock may. Epochs are kept and compared, but nothing produces one.
- **References.** `init(referencing:)` on block buffers, queues, clocks and timebases makes another object for the
  same buffer, queue, clock or timebase: it shares the state, compares equal, and a timebase's notifications are
  posted for each of them; `===` tells them apart. On format descriptions and sample buffers it makes an equal
  copy.
- **Metadata identifiers.** Keys that are strings are percent-escaped from UTF-8, where iOS uses Mac Roman for
  characters outside ASCII.
- **Sample descriptions.** Descriptions are written with the fields their layouts publish and the extensions
  CoreMedia keeps; the colour, pixel aspect and field atoms iOS adds for some extensions aren't written (atoms in
  `SampleDescriptionExtensionAtoms` are). QuickTime text (`'text'`) descriptions aren't written, as on iOS without
  their extensions. Magic cookies go in a `'wave'` atom (QuickTime) or an `'esds'` box (AAC in ISO files). Metadata
  key entries keep their key, data type and language; other parts of a key entry aren't written.
- **Buffer queue handlers.** `CMBufferQueueCreateWithHandlers` takes a pointer to a `CMBufferQueue.Handlers` value,
  as blocks can't be in a C structure here.
- **Data block buffers.** A slice of a read-only buffer's regions is clipped to the slice, and
  `withContiguousStorageIfAvailable` hands out the storage whenever the bytes are contiguous.
- **Equality by content.** Format descriptions are equal when their values are, as on iOS.

</details>

## AVFoundation

Playback over `MediaPlayer`, camera capture over Camera2, audio over AAudio and the media NDK, and speech synthesis.

<details>
<summary>More about AVFoundation</summary>

Video and audio playback through Android's `MediaPlayer`: `AVPlayer`, `AVPlayerItem`, `AVURLAsset` (with
`AVURLAssetHTTPHeaderFieldsKey`) and `AVPlayerLayer`. The player reports `status`, `timeControlStatus`, `rate` and
the item's `status`, `duration`, `presentationSize` and buffering flags through block-based key-value observation
(`observe(\.timeControlStatus, options:)`, returning an `NSKeyValueObservation`), posts
`didPlayToEndTimeNotification` and `failedToPlayToEndTimeNotification`, seeks with tolerances and completion
handlers, follows `actionAtItemEnd`, and runs periodic time observers. Seeks are made one at a time: one asked
for while another is under way waits for it, replacing any already waiting, and only the latest one's completion
gets `true`. A player showing video pauses when the app goes to the background unless its
`audiovisualBackgroundPlaybackPolicy` is `.continuesIfPossible`; sound-only items keep playing. An `AVPlayerLayer` (a view's `layerClass`,
or a sublayer) shows the video in a `TextureView` that AndroidKit keeps over the layer's place on screen, scaled per
`videoGravity`, and hidden while the layer isn't in a window, is hidden or is covered by a presented view
controller. `AVCaptureDevice.authorizationStatus(for:)` and `requestAccess(for:)` ask for the camera and
microphone; `AVAudioSession` keeps its category, mode and options, lists Android's audio devices as its routes
(`currentRoute`, `availableInputs`, `AVAudioSessionPortDescription` with iOS's port types) and posts
`routeChangeNotification` when a device comes or goes, and `overrideOutputAudioPort(.speaker)` moves call audio to
the speaker; `AVMakeRect` fits an aspect ratio.

Assets, tracks and metadata load through iOS's async API: `load(.duration, .tracks)` (one or several properties),
`status(of:)`, `loadTracks(withMediaType:)`, `loadMetadata(for:)` and the completion-handler and deprecated
synchronous forms. AVFoundation reads MP4, M4A, M4V and QuickTime files itself (movie and track headers, sample
tables for sizes, frame rates, data rates and languages, and QuickTime `mdta`, iTunes `ilst` and user-data
metadata); other files and network URLs are read on Android by `MediaExtractor` and `MediaMetadataRetriever`
through AndroidKit's `AssetBridge` Java helper. `AVMetadataItem` (with `AVMutableMetadataItem`, identifiers,
keys, key spaces and common keys that map as on iOS, filtering by identifier, language and `forSharing()`, and
lazily loaded values), `AVTimedMetadataGroup`, and the `AVFileType`, `AVMediaCharacteristic`, `AVMetadataKey`,
`AVMetadataIdentifier`, `AVVideoCodecType` and settings-key constants have iOS's values. `AVError` has iOS's codes
and user-info accessors, and matches in `catch AVError.fileAlreadyExists`. `AVQueuePlayer` plays its items in
turn, `AVPlayerLooper` loops an item (or a time range of it) with copies of it, and `addBoundaryTimeObserver`
calls its block as playback crosses its times. `AVAssetImageGenerator` makes frames with
`MediaMetadataRetriever` (scaled to `maximumSize`, at the closest frame when both tolerances are zero and at a
sync frame otherwise), through `image(at:)`, `images(for:)` and the callback forms. `AVAssetExportSession` copies
an asset's samples into a new MP4 or M4A file with `MediaExtractor` and `MediaMuxer`, trimmed to `timeRange`, with
`export(to:as:)`, `states(updateInterval:)` and the older `exportAsynchronously`. `NSValue(time:)`,
`NSValue(timeRange:)` and `NSCoder`'s `encode(_:forKey:)` and `decodeTime(forKey:)` box times.

Editing is plain Swift over the same asset model. `AVMutableComposition` and `AVMutableCompositionTrack` insert
time ranges of other tracks (or whole assets, into tracks of the same media type), empty ranges, and remove and
scale ranges, keeping iOS's segments (`AVCompositionTrackSegment`, with `validateSegments(_:)` and settable
`segments`); a composition track inserted into another copies its segments, so compositions nest. `AVMovie` reads a
movie from a file or from data, `AVMutableMovie` and `AVMutableMovieTrack` edit one the same way and keep their
settings (rate, volume, transform, time scale, metadata, layers, apertures, track associations and `isModified`),
and `AVFragmentedMovie`, `AVFragmentedAsset` and their minders re-read a growing file every `mindingInterval`. Every
track has `segments`, `segment(forTrackTime:)`, `samplePresentationTime(forTrackTime:)` and `formatDescriptions` (a
`CMFormatDescription` of its codec and size). `AVAssetExportSession` writes a composition or edited movie that is a
trim (each enabled track plays the same stretch of one file) by copying that stretch.

Samples are read and written in Swift. AndroidKit reads the sample tables of MP4 and QuickTime files (`stsd`,
`stts`, `ctts`, `stss`, `sdtp`, chunk offsets and edit lists) and the sound data of WAVE, AIFF and CAF files, and
for other local files uses `MediaExtractor`. `AVAssetReader` reads an asset's or a composition's tracks (over the
reader's `timeRange`, or in ranges with `reset(forReadingTimeRanges:)`): `AVAssetReaderTrackOutput` hands out the
samples as stored, or decodes audio to linear PCM in the settings' layout (linear PCM in Swift, other audio with
`MediaCodec`), `AVAssetReaderAudioMixOutput` mixes tracks with the audio mix's volume ramps,
`AVAssetReaderSampleReferenceOutput` gives each sample's file and offset, and the metadata and caption adaptors
and iOS 26's `outputProvider` forms read timed metadata groups and 3GPP text captions. `AVAssetWriter` writes MP4,
M4V, M4A, 3GP, QuickTime, WAVE, AIFF and CAF files: samples appended without settings are stored as they are (with
their timing, sync and dependency flags, and edit lists for the session's start and end), linear PCM is converted
to the settings' layout and sample rate, and AAC is encoded with `MediaCodec`, with the encoder's priming and
padding left out of the track's time as iOS does (an edit list, or in M4A files an iTunes `iTunSMPB` entry, which the
reader also honors: durations and time ranges are the frames written, and the packets carry trim attachments); inputs keep their language, size,
transform, volume, alternate groups, track associations and metadata, the writer's `metadata` becomes the movie's
iTunes or QuickTime metadata, `shouldOptimizeForNetworkUse` puts the header first, and the metadata and caption
adaptors write boxed timed metadata and 3GPP text. `AVSampleCursor` steps through a track's samples in decode or
presentation order (with sync, dependency, chunk and storage information), and `AVSampleBufferGenerator` reads the
samples a request points at. `AVOutputSettingsAssistant` gives H.264, HEVC and AAC settings for a preset and source.

Media selection, streams and downloads are Swift too. `AVMediaSelectionGroup` and `AVMediaSelectionOption` come
from an HLS stream's `EXT-X-MEDIA` renditions (audio, subtitles and closed captions) or a file's audio and text
tracks (grouped by alternate group, as iOS does), with `loadMediaSelectionGroup(for:)`, `preferredMediaSelection`,
`allMediaSelections`, the group's filtering and locale functions, and `AVMutableMediaSelection`. An item's
`select(_:in:)`, `selectMediaOptionAutomatically(in:)` and `currentMediaSelection` choose among them, the player's
`setMediaSelectionCriteria(_:forMediaCharacteristic:)` steers automatic choices, and the chosen audio track of a
file is switched in `MediaPlayer` (`selectTrack`). `AVURLAsset`'s `variants` (`AVAssetVariant` with its video and
audio attributes) come from the multivariant playlist's `EXT-X-STREAM-INF` lines, and `AVAssetVariantQualifier`'s
predicates pick among them. `AVAssetPlaybackAssistant` reads stereo and projected video from `REQ-VIDEO-LAYOUT`.
`AVAssetDownloadURLSession` downloads an on-demand stream over `URLSession`: `makeAssetDownloadTask` (with a
configuration, or the older forms) picks a variant by its qualifiers, fetches its segments and the chosen
renditions' segments, decrypts AES-128 segments, and writes a `.movpkg` folder in Application Support that
`AVURLAsset(url:)` opens and plays offline (`assetCache.isPlayableOffline`); the delegate gets iOS's callbacks
(`willDownloadTo`, `willDownloadVariants`, `didResolve`, `didLoad` per segment, `didFinishDownloadingTo` and
`didCompleteWithError`, or the aggregate forms for an `AVAggregateAssetDownloadTask`), the task's `progress` rises
per segment to 1 (announced, so `observe(\.fractionCompleted)` hears it), and tasks suspend, resume and cancel. `AVAssetDownloadStorageManager` keeps each
download's priority and expiration date and deletes expired downloads. An item's `accessLog()` and `errorLog()`
(and their fetch forms) record its loads, startup time, stalls, seeks, watched time and failures, with
`extendedLogData()` in the W3C extended log format, and `newAccessLogEntryNotification`,
`newErrorLogEntryNotification` and `playbackStalledNotification` are posted. `AVDateRangeMetadataGroup` and its
mutable form keep their items and dates.

`AVVideoComposition` (and its mutable form, `Configuration`, `videoComposition(withPropertiesOf:)` and its
validation with `AVVideoCompositionValidationHandling`), `AVVideoCompositionInstruction` and
`AVVideoCompositionLayerInstruction` keep iOS's values and ramps (a value set at a time holds until the next ramp;
`getOpacityRamp(for:...)` and the other getters answer as iOS's do before, inside and after the ramps).
`AVAssetImageGenerator` draws its frames through a composition's instructions: background color, layer order,
transforms, opacity and crop rectangles, at `renderSize` and `renderScale`.

Permissions are not determined until the app has asked, and denied once Android has refused them (Android doesn't
say whether it asked, so AndroidKit remembers it in `UserDefaults`). The app's manifest needs the permissions it
asks for: `CAMERA`, `RECORD_AUDIO`, and for the photo library `READ_MEDIA_IMAGES` and `READ_MEDIA_VIDEO` (Android
13 and later), `READ_MEDIA_VISUAL_USER_SELECTED` (14 and later, for limited access) and `READ_EXTERNAL_STORAGE`
with `android:maxSdkVersion="32"`; playing from the network needs `INTERNET`. Without the Java helpers, or on hosts,
the player fails its items and the permissions are restricted.

Capture runs on Android's Camera2 through AndroidKit's `CaptureBridge` Java helper. `AVCaptureDevice` lists the
cameras `CameraManager` has (and the microphone), with `DiscoverySession`, `default(for:)` and
`default(_:for:position:)`; the device type comes from the lens's equivalent focal length and its physical cameras.
Each device reports its formats (one per recording size up to 4K), zoom range, focus, exposure bias, ISO and exposure
time ranges, flash, torch levels and stabilization, and takes `torchMode` and `setTorchModeOn(level:)` (also while no
session runs), `videoZoomFactor` and `ramp(toVideoZoomFactor:withRate:)`, focus and exposure modes with points of
interest, and `setExposureTargetBias`. An `AVCaptureSession` with an `AVCaptureDeviceInput` streams the camera at
about its `sessionPreset`'s size and posts `didStartRunningNotification`, `runtimeErrorNotification`, and
`wasInterruptedNotification` when another app takes the camera or the app goes to the background (it resumes on the
way back). `AVCaptureVideoPreviewLayer` shows the stream like `AVPlayerLayer` shows video, per `videoGravity`, and
converts between layer points and points of interest. `AVCapturePhotoOutput` takes JPEG photos (with flash off, on or
auto) and calls the capture delegate in iOS's order; `AVCaptureMovieFileOutput` records MPEG-4 movies (H.264, with
AAC sound when the session has a microphone input) and can pause, resume and stop at `maxRecordedDuration` or
`maxRecordedFileSize`. `AVCaptureDevice.RotationCoordinator` gives the preview and capture rotation from the
interface orientation. Without the Java helper, or on hosts, there are no cameras.

Cameras with Camera2's manual sensor capability take `setExposureModeCustom(duration:iso:)` and
`setFocusModeLocked(lensPosition:)` (the lens position is a share of the closest focus distance, 0 closest and 1
infinity), and those with its manual post-processing capability take `setWhiteBalanceModeLocked(with:)` gains;
locked white balance is Camera2's auto white balance lock (`CONTROL_AWB_LOCK`), and locked gains are Camera2's
colour correction gains with its identity transform. As on iOS the settings need `lockForConfiguration()`, and the
one-shot modes (`.autoFocus`, `.autoExpose`, `.autoWhiteBalance`) run until the camera settles and then become
`.locked`. `grayWorldDeviceWhiteBalanceGains` are estimated from the preview's colours while white balance is locked,
and `temperatureAndTintValues(for:)`, `deviceWhiteBalanceGains(for:)` and the chromaticity conversions are plain
maths over the sRGB primaries and the Planckian locus. `setExposureModeCustom(lensAperture:duration:iso:)` picks one
of the lens's apertures (Camera2's `LENS_APERTURE`), and `extrinsicMatrix(from:to:)` comes from the lenses' poses. The
completion handlers get the timestamp of the first capture result after the change. `exposureDuration`, `iso`, `lensPosition`, `lensAperture`,
`deviceWhiteBalanceGains` and `isAdjustingFocus`, `isAdjustingExposure` and `isAdjustingWhiteBalance` follow the
camera's capture results (about ten times a second). `activeVideoMinFrameDuration` and
`activeVideoMaxFrameDuration` set the auto-exposure's frame rate range (`CONTROL_AE_TARGET_FPS_RANGE`, and a movie's
frame rate), from the format's `videoSupportedFrameRateRanges`; choosing `activeFormat` puts the session at
`.inputPriority` and resets them, and a device input's `activeLockedVideoFrameDuration` holds one of the camera's fixed
rates. `AVCapturePhotoBracketSettings` takes one photo per manual or auto exposure bracket, one after another, and a
movie output's location `metadata` item is written into the MP4. The older `AVCaptureStillImageOutput` takes the same
JPEG stills (and brackets) as sample buffers. A format's `supportedMaxPhotoDimensions` are the camera's JPEG sizes of its shape,
and the photo output's `maxPhotoDimensions` picks the photo size (the largest by default). `AVCaptureAudioDataOutput`
hands the microphone's audio (16-bit mono linear PCM, through AAudio) to its delegate as `CMSampleBuffer`s on its
queue, and meters it into its connection's `AVCaptureAudioChannel`. `AVExternalStorageDevice` lists removable
volumes (SD cards and USB drives, from `StorageManager`) with their sizes, and `nextAvailableURLs(withPathExtensions:)`
names new files in the `DCIM` folder of the app's own folder on the volume, which needs no permission.

Captions (`AVCaption` and its styles, `AVCaptionRegion`, `AVCaptionGrouper`, `AVCaptionRenderer` drawing through
UIKit text, the conversion validator and conformer), `AVCaptureTimecode` with its frame-count and clock sources, and
`AVAudioMix` with volume ramps are plain Swift.

Audio (iOS's AVFAudio, which AVFoundation re-exports) is Swift over Android's AAudio and media NDK:

- **Formats and buffers.** `AVAudioFormat` (common formats, stream descriptions, settings dictionaries, channel
  layouts, format descriptions), `AVAudioChannelLayout`, `AVAudioPCMBuffer` (float, 16-bit and 32-bit, interleaved
  or not), `AVAudioCompressedBuffer` and `AVAudioTime` (host time is the monotonic clock in nanoseconds).
- **Files.** `AVAudioFile` reads and writes linear PCM WAVE, AIFF, AIFC and CAF files itself, converting to and from
  the processing format, with `framePosition` seeking. Other files (MP3, AAC, FLAC, Ogg and whatever else the device
  decodes) are decoded on Android with `MediaExtractor` and `MediaCodec` when they are opened; writing AAC (`.m4a`,
  `.mp4` or `.aac`) encodes with `MediaCodec` and `MediaMuxer`.
- **Engine.** `AVAudioEngine` with its input, output and main mixer nodes, `AVAudioPlayerNode` (buffers, files and
  segments, looping and interrupting options, completion callback types, `play(at:)`, `playerTime(forNodeTime:)`),
  `AVAudioMixerNode` (volume and pan per input, sample rate and channel conversion), `AVAudioSourceNode`,
  `AVAudioSinkNode`, taps (`installTap(onBus:bufferSize:format:block:)`), connection points, and manual rendering
  (offline and realtime, `renderOffline(_:to:)`, `manualRenderingBlock`, input from a block). The output and input
  run on AAudio streams (float PCM, low-latency, shared); the input node's voice processing uses AAudio's voice
  communication preset.
- **Effects.** `AVAudioUnitEQ` (its bands' filter types, frequency, bandwidth, gain and bypass, and global gain),
  `AVAudioUnitReverb` and `AVAudioUnitDistortion` (with their factory presets and wet and dry mix),
  `AVAudioUnitDelay`, `AVAudioUnitVarispeed` and `AVAudioUnitTimePitch` are digital signal processing written in
  Swift (biquad filters, a comb and all-pass reverb, a delay line, resampling and overlap-add), rendered in the
  engine's graph.
- **Converter.** `AVAudioConverter` converts linear PCM between sample formats, channel counts (with `channelMap`
  and `downmix`), interleaving and, through `convert(to:error:withInputFrom:)`, sample rates (a windowed sinc
  resampler whose length follows `sampleRateConverterQuality`).
- **Sample buffers.** `AVSampleBufferAudioRenderer` plays linear PCM `CMSampleBuffer`s on an AAudio stream at the
  times of its timebase, with `volume`, `isMuted`, flushing and `requestMediaDataWhenReady(on:using:)`, and
  `AVSampleBufferRenderSynchronizer` drives its renderers' shared timebase (rate, time, periodic and boundary time
  observers, `delaysRateChangeUntilHasSufficientMediaData`).
- **Players and recorders.** `AVAudioPlayer` (files or data, looping, volume, fades, pan, rate with `enableRate`,
  metering, `play(atTime:)`, `channelAssignments`, delegate) and `AVAudioRecorder` (PCM files or AAC, timed recording, pause, metering).
- **Speech.** `AVSpeechSynthesizer` speaks `AVSpeechUtterance`s with Android's `TextToSpeech` through AndroidKit's
  `SpeechBridge` Java helper: its own queue, pre and post delays, rate, pitch, volume and voice, the delegate's
  start, finish, pause, continue, cancel and word-range callbacks, pausing and stopping at once or at the next word,
  and `write(_:toBufferCallback:)` into PCM buffers. `AVSpeechSynthesisVoice` lists the engine's installed voices
  (identifiers are Android's voice names; `speechVoices()` is empty until the engine has started, and
  `availableVoicesDidChangeNotification` is posted when it has). The app's manifest needs a `<queries>` entry for
  the `android.intent.action.TTS_SERVICE` intent on Android 11 and later.

</details>

<details>
<summary>Limits (23 items)</summary>

- **Video sits over UIKit.** The video is an Android view above AndroidKit's surface, so UIKit content can't be
  drawn over it, it isn't clipped by its superviews or rounded corners, it doesn't animate with layer animations
  (it follows the layer's frame about every 50 ms), and it doesn't appear in snapshots.
- **Compositions and movies are timelines.** They answer for their tracks, segments, durations and formats, but
  only a trim (one stretch of one local file) exports, and players play URL assets only. `AVMutableMovie` keeps
  its segments as references to the source files: `copySampleData` is ignored, `append(_:)` adds no samples, and
  movie headers aren't written. No content keys.
  `seek(to: Date)` does nothing and `currentDate()` is nil.
- **Reading and writing video needs Core Video.** AndroidKit has no `CVPixelBuffer` yet, so video is read and
  written only as stored samples: a track output with video settings, `AVAssetReaderVideoCompositionOutput` and a
  writer input with video settings fail with `AVError.decoderNotFound` or `.encoderNotFound`, and the pixel buffer
  adaptors and receivers aren't there. The writer makes one pass (`canPerformMultiplePasses` is false), writes no
  movie fragments or segments (`movieFragmentInterval` is kept but unused; `init(contentType:)` isn't there), and
  interleaves a chunk per append. The AAC priming written is the delay Android's encoder reports, or 2048 frames
  (its software encoder's) when it doesn't say; iOS's encoder primes 2112. A sample cursor's linear PCM sample is a stored run of frames, not one frame.
- **Video compositions draw stills only.** Only `AVAssetImageGenerator` applies one, from the first video track's
  frame; an export with a composition and a preset that copies samples (all of Android's) fails with
  `AVError.invalidVideoComposition`, and a player item's `videoComposition` isn't applied by `MediaPlayer`. Custom
  compositors (`customVideoCompositorClass`) and Core Image filter handlers aren't run: the image generator fails
  with `AVError.operationNotSupportedForAsset` for them, and the animation tool isn't drawn.
- **Media selection on the player.** Choosing an audio option switches `MediaPlayer`'s track for local and
  progressive files (it matches the option to the n-th audio track `MediaPlayer` reports); a stream's renditions
  are listed and chosen but `MediaPlayer` keeps playing the rendition it picked. A chosen subtitle track is
  selected in `MediaPlayer`, but its text isn't drawn over the video. Variants report no audio sample rates (HLS
  playlists don't carry them), so the sample-rate predicates match nothing.
- **Stream downloads.** Only on-demand playlists download (a live playlist fails the task); segments are joined
  into one file per variant and rendition, only AES-128 encryption (with keys at plain URLs) is decrypted, and
  SAMPLE-AES and FairPlay content fail. A download doesn't survive the app's process: there's no background
  `URLSession` on Android, so an unfinished task is lost when the app exits. Downloaded renditions are kept beside
  the media but an offline asset plays the main media file. The storage manager deletes expired downloads when it's
  first used, not while the app is closed.
- **Logs.** Access log values Android doesn't report (bytes transferred, dropped frames, observed bit rates,
  server addresses) are -1 or nil, as iOS writes unknown values. iOS's `accessLog` and `errorLog` async properties
  can't be declared in Swift beside the methods of the same names, so there are only the methods and
  `fetchAccessLog(completionHandler:)` and `fetchErrorLog(completionHandler:)`.
- **Typed track lists.** iOS's `AVComposition.tracks` is `[AVCompositionTrack]` (and `AVMutableComposition`'s
  `[AVMutableCompositionTrack]`, `AVMovie`'s `[AVMovieTrack]` and so on), which Swift can't declare as an override
  of `AVAsset.tracks`. AndroidKit gives these types their own `tracks`, `tracks(withMediaType:)`,
  `loadTracks(withMediaType:)` and (for composition tracks) `segments` in extensions, so code that names the
  composition or movie type gets iOS's types; through an `AVAsset` or `AVAssetTrack` reference they're the base
  types, holding the same objects.
- **Asset reading.** Without the Java helper (or on hosts), only MP4 and QuickTime files on disk are read; other
  files fail with `AVError.fileFormatNotRecognized`. `MediaExtractor` doesn't give movie-level transforms, sample
  dependencies or exact sample counts, so network assets report what it does (rotation becomes the video track's
  `preferredTransform`).
- **Export copies samples.** Only `AVAssetExportPresetPassthrough`, `AVAssetExportPresetHighestQuality` (which
  copies too) and `AVAssetExportPresetAppleM4A` (audio only) exist: there's no re-encoding, so other presets make
  no session. Output is MP4, M4V, M4A or 3GPP; `metadata`, `audioMix`, `fileLengthLimit` and resumable exports
  aren't applied, and the estimates come from the asset's data rate.
- **Image generation** decodes one frame at a time on a background queue; `apertureMode` and `dynamicRangePolicy`
  are stored only, and so is `appliesPreferredTrackTransform`: whether a rotated video's frame comes out upright is
  up to the device's `MediaMetadataRetriever`.
- **Not on Android at all:** coordinated playback (`AVPlaybackCoordinator`, `AVPlayer.playbackCoordinator` and the
  rest of SharePlay's playback API), `AVExternalSyncDevice` camera accessories, AirPlay's
  `externalPlaybackVideoGravity`, caption previews and FairPlay Streaming key responses
  (`AVContentKeyResponse(fairPlayStreamingKeyResponseData:)`; Android's DRM is Widevine) are marked unavailable.
- **Capture.** One camera per session (`isMultiCamSupported` is false); no photos while a movie records; the
  preview sits over UIKit as video does. There are no video data, depth, metadata (barcode and face) or RAW photo
  outputs (AndroidKit has no `CVPixelBuffer`), and photos are JPEG only: no HEIF, embedded thumbnails, previews,
  depth or constant color. A photo settings object's `maxPhotoDimensions` is kept; photos use the output's.
  Changing the output's `maxPhotoDimensions` while running restarts the camera. Manual exposure, lens position and
  white balance gains are there only on cameras with Camera2's manual capabilities; `lensPosition` is derived from
  the focus distance, not the lens's travel. Gray world gains are the camera's current ones until white balance is
  locked, and then an estimate from a small copy of the preview twice a second. Out-of-range exposure bias, ISO,
  exposure duration and lens position are clamped where iOS raises; a missing configuration lock, an unsupported
  mode, a frame duration outside the format's ranges and out-of-range white balance gains stop the app, as iOS's
  exceptions do. Camera2 keeps the auto-exposure within the narrowest of its frame rate ranges that holds the asked
  rates, so the rate is exact only for the camera's fixed ranges. Bracketed photos are separate still captures (about a
  frame apart, with the exposure put back afterwards; an auto exposure bias isn't waited on to settle), and at most 3.
  A movie output writes only a location item from its `metadata`, and
  `fileDataRepresentation(with:)` replaces only the photo's EXIF orientation. There are no depth formats, dynamic
  aspect ratios, external sync devices or audio zoom (they report so), and `automaticallyAdjustsLensAperture` is
  false. An
  `AVCaptureAudioChannel` has levels only while an `AVCaptureAudioDataOutput` takes the microphone, whose rate is
  the device's (usually 48 kHz). A session's deferred start runs at once (`runDeferredStartWhenNeeded()` tells the
  delegate it will and did run). `AVExternalStorageDevice` writes only to the app's folder on the volume (which
  Android deletes with the app); it never reports a volume as too slow, and access is always authorized. Apple's own camera effects
  and hardware (Center Stage, Portrait and Studio Light effects, reactions, Camera Control, cinematic and spatial
  video, Live Photos, ProRAW, person and segmentation mattes, smart framing, Pro video storage and AirPods'
  high-quality Bluetooth recording) report that they aren't supported, and the calls that
  would turn them on are unavailable on Android. An `AVAudioMix` is kept but Android's player plays the asset's own
  mix.
- **Audio session.** Nothing reaches Android's audio focus: categories, modes and activation are stored, and no
  interruption is posted. One combination changes Android's audio: activating `.playAndRecord` in the `.voiceChat`
  or `.videoChat` mode puts `AudioManager` in communication mode (`MODE_IN_COMMUNICATION`, which plays on the
  receiver), with the speaker for `.videoChat` or `.defaultToSpeaker`; deactivating it, or another category or mode,
  goes back to normal mode. Android 12 and later end an app's communication mode when it plays and records nothing
  for about six seconds; AndroidKit puts it back when the speaker is overridden or an audio stream starts, so
  between those the route can be Android's normal one. `setPreferredInput(_:)` picks the device AAudio input streams record from (the
  engine's input node, `AVAudioRecorder` and `AVCaptureAudioDataOutput`), `setPreferredSampleRate(_:)` is the rate
  output streams opened afterwards ask AAudio for, and `AVAudioApplication.setInputMuted(_:)` makes those inputs
  record silence (not a movie output's sound, which Android's `MediaRecorder` records). The other preferences (I/O
  buffer duration, channel counts, input orientation, echo cancelled input, multichannel content, the interruption
  and haptics preferences) are kept and reported back only. The input gain isn't settable, there are no data
  sources (`inputDataSources`, a port's `dataSources`), no microphone injection
  (`microphoneInjectionPermission` is `.serviceDisabled`), and `renderingMode` is always `.monoStereo`.
- **Routes and the speaker override.** `AudioRouteBridge` (in Android/java) reads `AudioManager`'s devices. The
  current output is the communication device in a call (Android 12 and later), else the devices media plays to
  (Android 13 and later), else the connected device Android prefers (Bluetooth, then a USB or wired headset, then
  the speaker); the current input is a headset's microphone when there is one, else the built-in one. Port names
  are Android's product names, `uid` is Android's device ID, and data sources are nil. `channels` has as many
  channels as `AudioDeviceInfo`'s channel counts or masks give; when they give none (Android's "any count"), the
  port's usual count: two for speakers, headphones, line out, Bluetooth media, HDMI, USB and car audio, one for the
  receiver, microphones, headset microphones and Bluetooth calls. They're named "<port name> 1",
  "<port name> 2" and so on, with an unknown `channelLabel`: Android doesn't name or label a device's channels.
  An output's `isSpatialAudioEnabled` is whether Android's `Spatializer` is on, available on the current route and
  would spatialize multichannel media (Android 12L and later; false before, and for inputs): Android says this for
  the route in use, not for each device.
  `overrideOutputAudioPort` throws (`NSOSStatusErrorDomain`, `'!cat'`) outside `.playAndRecord`, as on iOS; it's
  `AudioManager.setCommunicationDevice` on Android 12 and later and `setSpeakerphoneOn` before, which move call
  audio, not media played in normal mode (Android plays that on the speaker already, unless headphones are
  connected). The override and communication mode need `android.permission.MODIFY_AUDIO_SETTINGS` in the
  manifest. `routeChangeNotification` is posted on the main queue, with `.newDeviceAvailable` or
  `.oldDeviceUnavailable` for devices that come or go, `.override` for the override and `.categoryChange` for
  communication mode, and the previous route; without AudioRouteBridge in the APK, the route is the built-in speaker
  and microphone and nothing is posted.
- **Key-value observation** covers the properties above, through the `observe` methods; there's no general KVO
  (`addObserver(_:forKeyPath:)`), and `@objc dynamic` properties of the app's own classes aren't observable.
- **Rates.** `rate` and `playImmediately(atRate:)` use `PlaybackParams` (Android 6 and later); reverse playback and
  external playback (AirPlay) aren't supported.
- **Background.** Nothing keeps the process running in the background: `.continuesIfPossible` keeps Android's player
  playing only while the system lets the app live (there's no foreground media service or media session). An
  `AVPlayerLayer` with a player checks its place on screen every 50 ms on the main thread, also while it's off
  screen.
- **No HDR.** `availableHDRModes` is empty and `eligibleForHDRPlayback` is false.
- **Audio engine.** The effect units can't be made from an `AudioComponentDescription` or a saved preset, have no
  `audioUnit` or `auAudioUnit`, and sound like, but not the same as, Apple's (the reverb and distortion presets set
  their own character). The time-pitch unit overlaps grains at half their length whatever its `overlap`, and its grains can be heard on
  sustained chords. There are no environment
  (3D) or MIDI units. `AVAudioConverter` converts linear PCM only (an encoded format makes `init(from:to:)` return
  nil); the simple `convert(to:from:)` doesn't change sample rates (as on iOS) and the bit rate, cookie and prime
  settings are kept only. `AVSampleBufferAudioRenderer` plays linear PCM only (an encoded buffer fails it) and a
  synchronizer rate other than 1 changes the pitch; the time-pitch algorithm and spatialization formats are kept.
  The 3D mixing properties are kept but not rendered;
  a player node's or audio player's `rate` resamples, so it changes pitch too. Voice processing is the input preset
  only (no ducking or bypass), and the engine doesn't follow route or configuration changes, so
  `configurationChangeNotification` isn't posted. On hosts the output and input are a silent clock that pulls
  (and gives) silence every 10 ms.
- **Audio files.** Encoded files are decoded whole into a temporary WAVE file when opened, so opening a long one
  takes a while; AAC is the only encoded format written. `AVAudioPlayer` with data writes it to a temporary file
  first. `read(frameCount:)` and `write(from:)` with `AVReadOnlyAudioPCMBuffer` aren't there yet.
- **Speech.** Pausing stops the engine and continuing speaks the rest of the text again from the word it stopped
  at. Android's engines get plain text: an utterance's attributes, and SSML (made by `init(ssmlRepresentation:)`,
  whose markup is dropped) aren't applied. `write(_:toBufferCallback:toMarkerCallback:)` estimates where each word's
  audio starts from its place in the text. Voices have no gender or traits, there's no Personal Voice
  (`personalVoiceAuthorizationStatus` is `.unsupported`) or synthesis provider extensions, and the engine plays on
  its own audio stream, so `usesApplicationAudioSession` and `mixToTelephonyUplink` change nothing. With
  `outputChannels`, an utterance is synthesized into a file first and played on those channels of their port's
  device, so it starts later, its word ranges are estimated from each word's place in the text, and continuing after
  a pause synthesizes the rest again. Without the Java helper (or on hosts) utterances finish at once without being
  spoken.
- **Channel assignments.** `AVAudioPlayer.channelAssignments` and `AVSpeechSynthesizer.outputChannels` play on the
  device of the descriptions' port (AAudio's device ID) and on the channel numbers they give; descriptions of other
  ports are left out, and panning doesn't apply. Android doesn't name or label a device's channels, so a channel
  number is the device's own order. `AVAudioRecorder` has no `channelAssignments` yet.

</details>

## AVKit

`AVPlayerViewController`: the player's video filling its view with `videoGravity`, a `contentOverlayView`, and
simple controls (tap to play or pause, and a progress bar) when `showsPlaybackControls` is on. Its `speeds` are
`AVPlaybackSpeed`s (`systemDefaultSpeeds` by default: half, normal, 1.25, 1.5 and double speed, with
`localizedNumericName` such as "1.5×"); `selectSpeed(_:)` makes the player's `defaultRate` the speed's rate, and
changes a playing player's rate at once, and `selectedSpeed` is the one selected (or the one matching `defaultRate`).
The delegate protocol has every method of iOS's, all optional.

<details>
<summary>More about AVKit</summary>

`AVPictureInPictureController` (with a player layer or a video call's `ContentSource`,
`AVPictureInPictureVideoCallViewController` and the delegate) runs on Android's Picture in Picture
(`Activity.enterPictureInPictureMode` with `PictureInPictureParams` shaped like the video, through AndroidKit's
`PictureInPictureBridge`). Android shrinks the whole activity, which for a UIKit app is the whole window, so while
it's active the controller's player fills the window (a video call's content view controller covers it instead).
`startPictureInPicture()` tells the delegate `willStart`, then `didStart` once Android has entered it, or
`failedToStart` with `AVKitError.pictureInPictureStartFailed`; `stopPictureInPicture()` brings the app back full
screen. Bringing it back (with Android's expand button or the stop call) asks the delegate to restore the user
interface, then reports `didStop`; dismissing the small window pauses the player and reports `didStop` without
asking. `canStartPictureInPictureAutomaticallyFromInline` enters as the user leaves the app while the video plays
(`setAutoEnterEnabled` on Android 12 and later; on Android 11 the activity must be AndroidKit's `UIKitActivity`,
which enters from `onUserLeaveHint`), and `AVPlayerViewController` does the same when it and
`allowsPictureInPicturePlayback` are set, telling its own delegate. The activity must declare
`android:supportsPictureInPicture="true"` in the manifest (and handle its size changes, with `configChanges`
including `screenSize|smallestScreenSize|screenLayout|orientation`, as a UIKit app's activity does); without it, on
a device without the feature (`FEATURE_PICTURE_IN_PICTURE`) or without the Java helper,
`isPictureInPictureSupported()` is false and starting fails. `isPictureInPicturePossible` is also false while the
user has turned Picture in Picture off for the app, while there's no player item (or video call view) and while
it's active. Changes are seen through the activity's lifecycle, so they reach a plain `NativeActivity` too;
`UIKitActivity` reports entering sooner. `pictureInPictureButtonStartImage` and `pictureInPictureButtonStopImage`
are template images drawn here.

`AVAudioSession.prepareRouteSelectionForPlayback` always answers to play, on `.local`: Android plays through its
current output (the speaker, headphones or the Bluetooth device the system routes to). `AVPlayerItem`'s
`interstitialTimeRanges` is empty, as on iPhone. `AVKitError` and `AVKitErrorDomain`, `AVDisplayDynamicRange`,
`AVVideoFrameAnalysisType`, `AVCaptureEventPhase` and the playback interface values and protocols
(`AVPlaybackUserInterfaceContentMetadata`, its artwork, `AVPlaybackUserInterfaceTimelineSegment`, the playback
position, state and seek capabilities, and the playback, time, volume and metadata protocols) are plain values.

</details>

<details>
<summary>Limits (7 items)</summary>

- **Simple controls.** No scrubbing, full-screen button, speed menu (`selectSpeed(_:)` works, but the controller
  shows no menu), subtitles, or Picture in Picture button; the full-screen and interstitial delegate methods are
  never called.
- **Picture in Picture is the whole app.** The small window shows the app's own window with the video filling it,
  not a separate player: Android's window has no skip or play buttons of its own here, `isPictureInPictureSuspended`
  is always false, `requiresLinearPlayback` and `invalidatePlaybackState()` change nothing, and Android has no call
  that leaves Picture in Picture, so `stopPictureInPicture()` brings the activity to the front again. The video sits over UIKit the way `AVPlayerLayer`'s does, so the controls and
  `contentOverlayView` are under it, seen only where the video doesn't cover them (the bars around a letterboxed
  video). Taps still reach the controller's view.
- **Kept settings.** `preferredDisplayDynamicRange`, `pixelBufferAttributes`, `videoFrameAnalysisTypes` and
  `allowsVideoFrameAnalysis` are kept, and change nothing: Android's video view shows what the decoder gives it.
- **Unavailable on Android:** `toggleLookupAction` (Visual Look Up is an Apple service): using it is a compile error.
- **Route picking is Android's panel.** `AVRoutePickerView` draws a speaker button in `tintColor` and opens
  Android's volume panel (`android.settings.panel.action.VOLUME`), where the user switches outputs; the delegate's
  `routePickerViewWillBeginPresentingRoutes(_:)` comes before it opens and
  `routePickerViewDidEndPresentingRoutes(_:)` when the app is active again. `activeTintColor` and
  `prioritizesVideoDevices` are kept; the panel doesn't show AirPlay video devices.
- **Media selection values only.** `AVPlaybackUserInterfaceMediaSelectionOption` (with secure coding) and the
  `AVPlaybackUserInterfaceMediaSelectionControllable` protocol are there for custom interfaces; the controller's own
  controls show no subtitle or audio menu, and `mediaCharacteristicsForSupportedCustomMediaSelectionSchemes` is
  empty. `AVPlayerItem.externalMetadata` is kept on the item and isn't shown anywhere.
- **Not there yet:** `AVInputPickerInteraction`, `AVLegibleMediaOptionsMenuController`,
  `AVCaptureEventInteraction` and the capture event and device direction types, the sample buffer content source
  (they need AVFoundation types that aren't there yet), and Now Playing integration.

</details>
