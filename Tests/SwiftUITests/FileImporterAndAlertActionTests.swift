import Foundation
import Testing
import UniformTypeIdentifiers
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct FileImporterAndAlertActionTests {
    private func node<V: View>(_ hosted: Hosted<V>) throws -> FilePickerNode {
        let view = try #require(hosted.view as? _UIHostingView<V>)
        let picker = try #require(view.host.root as? FilePickerNode)
        #expect(picker.isTransparent)
        return picker
    }

    private enum Failure: Error { case denied }

    @Test func importingMultipleFilesPreservesPickerOrderAndCancelsSeparately() async throws {
        let visible = State(initialValue: false)
        var selections: [[URL]] = []
        var cancellations = 0
        var denied = false
        let host = Hosted(Text("Import").fileImporter(
            isPresented: visible.projectedValue, allowedContentTypes: [.plainText], allowsMultipleSelection: true,
            onCompletion: { result in
                switch result {
                case .success(let urls): selections.append(urls)
                case .failure(let error): denied = error is Failure
                }
            }, onCancellation: { cancellations += 1 }))
        let pickerNode = try node(host)
        let coordinator = _FilePickerCoordinator(node: pickerNode)
        let picker = try await pickerNode.modifier.makePicker().get()
        #expect(picker.allowsMultipleSelection)
        let urls = ["b", "a"].map { URL(fileURLWithPath: "/\($0).txt") }
        visible.wrappedValue = true
        coordinator.documentPicker(picker, didPickDocumentsAt: urls)
        #expect(!visible.wrappedValue)
        coordinator.documentPickerWasCancelled(picker)
        pickerNode.modifier.onFailure(Failure.denied)
        #expect(selections == [urls])
        #expect(cancellations == 1)
        #expect(denied)
    }

    @Test func singleDocumentOperationsReturnTheFirstURLAndRejectEmptySelections() throws {
        let first = URL(fileURLWithPath: "/a.txt")
        let second = URL(fileURLWithPath: "/b.txt")
        var selections: [URL] = []
        var empty = 0
        var denied = 0
        var cancellations = 0
        func received(_ result: Result<URL, any Error>) {
            switch result {
            case .success(let url): selections.append(url)
            case .failure(is _NoFilePickedError): empty += 1
            case .failure(is Failure): denied += 1
            case .failure(let error): Issue.record("Unexpected picker failure \(error)")
            }
        }
        func check<V: View>(_ view: V) throws {
            let hosted = Hosted(view)
            let picker = try node(hosted)
            picker.modifier.onPick([first, second])
            picker.modifier.onPick([])
            picker.modifier.onFailure(Failure.denied)
            picker.modifier.onCancel?()
        }
        let visible = Binding.constant(false)
        try check(Text("Import").fileImporter(isPresented: visible, allowedContentTypes: [.text], onCompletion: received))
        try check(Text("Move").fileMover(isPresented: visible, file: nil, onCompletion: received))
        try check(Text("Move").fileMover(isPresented: visible, file: second, onCompletion: received,
                                         onCancellation: { cancellations += 1 }))
        try check(Text("Export").fileExporter(isPresented: visible, item: Optional<String>.none, onCompletion: received))
        #expect(selections == Array(repeating: first, count: 4))
        #expect(empty == 4)
        #expect(denied == 4)
        #expect(cancellations == 1)
    }

    @Test func alertActionsRetainTheirRoleWhenLabelsAreOmittedOrCustomized() throws {
        let env = EnvironmentValues()
        let options: [Alert.Button] = [.default(Text("Keep")), .cancel(Text("Back")), .cancel(),
                                       .destructive(Text("Clear"))]
        let titles = ["Keep", "Back", "Cancel", "Clear"]
        let roles: [ButtonRole?] = [nil, .cancel, .cancel, .destructive]
        for (index, button) in options.enumerated() {
            let spec = Alert(title: Text("Draft"), dismissButton: button).spec(env)
            let action = try #require(spec.buttons.first)
            #expect(action.title == titles[index])
            #expect(action.role == roles[index])
            action.action()
        }
    }
}
}
