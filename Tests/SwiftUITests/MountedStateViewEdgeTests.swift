import Foundation
import Testing
import UniformTypeIdentifiers
@testable import SwiftUI
@testable import UIKit

private struct ParcelTicket: Transferable, Equatable {
    let title: String

    static var transferRepresentation: some TransferRepresentation {
        TicketEnvelope()
    }
}

private struct TicketEnvelope: TransferRepresentation {
    typealias Item = ParcelTicket

    var body: some TransferRepresentation {
        TicketText()
    }
}

private struct TicketText: TransferRepresentation, _TransferEntryProviding {
    typealias Item = ParcelTicket
    typealias Body = Never

    func _transferEntries() -> [Any] {
        [_TransferEntry<ParcelTicket>(contentType: .utf8PlainText,
                                     export: { Data($0.title.utf8) },
                                     importData: { ParcelTicket(title: String(decoding: $0, as: UTF8.self)) })]
    }
}

private struct ModalTabContent: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button("Close tab group") { dismiss() }
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct MountedStateViewEdgeTests {
        @Test func dismissInsideTheFirstTabDismissesThePresentedTabController() async throws {
            let host = Hosted(Text("Overview"))
            let tabs = UITabBarController()
            let sheet = UIHostingController(rootView: ModalTabContent())
            tabs.viewControllers = [sheet, UIViewController()]
            host.controller.present(tabs, animated: false)
            await host.settle()
            #expect(host.controller.presentedViewController === tabs)
            #expect(sheet.tabBarController === tabs && sheet.navigationController == nil)
            let close = try #require(host.all(_ButtonControl.self, in: sheet.view).first)
            close.sendActions(for: .touchUpInside)
            await host.finishTransitions()
            #expect(host.controller.presentedViewController == nil)
            #expect(tabs.presentingViewController == nil)
            #expect(tabs.selectedViewController === sheet)
            #expect(host.texts == ["Overview"])
        }

        @Test func observerLifetimeFollowsTheOwnerAndAStorageRemountReadsTheNewStore() throws {
            let firstName = "test.first." + UUID().uuidString
            let secondName = "test.second." + UUID().uuidString
            let a = try #require(UserDefaults(suiteName: firstName))
            let b = try #require(UserDefaults(suiteName: secondName))
            let key = "priority"
            let storage = AppStorage(wrappedValue: 1, key)
            defer {
                storage.box.link = nil
                a.removePersistentDomain(forName: firstName)
                b.removePersistentDomain(forName: secondName)
            }
            b.set(7, forKey: key)
            weak var previous: _AppStorageLink?
            weak var focus: _FocusedValuesObserver?
            do {
                let node = ViewNode()
                node.environment.defaultAppStorage = a
                storage._install(in: node, key: key)
                previous = storage.box.link
                let focused = _FocusedValuesObserver(node: node)
                focus = focused
                node.storage["focus"] = focused
                #expect(previous?.store === a && storage.wrappedValue == 1)
                storage.wrappedValue = 4
                #expect(a.integer(forKey: key) == 4)
                #expect(focus?.node === node)
            }
            #expect(focus == nil)
            let replacement = ViewNode()
            replacement.environment.defaultAppStorage = b
            storage._install(in: replacement, key: key)
            #expect(previous == nil)
            #expect(storage.wrappedValue == 7)
            storage.wrappedValue = 9
            #expect(a.integer(forKey: key) == 4 && b.integer(forKey: key) == 9)
        }

        @Test func detachedGraphReleasesItsNodesAndAnIdentityWithoutAChildDoesNotMeasure() throws {
            weak var retained: ViewNode?
            do {
                let graph = ViewHost()
                let slot = IdentifiedNode()
                #expect(slot.children.isEmpty)
                #expect(slot.layoutPriority == 0)
                #expect(slot.sizeThatFits(.unspecified) == .zero)
                graph.setRootView(Text("Parcel").frame(width: 70, height: 24).id(1))
                let root = try #require(graph.root as? IdentifiedNode)
                retained = root
                #expect(root.currentID == AnyHashable(1))
                let first = try #require(root.child)
                graph.setRootView(Text("Destination").frame(width: 110, height: 32).id(2))
                #expect(!first.isMounted)
                #expect(graph.sizeThatFits(.unspecified) == CGSize(width: 110, height: 32))
            }
            #expect(retained == nil)
        }

        @Test func anUnlabelledRingAndAnOpenGaugeOmitTheCurrentValue() {
            let gauge = Gauge(value: 0.5) { Text("Capacity") }
            let closed = Hosted(gauge.gaugeStyle(AccessoryCircularCapacityGaugeStyle()))
            #expect(closed.texts.isEmpty)
            #expect(!closed.shapeFrames().isEmpty)
            let open = Hosted(gauge.gaugeStyle(AccessoryCircularGaugeStyle()))
            #expect(!open.shapeFrames().isEmpty)
            let labelled = Hosted(Gauge(value: 0.5) {
                Text("Capacity")
            } currentValueLabel: {
                Text("50%")
            }.gaugeStyle(AccessoryCircularCapacityGaugeStyle()))
            #expect(labelled.texts == ["50%"])
        }

        @Test func transitionPreferenceCanBeOverriddenWithoutChangingTheSystemDefault() {
            let system = UIAccessibility.prefersCrossFadeTransitions
            var environment = EnvironmentValues()
            #expect(environment.accessibilityPrefersCrossFadeTransitions == system)
            environment.accessibilityPrefersCrossFadeTransitions = !system
            #expect(environment.accessibilityPrefersCrossFadeTransitions == !system)
            #expect(EnvironmentValues().accessibilityPrefersCrossFadeTransitions == system)
            var base = Transaction()
            #expect(base.scrollTargetAnchor == nil)
            base.scrollTargetAnchor = .bottom
            var copy = base
            copy.scrollTargetAnchor = .leading
            #expect(base.scrollTargetAnchor == .bottom && copy.scrollTargetAnchor == .leading)
        }

        @Test func aCompositeTransferRepresentationRoundTripsTheEmbeddedItem() async throws {
            let ticket = ParcelTicket(title: "Café — Gate 4")
            #expect(ticket.exportedContentTypes() == [.utf8PlainText])
            #expect(ticket.importedContentTypes() == [.utf8PlainText])
            let packet = try await ticket.exported(as: .utf8PlainText)
            #expect(packet == Data(ticket.title.utf8))
            let restored = try await ParcelTicket(importing: packet, contentType: .utf8PlainText)
            #expect(restored == ticket)
        }

        @Test func taskAndGeometryKeysDistinguishEquatableValuesEvenWhenHashesCollide() {
            struct Cell: Equatable { let id: Int }
            let values = [Cell(id: 1), Cell(id: 2), Cell(id: 1)]
            #expect(Set(values.map { EquatableBox($0) }).count == 2)
            #expect(Set(values.map { _EquatableBox($0) }).count == 2)
        }
    }
}

