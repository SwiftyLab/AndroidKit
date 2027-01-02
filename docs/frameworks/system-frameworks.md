[AndroidKit](../../README.md) / [Other frameworks](README.md)

# System frameworks

CoreTelephony, DeviceCheck, AppTrackingTransparency and AdSupport, MetricKit, LinkPresentation, DeclaredAgeRange and
the Accessibility framework.

On this page:

- [CoreTelephony](#coretelephony)
- [DeviceCheck](#devicecheck)
- [AppTrackingTransparency and AdSupport](#apptrackingtransparency-and-adsupport)
- [MetricKit](#metrickit)
- [LinkPresentation](#linkpresentation)
- [DeclaredAgeRange](#declaredagerange)
- [Accessibility framework](#accessibility-framework)

## CoreTelephony

`CTTelephonyNetworkInfo` (`serviceSubscriberCellularProviders`, `serviceCurrentRadioAccessTechnology`,
`dataServiceIdentifier`, `delegate`, the update notifier, and the deprecated single-SIM properties) and `CTCarrier`
(`carrierName`, `mobileCountryCode`, `mobileNetworkCode`, `isoCountryCode`, `allowsVOIP`), from `TelephonyManager`
through the same services as Network: `getSimOperatorName`, `getSimOperator` and `getSimCountryIso` while the SIM is
ready, and `getDataNetworkType` mapped to the `CTRadioAccessTechnology…` constants. Both are read again whenever the
default network changes: a new technology posts `CTServiceRadioAccessTechnologyDidChange` with the service's
identifier (and the typed `RadioAccessTechnologyDidChangeMessage` once an app has named
`.radioAccessTechnologyDidChange`), and a new carrier calls `serviceSubscriberCellularProvidersDidUpdateNotifier` on
the main queue.

<details>
<summary>More about CoreTelephony</summary>

Also: `CTSubscriberInfo.subscribers()` and `CTSubscriber` (`identifier`, `isSIMInserted` from the SIM's state),
`CTCellularData` (`restrictedState` and its notifier, from Data Saver: `restricted` while it restricts the app's
data, `RESTRICT_BACKGROUND_STATUS_ENABLED`), `CTCellularPlanProvisioning.supportsEmbeddedSIM` and
`supportsCellularPlan()` (`EuiccManager.isEnabled()`), the plan values (`CTCellularPlanProvisioningRequest` and
`CTCellularPlanProperties` with secure coding, `CTCellularPlanCapability`, `CTCellularPlanProvisioningAddPlanResult`),
the plan status and Quick Switch enums, `CTError` with the `kCTErrorDomain…` constants, and `CTCallCenter`
(`callEventHandler`, `currentCalls`) with `CTCall` (`callID`, `callState`, one of the `CTCallState…` strings). The
calls come from `TelephonyManager`'s call state, through
[CallStateBridge.java](../../Android/java/com/soumyamahunt/androidkit/CallStateBridge.java): a
`TelephonyCallback.CallStateListener` on Android 12 and later, a `PhoneStateListener` before. Events go to the
handler on a global queue, as on iOS. Tests can set `NetworkServices.callStateOverride` (UIKitPlatform) to a fake
`CallStateService`.

</details>

<details>
<summary>Limits (11 items)</summary>

- **One SIM.** The dictionaries have one entry, for the default data SIM, under the identifier iOS gives the first,
  and `subscribers()` has one subscriber. A locked SIM reads as not inserted. The data service never changes, so
  the delegate's `dataServiceIdentifierDidChange(_:)` isn't called.
- **The radio technology needs `READ_PHONE_STATE`.** It's only read when the app has been granted it; otherwise
  `serviceCurrentRadioAccessTechnology` is nil. 5G non-standalone reads as LTE.
- **Changes are seen with network changes.** Android tells apps when the network changes, not the radio, so a
  technology change within one network (LTE to 5G on the same connection) shows only at the next network change.
- **Values are read on the main thread.** Off it, the values last read there are returned (nil until the services
  have started). `supportsEmbeddedSIM` is false until it's been read once on the main thread.
- **No carrier tokens.** `CTSubscriber.carrierToken` is nil and `refreshCarrierToken()` returns false: carrier tokens
  come with Apple's carrier entitlement.
- **Cellular data means Data Saver.** Android has no per-app cellular switch apps can read; `CTCellularData` is
  `restrictedStateUnknown` until the system has reported the network, or without `ACCESS_NETWORK_STATE`.
- **Unavailable on Android** (a use doesn't compile): `CTCellularPlanStatus` (cellular plan status tokens are an
  Apple carrier service) and `CTQuickSwitchManager` (moving a phone number between Apple devices).
- **Calls are made up from the phone's state.** Android tells apps whether the phone is idle, ringing or off the
  hook, not about each call, so: a ring is a new call (`CTCallStateIncoming`), answering it makes it
  `CTCallStateConnected`, going off the hook from idle is an outgoing call reported `CTCallStateDialing` and at once
  `CTCallStateConnected` (Android doesn't say when the other side answers), and going idle disconnects every call.
  A second call that rings during one is a new incoming call, but when one of two calls ends nothing is reported
  until both have. Call identifiers are made up and last for the call. A call going on when the center is made is in
  `currentCalls` without an event. VoIP calls (`ConnectionService` apps) show only when they use the phone's call
  state.
- **Calls need `READ_PHONE_STATE` on Android 12 and later.** The app declares it and asks for it (iOS asks nothing);
  without it there are no calls or events. Before Android 12 no permission is needed. Without the services
  (`hasCode="false"`, `NDKPlatform.servicesFactory = nil`, or off Android) there are none either.
- **Network slices are Android 13's prioritized networks.** `CTSlicingManager` asks `ConnectivityManager` for a
  cellular network with `NET_CAPABILITY_PRIORITIZE_LATENCY` (gaming, communication, mission critical) or
  `NET_CAPABILITY_PRIORITIZE_BANDWIDTH` (streaming), through
  [NetworkSlicingBridge.java](../../Android/java/com/soumyamahunt/androidkit/NetworkSlicingBridge.java), and binds the
  process to it (`bindProcessToNetwork`) until `disableSlicing()`. On Android 14 and later a latency slice the carrier
  sells as a premium capability is bought first, with the carrier's prompt. The app declares
  `CHANGE_NETWORK_STATE`, and on Android 14 and later the capabilities it uses
  (`android.net.PROPERTY_SELF_CERTIFIED_NETWORK_CAPABILITIES`) and `READ_BASIC_PHONE_STATE` for the purchase. Android
  says little about what the carrier offers: `availableSliceAppCategories` lists the categories of the default
  network's slice, of the slice the app holds and, on Android 14 and later, of the latency slice it can buy; a slice
  the carrier provides only on request isn't listed. The slice's `trafficClass` is nil. Activating throws in
  `NSPOSIXErrorDomain`: `ENETUNREACH` when the carrier gives no network within 10 seconds, `EPERM` when the app may
  not ask for it, `ECANCELED` when the purchase is declined. Below Android 13, or without the services, there are no
  categories and activating throws `ENOTSUP`. Tests can set `NetworkServices.slicingOverride` (UIKitPlatform).
- **Not provided yet:** adding and updating plans (`CTCellularPlanProvisioning.addPlan`, `update`; Android lets
  carrier apps download profiles through `EuiccManager`).

</details>

## DeviceCheck

`DCDevice` (`current`, `isSupported`, `generateToken`), `DCAppAttestService` (`shared`, `isSupported`,
`generateKey`, `attestKey(_:clientDataHash:)`, `generateAssertion(_:clientDataHash:)`), each with its completion
handler and `async` forms, `DCError` with its codes and `DCErrorDomain`. An `NSError` in `DCErrorDomain` casts to
`DCError` (`as? DCError`, `catch let error as DCError`), as it does on iOS.

<details>
<summary>More about DeviceCheck</summary>

Android has no DeviceCheck. The answers come from providers: `DCDevice.provider` (a `DeviceCheckProvider`) and
`DCAppAttestService.provider` (an `AppAttestProvider`).

App Attest's default, `KeystoreAppAttestProvider`, uses the Android Keystore's key attestation, which is part of
Android and needs no Play library:

- `generateKey()` returns a new key ID: 32 random bytes, base64.
- `attestKey(_:clientDataHash:)` makes a P-256 key in the Keystore (StrongBox where the device has one) with
  `clientDataHash` as the attestation challenge. It returns a CBOR attestation object in WebAuthn's `android-key`
  format: `fmt`, `attStmt` (`alg` -7, `sig`, and `x5c`, the Keystore's certificate chain, which carries the
  challenge in its leaf) and `authData`. `authData` holds the SHA-256 of the app's package name, the flags, a zero
  counter, and the credential: the key ID and the COSE public key. `sig` is ECDSA with SHA-256 over `authData`
  followed by `clientDataHash`.
- `generateAssertion(_:clientDataHash:)` returns CBOR `signature` and `authenticatorData` (the package name's hash,
  the flags, and a counter that goes up by one each time), signed the same way.

A server checks these as a WebAuthn `android-key` attestation and assertion: the chain up to Google's hardware
attestation root, the challenge in the leaf, the key in the leaf matching the COSE key, and the signature.

DCDevice's default, `PlayIntegrityDeviceCheckProvider`, gets device tokens from Google's Play Integrity API when the
app depends on `com.google.android.play:integrity` (see [Play libraries](../uikit/packaging.md#play-libraries)):
`generateToken()` returns a classic integrity token, a JWE, for a fresh nonce, as UTF-8 bytes. The app's server
decrypts it, or has Google's `decodeIntegrityToken` do so, and checks its verdicts, as it sends a DeviceCheck token
to Apple. An app that isn't distributed through Google Play names its Google Cloud project with the number under
`PlayIntegrityCloudProjectNumber` in its Info.plist. Play's network and server errors are
`DCError.serverUnavailable`, and a device without the Play Store or Play services `featureUnsupported`. Without the
library, `isSupported` is false and every call throws `DCError.featureUnsupported`, as `UnsupportedDeviceCheckProvider`
does.

</details>

<details>
<summary>Limits (5 items)</summary>

- **Play Integrity tokens.** `DCDevice`'s tokens are Play Integrity tokens, which a server reads with Google's API,
  not Apple's; there are no per-device bits to query or update, so Apple's two-bit state has no counterpart. Without
  the Play Integrity library, `DCDevice` is unsupported.
- **Different attestations.** App Attest's attestations and assertions are WebAuthn `android-key` objects that chain
  to Google's attestation root, not Apple's. A server checks them as such, with the package name in place of the
  team and bundle ID.
- **A key is made when it's attested.** Android puts the challenge into a key's certificate when it makes the key,
  so `generateKey()` only reserves an ID. The ID isn't derived from the public key, as it is on iOS.
- **Secure hardware only.** App Attest is supported only where the Keystore keeps keys in a TEE or StrongBox.
  Elsewhere `isSupported` is false, as on devices without a Secure Enclave.
- **Completion handlers** run on a task's thread, not a particular queue.

</details>

## AppTrackingTransparency and AdSupport

`ATTrackingManager.trackingAuthorizationStatus`, `requestTrackingAuthorization(completionHandler:)` and its `async`
form, `requestTrackingAuthorization(preferExpandedInterface:additionalInformationAction:)` with a completion handler
or `async`, with `AuthorizationStatus`; `ASIdentifierManager.shared().advertisingIdentifier` and the deprecated
`isAdvertisingTrackingEnabled`.

<details>
<summary>More about AppTrackingTransparency and AdSupport</summary>

Android has no App Tracking Transparency prompt, and its advertising ID comes from Google Play services. The
default providers ask Play services, through AndroidKit's AdvertisingIdBridge, which binds Play services'
advertising ID service itself, so the app needs no Play services library:

- `ATTrackingManager.trackingAuthorizationStatus` is `.authorized` when there's an advertising ID and the user
  allows ads personalization, `.denied` when they opted out or deleted the ID, and `.restricted` without Play
  services (or off Android). Asking shows nothing: it reads the user's choice again.
- `ASIdentifierManager.shared().advertisingIdentifier` is Play services' advertising ID while tracking is
  authorized, and all zeros otherwise, as on iOS.

The app's manifest needs the `com.google.android.gms.permission.AD_ID` permission (Android 13 and later give all
zeros without it, which reads as `.denied`) and a `<queries>` entry for the
`com.google.android.gms.ads.identifier.service.START` action (Android 11's package visibility):

```xml
<uses-permission android:name="com.google.android.gms.permission.AD_ID" />
<queries>
    <intent><action android:name="com.google.android.gms.ads.identifier.service.START" /></intent>
</queries>
```

Both are providers the app can replace: `ATTrackingManager.provider` (a `TrackingAuthorizationProvider`, such as
one backed by a consent dialog) and `ASIdentifierManager.provider` (an `AdvertisingIdentifierProvider`).
`DefaultTrackingAuthorizationProvider` (a fixed status) and `ZeroAdvertisingIdentifierProvider` keep an app from
tracking at all.

</details>

<details>
<summary>Limits (4 items)</summary>

- **The expanded prompt is the provider's too.** A provider gets `preferExpandedInterface` and the "learn more"
  action, and decides whether to show more and when to call the action; by default it asks as the plain request does
  and never calls it.
- **There's no prompt.** `requestTrackingAuthorization` reads the user's ads choice in Play services, and never
  returns `.notDetermined`; the status is `.notDetermined` only on the main thread before Play services first
  answers, because asking blocks and is done in the background there (the advertising identifier is all zeros
  until then). An answer is kept for a minute.
- **An opt-out is `.denied`.** Android's "opt out of ads personalization" (before Android 12) still gives an ID,
  which AndroidKit doesn't give out, as iOS gives zeros when tracking is denied.
- **Completion handlers** run on a task's thread, not the main queue.

</details>

## MetricKit

Both APIs: the newer Swift one (`MetricManager` with its `metricReports` and `diagnosticReports` async sequences,
`MetricReport`, `DiagnosticReport`, the metric and diagnostic structs, `MetricGroup`, `Histogram`, the units,
`trackLaunchTask`) and the older classes (`MXMetricManager` with subscribers and past payloads, `MXMetricPayload`
with every metric class, `MXDiagnosticPayload` with crash, hang, CPU, disk-write and launch diagnostics,
`MXCallStackTree`, `MXMetaData`, `MXHistogram`, `MXAverage`, `extendLaunchMeasurement`, `makeLogHandle`).

<details>
<summary>More about MetricKit</summary>

What's reported comes from Android itself:

- **Diagnostics** come from the exit records Android keeps for the app (`ActivityManager`'s
  `getHistoricalProcessExitReasons`, through `UIKitPlatform`'s `AppExitServices`): a crash becomes a crash
  diagnostic (its description as the termination reason), a native crash one with its signal (`SIGSEGV` and `SIGBUS`
  as bad access), and an ANR a hang diagnostic. Each exit is reported once, at the next launch, as on iOS.
- **A daily metric report**, once at least 24 hours have passed since the last one (the first covers the 24 hours
  before it): CPU time and peak memory (`getrusage`), logical disk writes (`/proc/self/io`), the app's disk use
  (its files and binaries), foreground and background exit counts by reason from the exit records, and the extended
  launch tasks' durations. The app's version, the device model and the OS build come from `Bundle` and Android's
  system properties.
- **Launch tasks** (`trackLaunchTask`, `extendLaunchMeasurement`) are checked as on iOS: at most 16, with unique
  IDs, started within the launch window.

Reports are delivered to subscribers and the sequences when the app starts and then hourly, and the past ones are
replayed to new observers.

</details>

<details>
<summary>Limits (4 items)</summary>

- **Android 11 and later** for diagnostics and exit counts; on older versions, reports only have what the process
  measures itself.
- **No call stacks, signposts or states.** Diagnostics carry empty call stack trees (Android's tombstones and ANR
  traces aren't readable as frames), a hang's duration is Android's 5 s ANR threshold, `mxSignpost` and the signpost
  metrics aren't provided (the `os` module has no signpost types), and state-reporting domains are kept but never
  filled (`ReportedState.stableMetadata` needs a StateReporting module AndroidKit doesn't have).
- **Not measured:** GPU time, display luminance, cellular conditions, location activity, network transfer, launch
  and resume times, hitches and scroll times are reported as zero or empty.
- **Process-level numbers.** CPU, memory and disk writes are measured for the running process, not summed over the
  day's launches.

</details>

## LinkPresentation

`LPLinkMetadata` (`originalURL`, `url`, `title`, `iconProvider`, `imageProvider`, `videoProvider`,
`remoteVideoURL`, `NSCopying`), `LPMetadataProvider` (`startFetchingMetadata(for:)` with a URL or a request, with a
completion handler or `async`, `cancel()`, `timeout`, `shouldFetchSubresources`), `LPError` with `LPErrorDomain`,
and a minimal `LPLinkView` (in UIKit). Share sheet items can return metadata from
`activityViewControllerLinkMetadata(_:)`, which `UIActivityItemProvider` subclasses can override.

<details>
<summary>More about LinkPresentation</summary>

`LinkMetadata` is the same metadata as a value ([LinkMetadata.swift](../../Sources/LinkPresentation/LinkMetadata.swift)):
`url`, `originalURL`, `title` and `remoteVideo`, `init(url:)`, `init(fetching:timeout:includeSubresources:)` with a URL
or a request (the provider's fetch, so the same errors), `init(_:)` from an `LPLinkMetadata` (nil without a URL), and
`Codable`, which keeps the icon and image bytes. `LinkMetadata.Attachment` names the image, icon and video.

The provider loads the page with `URLSession` and reads its head: the title from `og:title`, `twitter:title` or
`<title>`; the image from `og:image` or `twitter:image`; the video URL from `og:video`; the icon from
`apple-touch-icon`, else `icon` (SVG last), else `/favicon.ico`. With `shouldFetchSubresources` (the default) it
downloads the icon and image and puts their bytes in item providers under their image type, which
`loadObject(ofClass: UIImage.self)` and `loadDataRepresentation(forTypeIdentifier:)` read. A URL that is itself an
image becomes the image. The page's charset comes from the response, else a `<meta charset>`, else UTF-8.

</details>

<details>
<summary>Limits (5 items)</summary>

- **A simple reader, no JavaScript.** Pages that build their head in script, or need cookies or a login, give
  what their HTML has. Only the first megabyte of a page is read, and only common named entities are decoded.
- **A provider fetches once:** a second fetch fails with `LPError.unknown` (iOS raises an exception). Only `http`,
  `https` and `file` URLs are fetched; others fail with `.metadataFetchNotAllowed`.
- **No video downloads:** `videoProvider` stays nil. No `NSSecureCoding` for `LPLinkMetadata`.
- **`LinkMetadata`'s media need CoreTransferable,** which AndroidKit doesn't have: `media(_:as:)`,
  `containsMedia(_:exportableAs:)`, `setMedia(_:for:)` and the `Transferable` conformance aren't provided. Encoding
  one made from an `LPLinkMetadata` reads its item providers then, waiting up to ten seconds for each.
- **`LPLinkView`** is a card with the image, icon, title and host that opens the URL when tapped, not iOS's
  layouts; it has no `UIContextMenuInteraction` or size classes of its own.

</details>

## DeclaredAgeRange

`AgeRangeService.shared.requestAgeRange(ageGates:_:_:in:)` with its `Response` (`.sharing(range:)`,
`.declinedSharing`), `AgeRange` (`lowerBound`, `upperBound`, `ageRangeDeclaration`, `activeParentalControls`),
`ParentalControls`, `AgeRangeDeclaration` (with `.confirmed` and the deprecated cases) and `Error` (`.invalidRequest`,
`.notAvailable`, `.invalidAccount`, `.declinedOnboarding`, `.network`). The age gates are checked (at least 1,
ascending) before the provider is asked. `isEligibleForAgeFeatures`, `requiredRegulatoryFeatures` (a set of
`RegulatoryFeature`) and `showSignificantUpdateAcknowledgment(in:updateDescription:)` ask the provider too. In
SwiftUI, the environment's `requestAgeRange` and `showSignificantUpdateAcknowledgment` actions do the same over the
app's foreground window scene (its key window's top view controller), and throw `.notAvailable` when there's none.

<details>
<summary>More about DeclaredAgeRange</summary>

Android's counterpart is Google Play's Age Signals API. The default `AgeRangeService.provider` (an
`AgeRangeProvider`), `PlayAgeSignalsProvider`, calls it when the app depends on `com.google.android.play:age-signals`
(see [Play libraries](../uikit/packaging.md#play-libraries)):

- `requestAgeRange` asks the user to share their age signals. When they do, Play's age range is reported against
  the app's gates, as iOS reports it: the lower bound is the highest gate at or under Play's, and the upper bound one
  under the lowest gate above Play's, so a range that straddles a gate is reported as the wider one. A refusal is
  `.declinedSharing`, and an account that has yet to verify its age throws `.declinedOnboarding`.
- `isEligibleForAgeFeatures` is whether Play says an age feature applies to the user, and
  `requiredRegulatoryFeatures` has `.declaredAgeRangeRequired` when sharing is mandatory for them.
- Play's network errors are `.network`, and an app Play doesn't have for the account `.invalidAccount`.

Without the library, requests and acknowledgments throw `.notAvailable`, and no age features apply
(`isEligibleForAgeFeatures` false, no required features); a provider written before these requirements gets the
same defaults.

</details>

<details>
<summary>Limits (3 items)</summary>

- **Play's signals.** Ages come from Play's Age Signals, which apply in the regions whose laws ask for them; elsewhere
  Play shares nothing, and the library must be in the app. Gates closer than iOS's minimum spacing aren't rejected.
- **No significant update acknowledgment.** Age Signals has nothing like it:
  `showSignificantUpdateAcknowledgment(in:updateDescription:)` throws `.notAvailable`. A shared range has no
  `ageRangeDeclaration` and no `activeParentalControls`, as Play doesn't say them in iOS's terms.
- **`ParentalControls`' raw values** are AndroidKit's own (1 and 2); iOS doesn't publish its values.

</details>

## Accessibility framework

`AccessibilityNotification.Announcement`, `.PageScrolled` (from a string, an `AttributedString` or an
`NSAttributedString`), `.ScreenChanged` and `.LayoutChanged` (with an optional element), and their `post()`. Each
goes through UIKit's `UIAccessibility.post(notification:argument:)` to TalkBack (see [Accessibility](../uikit/accessibility.md#accessibility)
under UIKit): at once on the main thread, else on the main queue. `AXCustomContent` (label, value and importance)
and the `AXCustomContentProvider` protocol (with its optional `accessibilityCustomContentBlock`) hold custom
content, which SwiftUI's `accessibilityCustomContent` uses.

<details>
<summary>More about Accessibility framework</summary>

`AccessibilitySettings` reads the platform's accessibility service, as UIKit does, on any thread:
`animatedImagesEnabled` is off while "Remove animations" is on, and `isApplicationAccessibilityEnabled` is on while
an accessibility service (TalkBack, Switch Access, …) reads the app's elements. Their notifications are reposted from
UIKit's (reduce motion; screen reader, Switch Access and Select to Speak), also as the typed
`ApplicationAccessibilityEnabledDidChangeMessage`. `openSettings(for:)` starts Android's captions page for
`.captionStyles` and the accessibility page for `.assistiveTouch`, `.assistiveTouchDevices` and `.dwellControl`
(Android's Accessibility Menu and autoclick are there), through `startActivity` with the Settings action;
`canOpenSettings(for:)` asks the package manager. The deprecated `AXAnimatedImagesEnabled()` and
`AXPrefersHorizontalTextLayout()` and their notification names are here too.

Written in Swift: chart descriptors (`AXChart`, `AXChartDescriptor`, numeric and categorical axes, series and data
points), math expressions (`AXMathExpressionProvider` and every `AXMathExpression…` class, whose `description` reads
the expression on one line, e.g. `(x + 1) / 2`), `AXNameFromColor` (a short English name: "dark blue", "light
gray"), the accessibility attributes of `AttributedString` (`AttributeScopes.AccessibilityAttributes`:
`accessibilityHeadingLevel`, `accessibilitySpeechSpellsOutCharacters`, `accessibilityTextualContext`, …, and
`NSAttributedString.Key.AXSpeechAttributeSSML`), `AccessibilityTechnology` and `AccessibilityRequest`, and braille
translation (`AXBrailleTable`, `AXBrailleTranslator`, `AXBrailleTranslationResult`) with two tables: English
uncontracted Unified English Braille (`en-ueb-g1`: letters, capitals, numbers and common punctuation) and US 8-dot
computer braille (`en-us-comp8`), into Unicode braille cells and back, with each cell's source character.

</details>

<details>
<summary>Limits (6 items)</summary>

- **TalkBack reads none of the descriptors.** UIKit doesn't read `AXCustomContentProvider`, `AXChart` or
  `AXMathExpressionProvider`: TalkBack has no rotor for custom content, no audio graphs and no math navigation, so
  only SwiftUI speaks custom content (with the value or the hint) and an app gives a chart's `summary` or a formula's
  `description` as its label. An attributed announcement, label or value loses its attributes, so TalkBack doesn't
  follow the accessibility attributes either (spell out, pitch, SSML, …); they stay in the text.
- **Settings Android doesn't have** report what iOS reports with them off: `isAssistiveAccessEnabled`,
  `isReduceHighlightingEffectsEnabled`, `prefersActionSliderAlternative`, `prefersHorizontalTextLayout`,
  `prefersNonBlinkingTextInsertionIndicator` and `showBordersEnabled` are false, and their notifications are never
  posted. Personal Voice and adding audio to calls have no Settings page: `canOpenSettings` is false and
  `openSettings` throws.
- **No current request.** Android doesn't say which service asks for the app's elements, so
  `AccessibilityRequest.current` is always nil.
- **Braille** has only the two tables: no contracted braille and no other languages.
- **Unavailable on Android** ([Accessibility.tsv](../../Tools/UIKitStubGen/Unavailable/Accessibility.tsv)): braille maps
  (`AXBrailleMap`, `AXBrailleMapRenderer`), as Android has no API for tactile graphics on a braille display;
  feature override sessions (`AXFeatureOverrideSessionManager` and its session, options and errors), as apps can't
  turn TalkBack or magnification on or off; and `AXMFiHearingDevice`, as Made for iPhone hearing devices are Apple's.
- **Not provided:** `AXLiveAudioGraph` (playing a value as a tone).

</details>
