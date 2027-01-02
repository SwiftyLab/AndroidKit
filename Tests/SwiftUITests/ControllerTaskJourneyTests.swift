import Dispatch
import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private final class PreviewExecutor: TaskExecutor {
    private let queue = DispatchQueue(label: "test.reading.preview")

    func enqueue(_ job: consuming ExecutorJob) {
        let queued = UnownedJob(job)
        queue.async { queued.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }
}

private struct ReadingPane: UIViewControllerRepresentable {
    let chapter: Int

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view = UILabel()
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        uiViewController.title = "Chapter \(chapter)"
        (uiViewController.view as? UILabel)?.text = uiViewController.title
    }
}

@MainActor private final class ReadHistory {
    var appearances = 0
    var chapters: [Int] = []
}

private struct ReadingWindow: View {
    let executor: PreviewExecutor
    let history: ReadHistory
    @State private var chapter = 1

    var body: some View {
        VStack {
            ReadingPane(chapter: chapter).frame(width: 240, height: 50)
            Button("Next page") { chapter += 1 }
        }
        .task(name: "Open", executorPreference: executor) { @MainActor in
            history.appearances += 1
        }
        .task(id: chapter, name: "Read", executorPreference: executor) { @MainActor in
            history.chapters.append(chapter)
        }
    }
}

private struct CaptionPreference: PreferenceKey {
    static let defaultValue = "None"
    static func reduce(value: inout String, nextValue: () -> String) { value = nextValue() }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ControllerTaskJourneyTests {
    @Test func namedTasksFollowPageIdentityWhileControllerIsReused() async throws {
        let history = ReadHistory()
        let hosted = Hosted(ReadingWindow(executor: PreviewExecutor(), history: history))
        await hosted.settle(until: { history.appearances == 1 && history.chapters == [1] })
        let first = try #require(hosted.controller.children.first)
        #expect(first.title == "Chapter 1")
        #expect(hosted.texts.contains("Chapter 1"))
        await hosted.tap(text: "Next page")
        await hosted.settle(until: { history.chapters.count >= 2 })
        #expect(history.appearances == 1)
        #expect(history.chapters == [1, 2])
        #expect(hosted.controller.children.first === first)
        #expect(first.title == "Chapter 2")
        #expect(hosted.texts.contains("Chapter 2"))
    }

    @Test func compactPreferenceOverloadsShowTheCaptionOnBothSides() async {
        let reader = Text("Page").preference(key: CaptionPreference.self, value: "May")
        func caption<V: View>(_ modifier: (CaptionPreference.Type, @escaping (String) -> Text) -> V, side: String) -> V {
            modifier(CaptionPreference.self, { Text("\(side) \($0)") })
        }
        let front = caption(reader.overlayPreferenceValue(_:_:), side: "Front")
        let hosted = Hosted(caption(front.backgroundPreferenceValue(_:_:), side: "Back"))
        await hosted.settle()
        #expect(hosted.texts.contains("Front May"))
        #expect(hosted.texts.contains("Back May"))
        #expect(hosted.texts.contains("Page"))
    }
}
}
