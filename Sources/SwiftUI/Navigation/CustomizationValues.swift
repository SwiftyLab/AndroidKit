import Foundation

/// The ways a person may customize a table column, as a set.
public struct TableColumnCustomizationBehavior: SetAlgebra, Sendable, Equatable, ExpressibleByArrayLiteral {
    public typealias Element = TableColumnCustomizationBehavior
    public typealias ArrayLiteralElement = TableColumnCustomizationBehavior

    private var bits: UInt8

    private init(bits: UInt8) { self.bits = bits }

    public init() { bits = 0 }

    public init(arrayLiteral elements: TableColumnCustomizationBehavior...) {
        bits = elements.reduce(0) { $0 | $1.bits }
    }

    public static var resize: TableColumnCustomizationBehavior { .init(bits: 1) }
    public static var reorder: TableColumnCustomizationBehavior { .init(bits: 2) }
    public static var visibility: TableColumnCustomizationBehavior { .init(bits: 4) }
    public static var all: TableColumnCustomizationBehavior { .init(bits: 7) }

    public func contains(_ member: TableColumnCustomizationBehavior) -> Bool {
        member.bits & bits == member.bits
    }

    public func union(_ other: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior {
        .init(bits: bits | other.bits)
    }

    public func intersection(_ other: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior {
        .init(bits: bits & other.bits)
    }

    public func symmetricDifference(_ other: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior {
        .init(bits: bits ^ other.bits)
    }

    public mutating func formUnion(_ other: TableColumnCustomizationBehavior) { bits |= other.bits }
    public mutating func formIntersection(_ other: TableColumnCustomizationBehavior) { bits &= other.bits }
    public mutating func formSymmetricDifference(_ other: TableColumnCustomizationBehavior) { bits ^= other.bits }

    @discardableResult
    public mutating func insert(_ newMember: TableColumnCustomizationBehavior) -> (inserted: Bool, memberAfterInsert: TableColumnCustomizationBehavior) {
        let present = contains(newMember)
        bits |= newMember.bits
        return (!present, newMember)
    }

    @discardableResult
    public mutating func remove(_ member: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior? {
        let shared = intersection(member)
        bits &= ~member.bits
        return shared.bits == 0 ? nil : shared
    }

    @discardableResult
    public mutating func update(with newMember: TableColumnCustomizationBehavior) -> TableColumnCustomizationBehavior? {
        let shared = intersection(newMember)
        bits |= newMember.bits
        return shared.bits == 0 ? nil : shared
    }
}

/// Saved tab-view customizations: per-tab visibility and per-section tab order.
///
/// The value is plain, codable data (suitable for `@AppStorage` or `@SceneStorage`). AndroidKit's tab
/// bar has no built-in editing UI, so changes come only from code that writes into the value.
public struct TabViewCustomization: Equatable, Sendable, Codable {
    public struct TabCustomization {
        fileprivate var sidebar: Visibility
        fileprivate var tabBar: Visibility

        public var sidebarVisibility: Visibility {
            get { sidebar }
            set { sidebar = newValue }
        }

        public var tabBarVisibility: Visibility { tabBar }
    }

    public struct SectionCustomization {
        fileprivate var order: [String]?

        public var tabOrder: [String]? { order }

        public mutating func resetTabOrder() { order = nil }
    }

    private var sidebar: [String: String] = [:]
    private var tabBar: [String: String] = [:]
    private var sectionOrders: [String: [String]] = [:]

    public init() {}

    private static func name(_ visibility: Visibility) -> String {
        switch visibility {
        case .automatic: "automatic"
        case .visible: "visible"
        case .hidden: "hidden"
        }
    }

    private static func visibility(_ name: String?) -> Visibility {
        switch name {
        case "visible": .visible
        case "hidden": .hidden
        default: .automatic
        }
    }

    public subscript(tab id: String) -> TabCustomization {
        get {
            TabCustomization(sidebar: Self.visibility(sidebar[id]), tabBar: Self.visibility(tabBar[id]))
        }
        set {
            sidebar[id] = newValue.sidebar == .automatic ? nil : Self.name(newValue.sidebar)
            tabBar[id] = newValue.tabBar == .automatic ? nil : Self.name(newValue.tabBar)
        }
    }

    public subscript(sidebarVisibility id: String) -> Visibility {
        get { self[tab: id].sidebarVisibility }
        set { self[tab: id].sidebarVisibility = newValue }
    }

    public subscript(section id: String) -> SectionCustomization {
        get { SectionCustomization(order: sectionOrders[id]) }
        set { sectionOrders[id] = newValue.order }
    }

    public subscript(sectionID id: String) -> [String]? { sectionOrders[id] }

    public mutating func resetVisibility() {
        sidebar.removeAll()
        tabBar.removeAll()
    }

    public mutating func resetSectionOrder() { sectionOrders.removeAll() }

    public mutating func resetSectionOrder(for sectionID: String) { sectionOrders[sectionID] = nil }
}