private struct IndirectPreferences: DynamicProperty, CustomReflectable {
    let enabled = Environment(\.isEnabled)
    let scale = Environment(\.displayScale)

    var customMirror: Mirror {
        Mirror(self, unlabeledChildren: [enabled as Any, scale as Any], displayStyle: .struct)
    }
}

extension SwiftUISharedStateTests.MountedStateViewEdgeTests {
    @Test func environmentLinksRebindAcrossUnnamedReflectedChildren() {
        let preferences = IndirectPreferences()
        #expect(preferences.enabled.wrappedValue)
        let node = ViewNode()
        node.environment.isEnabled = false
        node.environment.displayScale = 2
        DynamicProperties.install(preferences, in: node)
        #expect(!preferences.enabled.wrappedValue && preferences.scale.wrappedValue == 2)
        let replacement = ViewNode()
        replacement.environment.isEnabled = true
        replacement.environment.displayScale = 3
        DynamicProperties.install((preferences, 1), in: replacement)
        #expect(preferences.enabled.wrappedValue && preferences.scale.wrappedValue == 3)
    }

    @Test func alphaOffsetMakesTransparentPixelsVisibleBeforeMasking() {
        var buffer = _PixelBuffer(width: 2, height: 1, pixels: [0, 0, 0, 0, 0, 0, 255, 255])
        var color = ColorMatrix()
        color.r5 = 1
        buffer.apply(.colorMatrix(color), scale: 1)
        #expect(buffer.pixels == [0, 0, 0, 0, 255, 0, 255, 255])
        color.a5 = 0.5
        buffer.apply(.colorMatrix(color), scale: 1)
        #expect(buffer.pixels == [128, 0, 0, 128, 255, 0, 255, 255])
        buffer.mask(by: [0.5, 0])
        #expect(buffer.pixels == [64, 0, 0, 64, 0, 0, 0, 0])
    }

    @Test func timelineContentWithNoOwnerCanInvalidateBeforeMounting() {
        let date = Date(timeIntervalSinceReferenceDate: 120)
        let context = TimelineViewDefaultContext(date: date, cadence: .minutes)
        context.invalidateTimelineContent()
        #expect(context.cadence > .seconds && context.date == date)
        let timeline = TimelineView(.everyMinute) { value in Text(verbatim: String(Int(value.date.timeIntervalSinceReferenceDate))) }
        let host = Hosted(timeline.content(context))
        #expect(host.texts == ["120"])
    }
}
