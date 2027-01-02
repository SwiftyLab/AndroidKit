import Foundation
import Testing
import UniformTypeIdentifiers
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

// Scenes, storage, split views, search, dialogs, focused values, transfer and toolbar additions.

private struct SampleApp: App {
    var body: some Scene {
        WindowGroup("Main", id: "main") { Text("App root") }
            .environment(\.locale, Locale(identifier: "en_US"))
        WindowGroup(for: Int.self) { $value in Text("Value \(value ?? 0)") }
    }
}

private struct SampleCommands: Commands {
    var body: some Commands {
        CommandGroup(after: .newItem) { Button("Extra") {} }
        CommandMenu("Tools") { Button("Run") {} }
        SidebarCommands()
    }
}

private struct StorageView: View {
    @AppStorage("androidkit.tests.count", store: StorageView.store) var count = 1
    static let store = UserDefaults(suiteName: "androidkit.tests.appstorage")!
    var body: some View {
        VStack {
            Text("Count \(count)")
            Button("Add") { count += 1 }
        }
    }
}

private struct FocusKey: FocusedValueKey { typealias Value = String }
extension FocusedValues {
    fileprivate var testTitle: String? {
        get { self[FocusKey.self] }
        set { self[FocusKey.self] = newValue }
    }
}

private struct FocusReader: View {
    @FocusedValue(\.testTitle) var title
    var body: some View { Text("Focused \(title ?? "none")") }
}

private struct TransactionFlag: TransactionKey { static let defaultValue = false }

/// A test representation: the item's text as UTF-8 plain text.
private struct TextRepresentation: TransferRepresentation, _TransferEntryProviding {
    typealias Item = Note
    typealias Body = Never
    func _transferEntries() -> [Any] {
        [_TransferEntry<Note>(contentType: .plainText,
                              export: { Data($0.text.utf8) },
                              importData: { Note(text: String(decoding: $0, as: UTF8.self)) })]
    }
}

private struct JSONRepresentation: TransferRepresentation, _TransferEntryProviding {
    typealias Item = Note
    typealias Body = Never
    func _transferEntries() -> [Any] {
        [_TransferEntry<Note>(contentType: .json, export: { try JSONEncoder().encode(["text": $0.text]) }, importData: nil)]
    }
}

