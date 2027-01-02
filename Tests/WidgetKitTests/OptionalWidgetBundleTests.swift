import Testing
@testable import WidgetKit

@MainActor @Suite struct OptionalWidgetBundleTests {
    @Test func unavailableOptionalWidgetsDoNotIntroduceAnInstalledConfiguration() throws {
        let absent = WidgetBundleBuilder.buildOptional(nil)
        let group = try #require(absent as? _WidgetGroup)
        #expect(_WidgetGroup.widgets(in: group).isEmpty)
        let configuration = group.body.configurationDisplayName(String("Disabled"))
        #expect(configuration is EmptyWidgetConfiguration)
        let available = WidgetBundleBuilder.buildLimitedAvailability(DateWidget())
        let present = WidgetBundleBuilder.buildOptional(available)
        let bundle = WidgetBundleBuilder.buildBlock(absent, present, HeadlineWidget())
        let widgets = _WidgetGroup.widgets(in: bundle)
        #expect(widgets.count == 2 && widgets.first is DateWidget && widgets.last is HeadlineWidget)
        let info = WidgetInfo(configuration: nil, family: .systemSmall, kind: "date")
        #expect(info.kind == "date" && info.family == .systemSmall)
        #expect(info.id == info)
    }
}
