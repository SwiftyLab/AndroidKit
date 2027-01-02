# Third-party SDKs

iOS SDKs ship as `.xcframework` binaries, or as source that imports Apple-only modules. Neither links on Android.
Replace each one with a **stand-in**: a Swift package with the same module name that declares the API the app uses.
Then the app's `import VendorSDK` and calls compile unchanged.

## Survey what the app uses

For each SDK, list the types, methods and properties the app's code uses: `grep -rn "VendorSDK\." <sources>`, plus
the types the files that import it use. Usually that's a small part of the SDK: configuration, a few calls, a
delegate or two. Declare only that part.

## Make the stand-in package

Keep the stand-ins in a package outside the app's sources (for example `ThirdPartyStandIns/` beside the
repository, or `Android/StandIns/`). Add one library product per module name:

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ThirdPartyStandIns",
    products: [
        .library(name: "VendorAnalytics", targets: ["VendorAnalytics"]),
        .library(name: "VendorPayments", targets: ["VendorPayments"]),
    ],
    dependencies: [.package(name: "AndroidKit", path: "../AndroidKit")],
    targets: [
        .target(name: "VendorAnalytics", dependencies: [.product(name: "OSLog", package: "AndroidKit")]),
        .target(name: "VendorPayments", dependencies: [.product(name: "UIKit", package: "AndroidKit")]),
    ]
)
```

Then add the products to the app's `Package.swift` targets that import them, for Android only.

## Pick a level for each SDK

| Level | When | How |
| --- | --- | --- |
| **Android SDK** | The vendor has an Android SDK and the feature matters on Android: payments, sign-in, push, crash reporting | Add the vendor's Maven coordinates to `DEPENDENCIES`. Call it through JNI, as AndroidKit's own services do, or through swift-java (see AndroidKit's swift-java section). Map the vendor's Android callbacks onto the iOS API's delegates and closures. |
| **Pure Swift** | The SDK wraps something Foundation can do: an HTTP API, a JSON format, a cache | Implement the calls with `URLSession` and `Codable`. |
| **No-op** | Analytics, attribution, A/B testing, marketing: features the app runs without | Accept the calls and do nothing. Log once at first use with `Logger`, so it's visible in logcat. Return what lets the app go on: `nil`, an empty list, the default variant. |

Make a no-op stand-in obvious. Name it in the report to the user, and log from it, so nobody ships an Android app
believing its analytics or payments work.

## Rules for stand-ins

- **Write them from the SDK's public interface**, the headers or `.swiftinterface` the app already compiles against,
  and from the vendor's documentation. Don't copy the vendor's implementation.
- **Match the module name exactly**, and the types' names and labels the app uses. Mark them `public`, with `open`
  where the app subclasses them.
- **Keep delegates and callbacks on the queues the iOS SDK documents**, usually the main queue, so the app's
  threading assumptions hold.
- **A UI component of an SDK**, such as a payment sheet or a consent dialog, becomes a `UIViewController` of the
  stand-in's own. It shows the vendor's Android UI through its SDK, or a plain UIKit stand-in.
- **SwiftPM packages with source** that the app depends on may build as they are. Try them before writing a
  stand-in. Many fail only on an `import` of an Apple module, which AndroidKit may have, or on a few
  `#if os(iOS)` branches.
