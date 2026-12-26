// Each <Framework>Exports.swift file imports only that framework and uses Foundation's types, so that it builds
// at all is most of the test: iOS's frameworks re-export Foundation, and code that imports only one of them relies on
// it. This file imports only Testing, so it sees none of them.
import Testing

@Suite struct ReexportTests {
    @Test func everyFrameworkBringsFoundation() {
        let results: [(String, [String])] = [
        ("UIKit", foundationThroughUIKit()),
        ("SwiftUI", foundationThroughSwiftUI()),
        ("QuartzCore", foundationThroughQuartzCore()),
        ("CoreGraphics", foundationThroughCoreGraphics()),
        ("CoreLocation", foundationThroughCoreLocation()),
        ("UserNotifications", foundationThroughUserNotifications()),
        ("UserNotificationsUI", foundationThroughUserNotificationsUI()),
        ("PassKit", foundationThroughPassKit()),
        ("Contacts", foundationThroughContacts()),
        ("ContactsUI", foundationThroughContactsUI()),
        ("EventKit", foundationThroughEventKit()),
        ("EventKitUI", foundationThroughEventKitUI()),
        ("CoreMedia", foundationThroughCoreMedia()),
        ("CoreImage", foundationThroughCoreImage()),
        ("AVFoundation", foundationThroughAVFoundation()),
        ("AVKit", foundationThroughAVKit()),
        ("Photos", foundationThroughPhotos()),
        ("PhotosUI", foundationThroughPhotosUI()),
        ("CoreTelephony", foundationThroughCoreTelephony()),
        ("DeviceCheck", foundationThroughDeviceCheck()),
        ("AppTrackingTransparency", foundationThroughAppTrackingTransparency()),
        ("AdSupport", foundationThroughAdSupport()),
        ("MetricKit", foundationThroughMetricKit()),
        ("Accessibility", foundationThroughAccessibility()),
        ("AppIntents", foundationThroughAppIntents()),
        ("Intents", foundationThroughIntents()),
        ("WidgetKit", foundationThroughWidgetKit()),
        ("CoreSpotlight", foundationThroughCoreSpotlight()),
        ("Messages", foundationThroughMessages()),
        ("MessageUI", foundationThroughMessageUI()),
        ("StoreKit", foundationThroughStoreKit()),
        ("SafariServices", foundationThroughSafariServices()),
        ("WebKit", foundationThroughWebKit()),
        ("MapKit", foundationThroughMapKit()),
        ("LinkPresentation", foundationThroughLinkPresentation()),
        ("UniformTypeIdentifiers", foundationThroughUniformTypeIdentifiers()),
        ("CoreData", foundationThroughCoreData()),
        ("Symbols", foundationThroughSymbols()),
        ("OSLog", foundationThroughOSLog()),
        ]
        for (framework, values) in results {
            #expect(Array(values.prefix(5)) == ["0.0", "a", "Hello", "3", "true"], "\(framework)")
        }
        for (framework, values) in results where !["OSLog", "UniformTypeIdentifiers", "CoreGraphics"].contains(framework) {
            #expect(values.contains("GET"), "\(framework) brings FoundationNetworking")
            #expect(values.contains("tapped:"), "\(framework) brings UIKitFoundationShims")
        }
    }

    @Test func localAuthenticationBringsFoundation() {
        #expect(foundationThroughLocalAuthentication() == ["com.apple.LocalAuthentication", "-5", "0.0", "300.0"])
    }

    @Test func developerToolsSupportStandsAlone() {
        #expect(typesThroughDeveloperToolsSupport() == ["1", "2"])
    }

    @Test func glkitBringsFoundationCoreGraphicsUIKitAndOpenGLES() {
        #expect(foundationThroughGLKit() == ["0.0", "a", "Hello", "3", "true", "1.0", "3.0", "0.0", "3"])
    }

    @Test func openGLESBringsFoundation() {
        #expect(foundationThroughOpenGLES() == ["0.0", "a", "3", "2"])
    }

    @Test func securityBringsCoreFoundationNames() {
        #expect(coreFoundationThroughSecurity() == ["true", "svce", "3", "-25300", "true", "1", "true"])
    }

    @Test func combineStandsAlone() {
        #expect(valuesThroughCombine() == ["CurrentValueSubject<Int, Never>", "2", "4"])
    }

    @Test func networkBringsDispatchAndSecurity() {
        #expect(dispatchAndSecurityThroughNetwork() == ["reexport.network", "0", "127.0.0.1:80"])
    }

    @Test func coreTextBringsCoreGraphics() {
        #expect(geometryThroughCoreText() == ["CGPoint", "0.0"])
        #expect(fontsThroughCoreText() == ["14.0", "1751474532"])
    }

    @Test func compressionNames() {
        #expect(namesThroughCompression() == ["205", "compress", "true"])
    }

    @Test func declaredAgeRangeNames() {
        #expect(namesThroughDeclaredAgeRange() == ["18", "declaredAgeRangeRequired", "network"])
    }

    @Test func osLogSubmoduleImports() {
        #expect(loggingThroughOSLogSubmodule() == "Logger")
        #expect(loggingThroughOS() == "Logger")
    }
}
