[AndroidKit](../../README.md) / [Other frameworks](README.md)

# Photos and PhotosUI

The photo library over `MediaStore`, and the photo picker.

On this page:

- [Photos](#photos)
- [PhotosUI](#photosui)

## Photos

The device's photo library through `MediaStore`:
- **Access:** `PHPhotoLibrary.authorizationStatus(for:)` and `requestAuthorization(for:handler:)`.

<details>
<summary>More about Photos</summary>

- **Fetching:** `PHAsset.fetchAssets(with:options:)`, `fetchAssets(withLocalIdentifiers:)` (local identifiers are
  `content://` URIs) and `fetchAssets(in:options:)`. Also `PHFetchResult`, and `PHFetchOptions` with predicates,
  sort descriptors and a fetch limit.
- **Changes:** change observers with `PHChange` and `PHFetchResultChangeDetails`, including
  `init(from:to:changedObjects:)`.
- **Images:** `PHImageManager.requestImage` sizes images to fit or fill the target, synchronously or not.
- **Adding:** `performChanges` with `PHAssetChangeRequest` and `PHAssetCreationRequest` adds photos and videos.
- **Albums:** `PHAssetCollection`. The folders photos are in (MediaStore's `BUCKET_ID`) are albums, newest first.
  The smart albums Android's library can answer are Recents (`smartAlbumUserLibrary`), Favorites, Recently Added
  (the last 30 days), Videos, Screenshots, Screen Recordings and Animated. `fetchAssetCollectionsContaining`,
  transient collections and `PHCollectionList.transientCollectionList` work too. `PHCollection.fetchTopLevelUserCollections`
  lists the albums.
- **Resources:** `PHAssetResource` is the item's file. `PHAssetResourceManager` hands over the original bytes
  (`requestData`, in 1 MB pieces) or writes them to a file (`writeData`, with a completion or `async`).
- **Editing input:** `requestContentEditingInput` copies the original to a temporary file (`fullSizeImageURL`) or
  gives the video as an `AVAsset`. `PHContentEditingOutput` gives the URLs to render to.
- **Location:** `PHAsset.location` is read from the photo's EXIF data, the original's when the app holds
  `ACCESS_MEDIA_LOCATION`.
- **Details:** `PHAsset` also has `addedDate`, `contentType`, `playbackStyle` and the rest of its properties.
  `PHPhotosError` has all its codes.

Add-only access is always authorized, as Android needs no permission to add.

</details>

<details>
<summary>Threads</summary>

**Threads:**

- Observers are called on a background queue, a quarter of a second after the library settles.
- Handlers and completions run on background queues as on iOS. Image results and content editing inputs come on
  the main thread.
- Fetches, `authorizationStatus` and `performChangesAndWait` work on any thread, the main thread and observers
  included: they read from and write to MediaStore on the calling thread.
- Change blocks run one at a time, and the requests a block makes are its own even while another thread makes
  requests.

`NSSortDescriptor(key:ascending:)` and `NSPredicate(format:)` (from UIKitFoundationShims, see [CoreData](coredata.md))
read `PHAsset`'s property names (`creationDate`, `modificationDate`, `pixelWidth`, `pixelHeight`, `duration`,
`mediaType`, `isFavorite` and the rest).

</details>

<details>
<summary>Limits (14 items)</summary>

- **Adding only.** These aren't supported, and a change block that asks for them fails with
  `PHPhotosError.changeNotSupported`:
  - deleting assets;
  - changing their properties (favorite, hidden, dates, rating, caption, location, keywords);
  - saving or reverting an edit (`contentEditingOutput`, `revertAssetContentToOriginal`).
  On a creation request, the properties other than the resources aren't saved. `PHAssetCollectionChangeRequest`
  and `PHCollectionListChangeRequest` aren't there yet. `canPerform(_:)` is false.
- **`NSFastEnumeration` is a plain protocol.** The methods that take a collection of assets or collections, such as
  `PHAssetChangeRequest.deleteAssets(_:)`, take `any NSFastEnumeration` as on iOS: pass a `PHFetchResult` or an
  array `as NSArray`. Android's Foundation has no `NSFastEnumeration`, so UIKitFoundationShims declares one that
  `NSArray`, `NSSet`, `NSOrderedSet`, `NSDictionary` (its keys), `NSEnumerator`, `NSHashTable` and `PHFetchResult`
  conform to. It has no `countByEnumerating(with:objects:count:)`: a type of your own conforms by listing its
  objects in `_fastEnumerationObjects()`, and `for x in NSFastEnumerationIterator(collection)` walks one.
- **No user albums or folders.** `PHCollectionList` fetches are empty. Moments, bursts and the smart albums Android
  has nothing for (panoramas, portraits and so on) aren't listed, nor is the Live Photos album, as finding motion
  photos means reading every photo's file.
- **Not available on Android** (marked unavailable in the generated stubs, see
  [Photos.tsv](../../Tools/UIKitStubGen/Unavailable/Photos.tsv)):
  - background resource upload (`PHAssetResourceUploadJob` and the upload extension);
  - iCloud identifiers (`PHCloudIdentifier`, `cloudIdentifierMappings`, `exportedAssetID`);
  - the old Assets Library URLs.
- **Not there yet:**
  - editing Live Photos (`PHLivePhotoEditingContext` and its frames), saving one to the library (a creation request
    with a photo and a paired video resource fails), `PHLivePhoto`'s `Transferable` and `NSItemProviderReading`
    forms, and the Live Photos smart album;
  - persistent changes (`PHPersistentChange`, `fetchPersistentChanges`, `currentChangeToken`);
  - `PHPhotoLibrary.register(_:)` for a persistent-changes observer;
  - `PHReferenceImageInfo`;
  - `requestImageDataAndOrientation`.
- **Export sessions take the item's URI.** `requestExportSession(forVideo:options:exportPreset:resultHandler:)`
  makes an `AVAssetExportSession` over an `AVURLAsset` of the video's `content://` URI, on a background queue; the
  options' delivery mode, version and network access are ignored, and an image asset fails with
  `PHPhotosError.requestNotSupportedForAsset` in `PHImageErrorKey`. What the session can export is AVFoundation's
  (see [AVFoundation](avfoundation.md#avfoundation)).
- **Sorting and filtering.**
  - Sort descriptors and format predicates know only `PHAsset`'s keys: another key reads as nil where iOS raises an
    exception, and the descriptor's `key` is nil.
  - Without sort descriptors, results are oldest first, as on iOS.
- **Whole listings.** A fetch by media type, or of an album, lists every image (or video) in MediaStore and parses
  it on the calling thread. Then it filters, sorts and limits the list. A change observer that compares a fetch
  result does the same on the observers' queue. On a library of tens of thousands of items that takes a noticeable
  time, so fetch off the main thread. Fetches by identifier look up only those items.
- **Waiting blocks.** `performChangesAndWait` writes the files to MediaStore on the calling thread. On the main
  thread that holds up the UI for as long as copying takes.
- **One image per request.**
  - `.opportunistic` delivers one final image, never a degraded one first.
  - `PHImageResultIsInCloudKey` is always false, and the progress handlers are never called.
  - `PHCachingImageManager`'s caching isn't there (caching calls do nothing).
  - `preferHDR` doesn't change the image.
- **One file per asset.** Android keeps one file per item: `assetResources(for:)` returns it, typed `.photo` or
  `.video`, and for a motion photo also a `.pairedVideo`, read out of the same file. There are no adjustment
  resources, and `adjustmentData` is always nil.
- **Live Photos are motion photos.** Android's motion photos (Google's Motion Photo and Micro Video XMP metadata,
  or a `MotionPhoto_Data` marker, with an MP4 appended to the JPEG or HEIC file) are Live Photos: `mediaSubtypes`
  has `.photoLive`, `playbackStyle` is `.livePhoto`, `requestLivePhoto` copies the video out to a temporary file
  next to the still decoded at the target size, and `PHContentEditingInput.livePhoto` is there. Finding out reads
  the first 256 KB of a JPEG or HEIC photo's file the first time `mediaSubtypes` or `playbackStyle` is asked on the
  calling thread (once per version of the item), so a predicate on them over the whole library reads every photo.
  `PHLivePhoto.request(withResourceFileURLs:…)` takes a photo and a video file, as on iOS, or a single motion photo.
  A `PHLivePhoto` archives the paths of its files. `setLivePhotoVideoPlaybackEnabled` is a property change, which
  fails the change block as the others do.
- **Changes are coarse.** `PHFetchResultChangeDetails` has removed, inserted and changed indexes, but no moves: an
  order change makes the details non-incremental. `changeDetails(for:)` on an object compares its MediaStore
  record.
- **Limited access.** Android 14's "selected photos" is reported as `.limited`. `presentLimitedLibraryPicker` asks
  for the permission again and returns no identifiers. There's no limited-library picker of its own.

</details>

## PhotosUI

`PHPickerViewController` over Android's photo picker (`ACTION_PICK_IMAGES`, or `ACTION_GET_CONTENT` where it's
missing), with `PHPickerConfiguration` (`selectionLimit`, `filter`, and `init(photoLibrary:)`, which gives each
result an `assetIdentifier` that `PHAsset.fetchAssets(withLocalIdentifiers:)` finds) and `PHPickerFilter`. Present
it; the delegate gets the results with the picker still presented, and dismisses it, as on iOS. Each result's
`itemProvider` holds a copy of the file in the app's temporary folder, and loads it as a `UIImage`, data or a file.

<details>
<summary>More about PhotosUI</summary>

`PHPickerResult.requestThumbnailImageURL(preferredSize:resultHandler:)` writes a JPEG of an image result to the
temporary folder (PNG where the system has no encoder), at most 120 pixels on its longest side for `.small` and 360
for `.standard`, and fails with `CocoaError.featureUnsupported` for videos. `updatePicker(using:)` before the picker
appears changes what Android's picker is asked for (its selection limit).

The configuration has all of iOS's settings, with their types (`PHPickerMode`, `PHPickerCapabilities`,
`PHPickerMetadataOptions`, `PHPickerSearchText`, `PHPickerAspectRatio`, the button types, the `Update` values), and
compares and hashes by them. `PHPhotosUIError`, `PHPhotosUIErrorDomain`, the Objective-C forms of the configuration's
enums, `PHLivePhotoBadgeOptions` and `PHLivePhotoViewPlaybackStyle` are plain values.

`PHLivePhotoView` shows a Live Photo's still with the view's `contentMode` and plays its video through
AVFoundation's player (see [AVFoundation](avfoundation.md#avfoundation)) while the `playbackGestureRecognizer` press is held, or
when `startPlayback(with:)` asks: `.full` plays it all with sound, `.hint` a second around the still, muted. The
delegate is asked whether it may begin and hears when it begins and ends; `livePhotoBadgeImage(options:)` draws a
ring badge.

</details>

<details>
<summary>Limits (6 items)</summary>

- **Filters are images or videos.** Live photos, screenshots, panoramas, the aspect ratio filters and the other kinds
  are photos to Android's picker; a filter is reduced to whether it allows any images and any videos. A filter that
  allows some images (`.all(of: [.images, .not(.screenshots)])`) offers all of them.
- **Kept settings.** Android's picker has its own title, prompt, buttons, search, grid and albums, so `title`,
  `prompt`, `searchText`, the button types, `aspectRatio`, `containerIdentifier`, `edgesWithoutContentMargins`,
  `mode`, `disabledCapabilities` and `minimumSelectionLimit` are kept on the configuration and change nothing; fewer
  items than the minimum may come back. Android's picker leaves the location out of what it hands over unless the app
  may read media locations (`ACCESS_MEDIA_LOCATION`), whatever `metadataOptions` says, and keeps the rest.
- **No in-picker changes.** Once Android's picker is open, `updatePicker`, `deselectAssets`, `moveAsset`, `zoomIn`,
  `zoomOut` and `scrollToInitialPosition` do nothing; preselected assets, ordered and continuous selection and the
  compact and inline modes aren't supported, and `pickerDidPerformPrimaryAction` and
  `pickerDidPerformSecondaryAction` are never called.
- **Copies.** Results are copies, made before the delegate hears; a large video takes time and space to copy.
- **Unavailable on Android:** the shared album controllers and their values (`PHSharedAlbumCreationViewController`,
  `PHSharedAlbumCustomizationViewController`, `PHSharedAlbumPostingViewController`), as iCloud Shared Albums are an
  Apple service, and `PHContentEditingController`, as Photos editing extensions are an iOS app extension point.
- **Live Photo view.** The video is an Android view over UIKit's drawing, so it isn't clipped by the view's
  superviews and `contentsRect` crops only the still. The delegate's `extraMinimumTouchDurationFor` is never asked.

</details>
