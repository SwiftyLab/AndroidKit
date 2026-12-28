import Foundation
import Testing
import UIKitFoundationShims

@Suite struct DocumentEditingJourneyTests {
    private final class Draft: SelectorPerforming {
        let history = UndoManager()
        var title = "Notes"
        var changes: [String] = []

        func perform(_ selector: Selector, with object: Any?) {
            guard NSStringFromSelector(selector) == "rename:", let newTitle = object as? String else {
                Issue.record("Invalid rename request")
                return
            }
            changes.append(history.isUndoing ? "undo" : history.isRedoing ? "redo" : "edit")
            history.registerUndo(withTarget: self, selector: selector, object: title)
            title = newTitle
        }
    }

    @Test func selectorUndoRestoresTheTitleAndTracksTheInverseAction() {
        let draft = Draft()
        let history = draft.history
        history.beginUndoGrouping()
        draft.perform(NSSelectorFromString("rename:"), with: "Agenda")
        history.setActionName("Rename")
        history.setActionIsDiscardable(true)
        history.endUndoGrouping()
        #expect(history.undoActionIsDiscardable)
        #expect(history.redoMenuItemTitle == "Redo")
        history.undo()
        #expect(draft.title == "Notes")
        #expect(history.redoCount == 1 && history.redoMenuItemTitle == "Redo Rename")
        #expect(history.redoActionIsDiscardable == false)
        history.redo()
        #expect(draft.title == "Agenda" && history.redoCount == 0)
        #expect(draft.changes == ["edit", "undo", "redo"])
        #expect(!history.isUndoing && !history.isRedoing)
    }

    @Test func selectionSnapshotsAreIndependentOfLaterMutations() {
        let selected = NSHashTable<NSString>()
        let pinned = NSHashTable<NSString>()
        selected.add("agenda")
        selected.add("notes")
        pinned.add("notes")
        pinned.add("expenses")
        #expect(selected.intersects(pinned) && !selected.isSubset(of: pinned))
        selected.union(pinned)
        #expect(selected.count == 3 && pinned.isSubset(of: selected))
        selected.intersect(pinned)
        #expect(selected.setRepresentation == pinned.setRepresentation)
        let enumerator = selected.objectEnumerator()
        var iterator = NSFastEnumerationIterator(selected)
        selected.minus(pinned)
        #expect(selected.anyObject == nil)
        #expect(Set(enumerator.allObjects.compactMap { $0 as? NSString }) == Set(pinned))
        let snapshot = [iterator.next(), iterator.next()].compactMap { $0 as? NSString }
        #expect(Set(snapshot) == Set(pinned) && iterator.next() == nil)
        pinned.removeAllObjects()
        #expect(pinned.count == 0)
    }

    private final class ActivityDelegate: NSObject, NSUserActivityDelegate {}

    @Test func activityRestoresTheMergedDocumentState() throws {
        let activity = NSUserActivity()
        let delegate = ActivityDelegate()
        activity.delegate = delegate
        activity.userInfo = ["file": "notes", "line": 4]
        activity.becomeCurrent()
        activity.addUserInfoEntries(from: ["line": 8, "column": 5])
        activity.delegate?.userActivityWillSave(activity)
        let plist = try #require(activity._propertyList())
        activity.resignCurrent()
        activity.invalidate()
        let restored = try #require(NSUserActivity(_propertyList: plist))
        delegate.userActivityWasContinued(restored)
        #expect(restored.activityType == activity.activityType)
        #expect(restored.userInfo?["file"] as? String == "notes")
        #expect(restored.userInfo?["line"] as? Int == 8)
        #expect(restored.userInfo?["column"] as? Int == 5)
    }

    @Test func documentLabelsKeepArgumentOrderAcrossVariadicOverloads() {
        #expect(String.localizedStringWithFormat("%ld documents", 4) == "4 documents")
        #expect(String.localizedStringWithFormat("%ld/%ld", 3, 8) == "3/8")
        #expect(String.localizedStringWithFormat("%@: %ld", "line", 8) == "line: 8")
        #expect(String.localizedStringWithFormat("%ld %@", 2, "notes") == "2 notes")
        #expect(String.localizedStringWithFormat("%@.%@", "notes", "txt") == "notes.txt")
        #expect(String.localizedStringWithFormat("%@ %ld/%ld", "line", 4, 8) == "line 4/8")
        #expect(String(format: "%ld %@", 2, "notes") == "2 notes")
    }
}

extension DocumentEditingJourneyTests {
    @Test func readingAndSortingEditedProperties() {
        final class Document: NSObject { let entry = NSMutableDictionary(dictionary: ["rank": 3]) }
        let root = Document()
        let record = root.entry
        root.setValue(4, forKeyPath: "entry.rank")
        #expect(record["rank"] as? Int == 4)
        let sort = NSSortDescriptor(key: "rank", ascending: true) { lhs, rhs in
            guard let a = lhs as? NSNumber, let b = rhs as? NSNumber else { return .orderedSame }
            return a.compare(b)
        }
        #expect(sort.compare(record, to: NSDictionary(dictionary: ["rank": 5])) == .orderedAscending)
        let change = NSKeyValueChangeKey(rawValue: NSKeyValueChangeKey.newKey.rawValue)
        #expect(change == .newKey)
        var current: NSString? = "draft"
        withUnsafeMutablePointer(to: &current) { address in
            let ref = AutoreleasingUnsafeMutablePointer(address)
            #expect(ref.pointee == "draft")
            ref.pointee = "published"
        }
        #expect(current == "published")
    }

    @Test func formattingDocumentsWithExplicitParameterTypes() {
        struct FileID: CustomStringConvertible { let description: String }
        let stem = "notes.txt".prefix(5)
        let id = FileID(description: "42")
        let key: String.LocalizationValue = "\(stem) #\(id)"
        let locale = Locale(identifier: "en_US")
        #expect(String(localized: key, locale: locale) == "notes #42")
        let count: (String, Double) -> String = String.localizedStringWithFormat
        let prefix: (String, String, Int) -> String = String.localizedStringWithFormat
        let suffix: (String, Int, String) -> String = String.localizedStringWithFormat
        let pair: (String, String, String) -> String = String.localizedStringWithFormat
        let triple: (String, String, Int, String) -> String = String.localizedStringWithFormat
        #expect(count("%.0f", 4.0) == "4")
        #expect(prefix("%@ %ld", "line", 4) == "line 4")
        #expect(suffix("%ld %@", 4, "pages") == "4 pages")
        #expect(pair("%@.%@", "log", "txt") == "log.txt")
        #expect(triple("%@ %ld %@", "read", 4, "pages") == "read 4 pages")
        let index: (String, Int, Int) -> String = String.init(format:_:_:)
        #expect(index("%ld/%ld", 2, 9) == "2/9")
        let label: (String, String, Int) -> String = String.init(format:_:_:)
        #expect(label("%@ %ld", "line", 4) == "line 4")
        let style = Measurement<UnitTemperature>.FormatStyle(width: .abbreviated, usage: .person).locale(locale)
        #expect(style.locale == locale)
        let name = PersonNameComponents.FormatStyle(style: .medium).locale(locale)
        #expect(name.locale == locale)
    }

    @Test func markdownDataPreservesInlineIntent() throws {
        let result = try AttributedString(markdown: Data("**draft**".utf8))
        #expect(result.inlinePresentationIntent == .stronglyEmphasized)
        #expect(String(result.characters) == "draft")
    }
}
