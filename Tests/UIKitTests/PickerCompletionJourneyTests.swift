import Foundation
import Testing
import UIKitPlatform
import Rasterizer
import Contacts
import EventKit
@testable import UIKit
@testable import ContactsUI
@testable import EventKitUI
@testable import Photos
@testable import PhotosUI

private final class DefaultContactCallbacks: NSObject, CNContactPickerDelegate, CNContactViewControllerDelegate {}

extension SharedStateTests {
@MainActor @Suite struct PickerCompletionJourneyTests {
    init() { useTestFonts() }

    private func decoder() throws -> NSKeyedUnarchiver {
        let archive = try NSKeyedArchiver.archivedData(withRootObject: "picker", requiringSecureCoding: true)
        return try NSKeyedUnarchiver(forReadingFrom: archive)
    }

    @Test func contactPickersWithDefaultCallbacksStillFinishOnceAndRefreshTheCard() throws {
        let fake = FakeSystemApps()
        SystemAppServicesOverride.services = fake
        defer { SystemAppServicesOverride.services = nil }
        let archive = try decoder()
        defer { archive.finishDecoding() }
        let delegate = DefaultContactCallbacks()
        let saved = PickedContact(identifier: "oak", givenName: "Lee",
                                  phoneNumbers: [LabeledContactValue(label: "work", value: "555")])
        for result in [nil, saved] as [PickedContact?] {
            let picker = try #require(CNContactPickerViewController(coder: archive))
            picker.delegate = delegate
            picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
            picker.loadViewIfNeeded()
            picker.viewDidAppear(false)
            let finish = try #require(fake.contactDone)
            finish(result)
            picker.viewDidAppear(false)
        }
        #expect(fake.contactPicks == 2)
        let card = try #require(CNContactViewController(coder: archive))
        card.delegate = delegate
        card.loadViewIfNeeded()
        #expect(card.contact.phoneNumbers.isEmpty)
        try #require(card._edit(.insert))
        #expect(!card._edit(.insert))
        fake.contactEditDone?(.saved(saved))
        #expect(card.contact.identifier == saved.identifier)
        #expect(card.contact.phoneNumbers.first?.value.stringValue == "555")
        #expect(card.navigationItem.rightBarButtonItem != nil)
        #expect(fake.contactEdits.count == 1)
    }

    @Test func decodedCalendarChooserSuppliesTheDraftShownInEventDetails() throws {
        let fake = FakeSystemApps()
        fake.calendarList = [CalendarInfo(identifier: "8", title: "Studio")]
        SystemAppServicesOverride.services = fake
        defer { SystemAppServicesOverride.services = nil }
        let archive = try decoder()
        defer { archive.finishDecoding() }
        let chooser = try #require(EKCalendarChooser(coder: archive))
        chooser.loadViewIfNeeded()
        #expect(chooser.selectionStyle == .single)
        let table = try #require(chooser.view.subviews.compactMap { $0 as? UITableView }.first)
        (table.delegate as? any UITableViewDelegate)?.tableView(table, didSelectRowAt: IndexPath(row: 0, section: 0))
        let calendar = try #require(chooser.selectedCalendars.first)
        let editor = try #require(EKEventEditViewController(coder: archive))
        let event = EKEvent(eventStore: editor.eventStore)
        event.title = "Pottery class"
        event.startDate = Date(timeIntervalSince1970: 1_700_000_000)
        event.endDate = event.startDate.addingTimeInterval(3600)
        event.calendar = calendar
        editor.event = event
        let details = try #require(EKEventViewController(coder: archive))
        details.event = editor.event
        details.loadViewIfNeeded()
        let rows = try #require(details._rows)
        #expect(rows.sections.first?.first?.text == "Pottery class")
        #expect(rows.sections.flatMap { $0 }.contains { $0.text == "Calendar" && $0.detail == "Studio" })
    }