private struct Note: Transferable, Equatable {
    var text: String
    static var transferRepresentation: some TransferRepresentation {
        TextRepresentation().suggestedFileName("note.txt")
        JSONRepresentation().exportingCondition { !$0.text.isEmpty }
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct AppAndSceneTests {
        @Test func sceneResolutionFlattensWindowGroups() {
            let windows = _SceneResolver.windows(of: SampleApp().body)
            #expect(windows.count == 2)
            #expect(windows.first?.id == "main")
            #expect(windows.first?.title == "Main")
        }

        @Test func appRootShowsFirstWindow() {
            let controller = _SwiftUIAppRunner.makeRootController(for: SampleApp())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
            Platforms.current = HeadlessPlatform()
            window.rootViewController = controller
            window.isHidden = false
            controller.view.layoutIfNeeded()
            var texts: [String] = []
            func visit(_ view: UIView) {
                if let label = view as? UILabel, let text = label.attributedText?.string { texts.append(text) }
                view.subviews.forEach(visit)
            }
            visit(window)
            #expect(texts.contains("App root"))
        }

        @Test func commandsBuildWithoutShowingAnything() {
            _ = SampleCommands().body
        }

        @Test func appStorageReadsWritesAndUpdates() async {
            StorageView.store.removeObject(forKey: "androidkit.tests.count")
            let hosted = Hosted(StorageView())
            #expect(hosted.texts.contains("Count 1"))
            let other = AppStorage(wrappedValue: 1, "androidkit.tests.count", store: StorageView.store)
            other.wrappedValue = 5
            await hosted.settle()
            #expect(hosted.texts.contains("Count 5"))
            StorageView.store.removeObject(forKey: "androidkit.tests.count")
        }

        @Test func sceneStorageKeepsValues() {
            var storage = SceneStorage(wrappedValue: "start", "androidkit.tests.scene")
            #expect(storage.wrappedValue == "start")
            storage.wrappedValue = "changed"
            let again = SceneStorage(wrappedValue: "start", "androidkit.tests.scene")
            #expect(again.wrappedValue == "changed")
        }

        @Test func splitViewCompactShowsDetailWhenAsked() async {
            let view = NavigationSplitView(columnVisibility: .constant(.detailOnly)) { Text("Sidebar") } detail: { Text("Detail") }
            let hosted = Hosted(view.environment(\.horizontalSizeClass, .compact))
            await hosted.settle()
            #expect(hosted.texts.contains("Detail"))
            #expect(!hosted.texts.contains("Sidebar"))
        }

        @Test func splitViewRegularShowsColumnsSideBySide() async {
            let view = NavigationSplitView { Text("Sidebar") } detail: { Text("Detail") }
            let hosted = Hosted(view.environment(\.horizontalSizeClass, .regular), size: CGSize(width: 1000, height: 700))
            await hosted.settle()
            let sidebar = hosted.frame(of: "Sidebar"), detail = hosted.frame(of: "Detail")
            #expect(sidebar != nil && detail != nil)
            if let sidebar, let detail { #expect(sidebar.maxX <= detail.minX) }
        }

        @Test func inlineSearchFieldDrivesTheBinding() async {
            final class Box { var text = "" }
            let box = Box()
            let binding = Binding(get: { box.text }, set: { box.text = $0 })
            let hosted = Hosted(Text("List").searchable(text: binding, prompt: "Find"))
            await hosted.settle()
            let bar = hosted.all(UISearchBar.self).first
            #expect(bar != nil)
            #expect(bar?.placeholder == "Find")
            bar?.text = "abc"
            bar?.delegate?.searchBar(bar!, textDidChange: "abc")
            #expect(box.text == "abc")
        }

        @Test(arguments: [false, true]) func searchScopesBecomeTheBarsScopeButtons(inSplitView: Bool) async {
            final class Box { var scope = "all" }
            let box = Box()
            let scope = Binding(get: { box.scope }, set: { box.scope = $0 })
            let list = List { Text("Row") }
                .searchable(text: .constant(""), prompt: "Find")
                .searchScopes(scope) {
                    Text("All").tag("all")
                    Text("Red").tag("red")
                }
                // Suggestions outside the scopes give the views inside a context of their own: the scopes still
                // reach the searchable view's bar.
                .searchSuggestions { Text("Apple").searchCompletion("Apple") }
            let content: AnyView = inSplitView
                ? AnyView(NavigationSplitView { list } detail: { Text("Detail") })
                : AnyView(NavigationStack { list })
            let hosted = Hosted(content)
            await hosted.settle()
            let bar = hosted.all(UISearchBar.self).first
            #expect(bar?.scopeButtonTitles == ["All", "Red"])
            #expect(bar?.showsScopeBar == true)
            // The navigation bar's search row makes room for the scope buttons under the field.
            let navigationBar = hosted.all(UINavigationBar.self).first
            #expect(navigationBar != nil)
            if let bar, let navigationBar {
                #expect(bar._scopeBarHeight > 0)
                #expect(bar.bounds.height == navigationBar._searchHeight + bar._scopeBarHeight)
            }
            #expect(bar?.searchTextField.searchSuggestions?.count == 1)
            bar?.selectedScopeButtonIndex = 1
            if let bar { bar.delegate?.searchBar(bar, selectedScopeButtonIndexDidChange: 1) }
            #expect(box.scope == "red")
        }

        @Test func alertForItemPresentsWhileItemIsSet() async {
            final class Box { var item: String? = "Hello" }
            let box = Box()
            let item = Binding(get: { box.item }, set: { box.item = $0 })
            let hosted = Hosted(Text("Base").alert("Title", item: item) { value in Button(value) {} })
            await hosted.settle()
            #expect(hosted.controller.presentedViewController is UIAlertController)
        }

        @Test func openURLHandlersRunTheModifier() async {
            final class Box { var url: URL? }
            let box = Box()
            let hosted = Hosted(Text("Links").onOpenURL { box.url = $0 })
            await hosted.settle()
            #expect(_OpenURLHandlers.handle(URL(string: "app://item/3")!))
            #expect(box.url?.absoluteString == "app://item/3")
            _ = hosted
        }

        @Test func statusBarHiddenReachesTheController() async {
            let hosted = Hosted(Text("Full").statusBarHidden())
            await hosted.settle()
            #expect(hosted.controller.prefersStatusBarHidden)
        }

        @Test func focusedValuesReachReaders() async {
            let hosted = Hosted(VStack {
                Text("Editor").focusedValue(\.testTitle, "Draft")
                FocusReader()
            })
            await hosted.settle()
            #expect(hosted.texts.contains("Focused Draft"))
        }

        @Test func transactionKeysKeepValues() {
            var transaction = Transaction()
            #expect(transaction[TransactionFlag.self] == false)
            transaction[TransactionFlag.self] = true
            transaction.tracksVelocity = true
            #expect(transaction[TransactionFlag.self])
            #expect(transaction.tracksVelocity)
            #expect(withTransaction(\.disablesAnimations, true) { 3 } == 3)
        }

        @Test func transferableExportsAndImports() async throws {
            let note = Note(text: "hi")
            #expect(Note.exportedContentTypes() == [.plainText, .json])
            #expect(Note.importedContentTypes() == [.plainText])
            #expect(note.suggestedFilename == "note.txt")
            #expect(Note(text: "").exportedContentTypes() == [.plainText])
            let data = try await note.exported(as: .plainText)
            #expect(String(decoding: data, as: UTF8.self) == "hi")
            let back = try await Note(importing: Data("back".utf8), contentType: .plainText)
            #expect(back.text == "back")
            let url = try await note.export(to: FileManager.default.temporaryDirectory, contentType: .plainText)
            #expect(url.lastPathComponent == "note.txt")
            try? FileManager.default.removeItem(at: url)
        }

        @Test func dropInfoFiltersProviders() {
            let text = NSItemProvider()
            text.registerDataRepresentation(for: .plainText) { completion in completion(Data(), nil); return nil }
            let info = DropInfo(location: .zero, providers: [text])
            #expect(info.hasItemsConforming(to: [.text]))
            #expect(!info.hasItemsConforming(to: [.image]))
            #expect(DropOperation.Set([.copy, .move]).contains(.move))
        }

        @Test func aDraggedWordDropsOnADropTarget() async throws {
            final class Box: @unchecked Sendable { var dropped: String?; var targeted: [Bool] = [] }
            let box = Box()
            let targeted = Binding(get: { box.targeted.last ?? false }, set: { box.targeted.append($0) })
            let hosted = Hosted(VStack(spacing: 20) {
                Text("Coffee")
                    .padding(10)
                    .onDrag { NSItemProvider(object: "Coffee" as NSString) }
                Text("Drop here")
                    .frame(maxWidth: .infinity, minHeight: 80)
                    .background(Color.gray)
                    .onDrop(of: [.plainText], isTargeted: targeted) { providers in
                        guard let provider = providers.first else { return false }
                        _ = provider.loadDataRepresentation(for: .plainText) { data, _ in
                            box.dropped = data.map { String(decoding: $0, as: UTF8.self) }
                        }
                        return true
                    }
            })
            await hosted.settle()
            let source = try #require(hosted.frame(of: "Coffee"))
            let target = try #require(hosted.frame(of: "Drop here"))
            try await hosted.drag(from: CGPoint(x: source.midX, y: source.midY), to: CGPoint(x: hosted.window.bounds.midX, y: target.midY))
            for _ in 0..<500 where box.dropped == nil { try await Task.sleep(for: .milliseconds(10)) }
            #expect(box.targeted.first == true)
            #expect(box.dropped == "Coffee")
        }

        @Test func hiddenToolbarItemsAreLeftOut() {
            let shown = ToolbarItem(id: "share") { Text("Share") }
            #expect(shown.id == "share")
            #expect(_ToolbarList.items(of: shown.hidden()).isEmpty)
            #expect(_ToolbarList.items(of: shown.hidden(false)).count == 1)
            #expect(ToolbarItemVisibilityPriority(higherThan: .high) > .high)
        }
    }
}
