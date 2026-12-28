import Foundation
import Testing
import UIKitPlatform
import UniformTypeIdentifiers
@testable import UIKit

@MainActor private final class InventoryRows: NSObject, UIPickerViewDataSource {
    func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }
    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { 3 }
}

extension SharedStateTests {
    @MainActor @Suite struct DetachedPickerWindowEdgeTests {
        @Test func aReleasedSourceClearsRowsAndTheNextReloadRemovesTheWheel() throws {
            useTestFonts()
            let picker = UIPickerView(frame: CGRect(x: 0, y: 0, width: 320, height: 220))
            var source: InventoryRows? = InventoryRows()
            picker.dataSource = source
            picker.reloadAllComponents()
            picker.layoutIfNeeded()
            let wheel = try #require(picker._wheels.first)
            wheel._tile()
            let label = try #require(wheel.visibleView(forRow: 0) as? UILabel)
            #expect(label.text == "?")
            picker.selectRow(2, inComponent: 0, animated: false)
            #expect(picker.selectedRow(inComponent: 0) == 2)
            source = nil
            #expect(picker.dataSource == nil)
            picker.reloadComponent(0)
            #expect(wheel.rowCount == 0)
            picker.reloadAllComponents()
            #expect(picker.numberOfComponents == 0 && wheel.superview == nil)
        }

        @Test func accessibilityEscapeDismissesTheCalendarExactlyOnce() throws {
            useTestFonts()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 680))
            let anchor = UIButton(frame: CGRect(x: 12, y: 500, width: 64, height: 50))
            window.addSubview(anchor)
            window.isHidden = false
            defer {
                _PickerPopover.current?.dismiss(animated: false)
                window.isHidden = true
            }
            let calendar = UICalendarView()
            calendar.calendar = Calendar(identifier: .gregorian)
            calendar.setVisibleDateComponents(DateComponents(year: 2028), animated: false)
            #expect(calendar.visibleDateComponents.year == 2028 && calendar.visibleDateComponents.month == 1)
            var closed = 0
            let popover = try #require(_PickerPopover.present(calendar, size: CGSize(width: 300, height: 380),
                                                            from: anchor) { closed += 1 })
            popover.traitCollectionDidChange(nil)
            popover.layoutIfNeeded()
            #expect(calendar.superview === popover.card)
            #expect(popover.card.frame.maxY < anchor.frame.minY)
            #expect(popover.accessibilityPerformEscape())
            popover.dismiss(animated: false)
            #expect(popover.isDismissed && _PickerPopover.current == nil && closed == 1)
        }

        @Test func aDetachedSearchDelegateAllowsEditingAndHandlesMissingScopeTitles() {
            useTestFonts()
            let field = UITextField()
            let delegate = _SearchFieldDelegate()
            #expect(delegate.textFieldShouldBeginEditing(field))
            #expect(delegate.textField(field, shouldChangeCharactersIn: NSRange(location: 0, length: 0), replacementString: "x"))
            #expect(delegate.textFieldShouldEndEditing(field))
            let search = UISearchBar(frame: CGRect(x: 0, y: 0, width: 320, height: 90))
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            window.addSubview(search)
            search.setShowsScope(true, animated: true)
            search.scopeButtonTitles = nil
            #expect(search._scopeBarHeight == 0)
            search.scopeButtonTitles = ["Open", "Closed"]
            #expect(search._scopeBarHeight > 0)
            search.showsSearchResultsButton = true
            search.isSearchResultsButtonSelected = true
            search.setImage(UIImage.add, for: .resultsList, state: .normal)
            search.setShowsCancelButton(true, animated: true)
            #expect(search.showsCancelButton && search.isSearchResultsButtonSelected)
            #expect(search.image(for: .resultsList, state: .normal) != nil)
        }

        @Test func sceneActionConsultsTheProviderButDoesNotCreateASecondScene() {
            let previous = UIApplication._shared
            let app = UIApplication()
            UIApplication._shared = app
            defer { UIApplication._shared = previous }
            var calls = 0
            let action = UIWindowScene.ActivationAction { _ in
                calls += 1
                return UIWindowScene.ActivationConfiguration(userActivity: NSUserActivity(activityType: "example.note"))
            }
            let source = UIView()
            source.addInteraction(UIWindowScene.ActivationInteraction())
            #expect(action.title.isEmpty && app.openSessions.isEmpty)
            action._perform(sender: source)
            #expect(calls == 1 && app.openSessions.isEmpty)
            #expect(source.interactions.contains { $0 is UIWindowScene.ActivationInteraction })
        }

        @Test func cameraAndLibraryRespectVideoOnlyAndUnknownMediaTypes() throws {
            let previous = DocumentServicesOverride.documents
            let fake = FakeDocuments()
            DocumentServicesOverride.documents = fake
            defer { DocumentServicesOverride.documents = previous }
            let library = UIImagePickerController()
            library.sourceType = .photoLibrary
            library.mediaTypes = ["example.unknown"]
            library.viewDidAppear(false)
            let request = try #require(fake.media.first)
            #expect(request.images && !request.videos && request.limit == 1)
            fake.pending?(.cancelled)
            let camera = UIImagePickerController()
            camera.sourceType = .camera
            camera.mediaTypes = ["example.unknown", UTType.movie.identifier]
            camera.cameraCaptureMode = .photo
            camera.viewDidAppear(false)
            let file = try #require(fake.captures.first)
            #expect(file.hasSuffix(".mp4"))
            let result = try #require(camera._info(for: PickedFile(path: file, name: "scene.mp4")))
            #expect(result[.mediaType] as? String == UTType.movie.identifier)
            #expect((result[.mediaURL] as? URL)?.path == file)
            fake.pending?(.cancelled)
        }
    }
}