    @Test func aCancelledLivePhotoCanBeLoadedAgainIntoADecodedView() async throws {
        let archive = try decoder()
        defer { archive.finishDecoding() }
        let picker = try #require(PHPickerViewController(coder: archive))
        #expect(picker.configuration.selectionLimit == 1)
        let preview = try #require(PHLivePhotoView(coder: archive))
        #expect(preview.playbackGestureRecognizer.view === preview)
        let saved = Platforms.current
        let platform = HeadlessPlatform(fontDirectories: ["build/fonts"])
        platform.imageDecoder = { data in
            guard data.starts(with: "IMG".utf8), data.count >= 5 else { return nil }
            let width = Int(data[3]), height = Int(data[4])
            return Bitmap(width: width, height: height, pixels: [UInt8](repeating: 255, count: width * height * 4))
        }
        Platforms.current = platform
        defer { Platforms.current = saved }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        try MotionFixtures.motionPhoto().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let cancelled: Bool = await withCheckedContinuation { done in
            let id = PHLivePhoto.request(withResourceFileURLs: [file], placeholderImage: nil,
                                         targetSize: .zero, contentMode: .default) { result, info in
                done.resume(returning: result == nil && info[PHLivePhotoInfoCancelledKey] as? Bool == true)
            }
            PHLivePhoto.cancelRequest(withRequestID: id)
        }
        #expect(cancelled)
        let result: PHLivePhoto? = await withCheckedContinuation { done in
            PHLivePhoto.request(withResourceFileURLs: [file], placeholderImage: nil,
                                targetSize: .zero, contentMode: .default) { photo, _ in done.resume(returning: photo) }
        }
        let live = try #require(result)
        preview.livePhoto = live
        #expect(live.size == CGSize(width: 40, height: 30))
        #expect(preview.subviews.compactMap { $0 as? UIImageView }.first?.image != nil)
        #expect(try Data(contentsOf: live._videoURL) == MotionFixtures.video)
    }

    @Test func copiedOptionsAndFetchedAssetRemainStableWhenTheLibraryChanges() throws {
        let media = MotionMedia()
        MediaServicesOverride.media = media
        defer { MediaServicesOverride.media = nil }
        let options = PHLivePhotoRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.version = .original
        options.isNetworkAccessAllowed = true
        options.preferHDR = true
        let copy = try #require(options.copy(with: nil) as? PHLivePhotoRequestOptions)
        options.version = .current
        #expect(copy.version == .original && copy.deliveryMode == .highQualityFormat)
        #expect(copy.preferHDR && copy.isNetworkAccessAllowed)
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ["p"], options: nil)
        let before = try #require(fetched.firstObject)
        before.setValue(300, forUndefinedKey: "pixelWidth")
        #expect(before.pixelWidth == 40)
        media.library = [LibraryAsset(identifier: "p", mimeType: "image/jpeg", pixelWidth: 80, pixelHeight: 60)]
        let change = PHChange(snapshot: _PHLibrarySnapshot())
        let update = try #require(change.changeDetails(for: before))
        #expect(update.assetContentChanged && !update.objectWasDeleted)
        #expect(update.objectAfterChanges?.pixelWidth == 80 && update.objectBeforeChanges.pixelWidth == 40)
        media.library = []
        let deletion = try #require(PHChange(snapshot: _PHLibrarySnapshot()).changeDetails(for: before))
        #expect(!deletion.assetContentChanged && deletion.objectWasDeleted)
    }

    @Test func cancellingAnEditAndResourceReadReturnsNoEditableContent() async throws {
        let media = MotionMedia()
        MediaServicesOverride.media = media
        _MotionPhotoCache.reset()
        defer {
            _MotionPhotoCache.reset()
            MediaServicesOverride.media = nil
        }
        let asset = try #require(PHAsset.fetchAssets(withLocalIdentifiers: ["p"], options: nil).firstObject)
        let options = PHContentEditingInputRequestOptions()
        options.skipsDisplaySizeImage = true
        let cancelled: Bool = await withCheckedContinuation { done in
            let id = asset.requestContentEditingInput(with: options) { input, info in
                done.resume(returning: input == nil && info[PHContentEditingInputCancelledKey] as? Bool == true)
            }
            asset.cancelContentEditingInputRequest(id)
        }
        #expect(cancelled)
        let resource = try #require(PHAssetResource.assetResources(for: asset).first)
        let manager = PHAssetResourceManager()
        // Hold the reader between chunks until the caller has cancelled its request.
        let gate = DispatchSemaphore(value: 0)
        let code: Int? = await withCheckedContinuation { done in
            let id = manager.requestData(for: resource, options: nil, dataReceivedHandler: { _ in
                gate.wait()
            }, completionHandler: { error in
                done.resume(returning: (error as NSError?)?.code)
            })
            manager.cancelDataRequest(id)
            gate.signal()
        }
        #expect(code == PHPhotosError.userCancelled.rawValue)
    }
}
}
