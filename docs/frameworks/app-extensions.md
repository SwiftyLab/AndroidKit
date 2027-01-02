[AndroidKit](../../README.md) / [Other frameworks](README.md)

# App extensions and Siri

App Intents, SiriKit, widgets, Spotlight, iMessage apps, notification content extensions and App Clips have no
counterpart on Android that works the same way: Android has App Shortcuts, app widgets (RemoteViews or Glance), App
Search, Android App Links and Instant Apps instead, each with a different model. So these modules don't port the
frameworks. They declare the types and members that code shared with an iOS app uses, so that it compiles
unchanged, and at run time they do nothing, or what's described below. An Android app that wants the feature
builds it on Android's API and can call the same intents, providers and queries from there.

App Clips need no module: the App Clip APIs (`SKOverlay`, `APActivationPayload`) aren't provided, and code that
only checks whether it runs as a clip builds as usual.

## AppIntents

The app runs its intents itself, in its own process: `intent()` (`callAsFunction(donate:)`) loads the intent's
`@Dependency`s, runs `perform()` with the intent as the current one, donates it and returns its value; tests and
app code can also call `perform()` directly. What an intent asks of the user is asked in a `UIAlertController`
over the app's key window.

<details>
<summary>More about AppIntents</summary>

What works:

- **Intents and results.** `AppIntent` with `@Parameter` (`IntentParameter`), `perform()` and its result types
  (`.result(...)` with a value, dialog, intent to open or snippet intent, `ProvidesDialog`, `OpensIntent`,
  `ReturnsValue`, `ShowsSnippetView`), `IntentDialog`, `IntentDescription`, `IntentModes`,
  `IntentAuthenticationPolicy`, `ForegroundContinuableIntent`, `ProgressReportingIntent`, `AppIntentError` (with
  its `UserActionRequired`, `PermissionRequired` and `Unrecoverable` errors) and `ConfirmationActionName`. The
  system intent protocols (`OpenIntent`, `DeleteIntent`, `SetValueIntent`, `PlayVideoIntent`,
  `AudioPlaybackIntent`, `LiveActivityIntent`, `UndoableIntent`, `CancellableIntent`, `LongRunningIntent`,
  `WidgetConfigurationIntent`, `ControlConfigurationIntent`, `PredictableIntent`, `DeprecatedAppIntent`, ...) are
  declared with their defaults, so intents that adopt them compile and run.
- **Parameter options.** Every `@Parameter(...)` initializer iOS has (ranges, control styles, units, content
  types, `optionsProvider:`, `query:`, `resolvers:`, input options, person and currency options) keeps its options,
  and the parameter's context (`IntentParameterContext`) reads them back. The resolvers (`IntFromStringResolver`,
  `DoubleFromIntResolver`, `URLFromStringResolver`, `BoolFromStringResolver`, ...) convert values and check
  `inclusiveRange:`; `ResolverSpecificationBuilder` builds their lists.
- **Prompts.** `requestValue` (text field, Yes/No buttons, or the cases of an `AppEnum`), `requestDisambiguation`
  (one button per choice), `requestConfirmation` (on a parameter or an intent) and `requestChoice(between:)` show
  an alert. Cancel throws `AppIntentError.userCancelled`, as declining does on iOS.
- **Dependencies.** `AppDependencyManager` (`add(key:dependency:)` in its plain, throwing and asynchronous forms)
  and `@Dependency` / `AppDependency`, read by key and type. Asynchronous ones are made before `perform()` when the
  intent runs with `callAsFunction`.
- **Donations.** `donate()` and `IntentDonationManager` record what ran in the process, and
  `deleteDonations(matching:)` removes them by identifier, entity or intent type.
- **Entities and queries.** `AppEntity` with `@Property` (`EntityProperty`), `TransientAppEntity`,
  `IndexedEntity`, `AppEnum`, `DisplayRepresentation` (with `Image`), `TypeDisplayRepresentation`, `EntityQuery`,
  `EntityStringQuery`, `EnumerableEntityQuery`, `UniqueAppEntity`, `IntentValueQuery`, `EntityPropertyQuery` with
  its comparators, properties and sorting options, `EntityIdentifier` (read back from its description for types
  used in the process), `EntityCollection` (resolved through the entity's default query), `FileEntity` and
  `SyncableEntityIdentifier`. Sectioned results use `IntentItemCollection`, `IntentItemSection` and `IntentItem`
  with their builders. `CSSearchableIndex.indexAppEntities` and the deletes go to the Spotlight index.
- **Values.** `IntentFile`, `IntentPerson`, `IntentPaymentMethod`, `IntentCurrencyAmount`, `StringSearchCriteria`,
  `Measurement`, `Duration`, `CLPlacemark` and the collection types are intent values.
- **URLs.** `URLRepresentableIntent`, `URLRepresentableEntity` and `URLRepresentableEnum` fill their templates
  (`"https://example.com/items/\(.id)"`), percent-encoding each value. `OpenURLIntent` opens its URL with
  `UIApplication.open`, and running a `URLRepresentableIntent` that has no `perform()` of its own opens its URL.
- **Shortcuts and summaries.** Parameter summaries (`Summary`, `When ... otherwise:`, `Switch` with `Case` and
  `DefaultCase`), `AppShortcutsProvider` with `AppShortcut`, its phrases (`\(.applicationName)`,
  `\(\.$parameter)`), its result builder and its parameter presentations (`ParameterPresentation`, `Summary`,
  `OptionsCollection`), and `IntentPrediction` / `IntentPredictionsBuilder` are kept as declared.
- **Schemas.** `@AppIntent(schema:)`, `@AppEntity(schema:)` and `@AppEnum(schema:)` (and the deprecated
  `@AssistantIntent(schema:)`, `@AssistantEntity(schema:)` and `@AssistantEnum(schema:)`) take every schema of
  `AppSchema` and `AssistantSchemas` (`.photos.createAlbum`, `.mail.message`, ...). The macros, in the
  `AppIntentsMacros` plugin as on iOS, conform the type to `AppIntent`, `AppEntity` or `AppEnum` and to
  `AssistantSchemaIntent`, `AssistantSchemaEntity` or `AssistantSchemaEnum`, whose defaults give it a title
  ("Create Album"), a type display representation and its cases' display representations from the schema's and
  cases' names. `@AppIntent(.tool)` and `@AppEntity(.generable)` add `ToolIntent` and `GenerableEntity`.
- **Computed properties and union values.** `@ComputedProperty` and `@DeferredProperty` give an entity's computed
  property a `$name` `EntityProperty` with the attribute's title (or the name in words), description, visibility
  and Spotlight key; a synchronous getter's value is read into it. `@UnionValue` gives an enum of one-value cases
  its `Cases` enum (an `AppEnum` of the case names), `allIntentValueTypes` and `asIntentValue`. An entity that is a
  `RawRepresentable` enum gets its `id`, `defaultQuery` (searching its cases' titles) and display representation
  from its cases. `IntentValueRepresentation` converts an item to and from an `IntentPerson` or `IntentFile`.

`LocalizedStringResource`, `String.LocalizationValue`, `CustomLocalizedStringResourceConvertible` and
`String(localized:)`, which Android's Foundation lacks, are in `UIKitFoundationShims`, which `AppIntents` re-exports
(as AppIntents re-exports Foundation on iOS). An interpolation becomes a format specifier in the key (`%@` for
strings, `%lld` for integers, `%lf` for floating-point numbers), as with Apple's.

Parameters and properties are classes, as on iOS: an intent's non-mutating methods can set them, and `$parameter`
identifies one, e.g. to queue a test's answers against it. Results keep what they were made with
(`IntentResultContainer`'s `value`, `dialog`, `nextIntent`), so a test can call `perform()` and read them.

</details>

<details>
<summary>Limits (16 items)</summary>

- **Nothing outside the app runs intents.** Android has no Siri or Shortcuts: no intent is discovered or offered
  as a shortcut, and donations are never suggested. An Android launcher shortcut or app widget that should run an
  intent calls it from the app.
- **Prompts need a window.** With no key window to show the alert in, the requests throw
  `AppIntentError.noSystemPrompt`. `requestConfirmation(...) { snippet }` shows the dialog, not the view.
  `continueInForeground` and `requestToContinueInForeground` return at once: the app is already in the foreground.
- **System context.** `systemContext.currentMode` is always `.foreground` and `canContinueInForeground` is
  false. `progress` gives a new, unobserved `Progress` each time it's read, so values set on it aren't kept.
- **Unset values.** Reading a parameter or property that was never set gives its default, or nil if it's
  optional; a non-optional one stops the program, as on iOS. Setting an optional one to nil unsets it, so its
  default applies again and `valueState` is `.unset`. A `@Dependency` that was never added and has no default
  stops the program when read, as on iOS.
- **Widget and control configuration intents** can't be performed: their `perform()` throws
  `AppIntentError.notPerformable`, as the system never performs them on iOS either.
- **Transient entity identifiers.** A `TransientAppEntity`'s `id` comes from its first `@Property`, which its
  copies share, so it's the same on every read and different for each `init()`. An entity with no `@Property`
  has one `id` for its whole type: give it an `id` of its own if instances need telling apart.
- **Schemas are names only.** No assistant reads a schema on Android, so nothing checks that a type has the
  parameters and properties its schema asks for, as Xcode does for iOS; the type is an ordinary intent, entity or
  enum. Each schema value's identifier is AndroidKit's own `domain.member` (`photos.createAlbum`), not iOS's.
  `isAssistantOnly` is false. Of the system intent kinds the schema macros may add, `OpenIntent`, `DeleteIntent`,
  `ShowInAppSearchResultsIntent`, `AudioPlaybackIntent`, `AudioRecordingIntent` and `URLRepresentableIntent` are
  added when the schema's name implies them (`open...`, `delete...`, `search...`, `.audio.play...`) and the type
  has the member each needs (`target`, `entities`, `criteria`, `urlRepresentation`); `LiveActivityIntent` and
  `UniqueAppEntity` never are, and `FileEntity` only when the entity's `ID` is `FileEntityIdentifier`. Add them by
  hand where iOS's macro would. The macros add no attributes to the type's members.
- **Computed properties.** A `@DeferredProperty`'s `$name` has no value (it would need the asynchronous getter),
  and neither has an `EntityProperty` made with `getter:`, `getSetter:` or `asyncGetter:`. A property with no
  written type gets no `$name`. `authenticationPolicy:` and `customIndexingKey:` are accepted and dropped.
- **Union values** must be enums whose cases each carry exactly one value, as on iOS.
- **Entity snippets.** `SnippetRepresentableEntity`, `EntitySnippetContent` and its builder are kept as
  declared so the code builds; nothing shows a snippet on Android.
- **Kept, not acted on.** `AppShortcutsProvider.negativePhrases` and `NegativeAppShortcutPhrase` keep their text
  (no assistant reads them); `AppEntityContext` and `AudioContext` are plain values; an action button's intent
  (`.result(actionButtonIntent:...)`) and Live Activity identifier are kept on the result, which nothing shows. A
  `CSSearchableItem`'s or attribute set's `relatedAppEntityIdentifier` (which `associateAppEntity` sets) is kept in
  the attribute set, as a custom attribute named `_relatedAppEntityIdentifier`, and reads back for entity types
  used in the process. `IndexedEntityQuery.reindexAllEntities` indexes the query's suggested entities (all of
  them, for an `EnumerableEntityQuery`) in the default index; nothing on Android asks for it. An `EntityProperty`
  encodes as its value alone (or nil), so a decoded one has an empty title.
- **Not written yet:** the other `Transferable` representations and `IntentResponseStream` are generated stubs.
  `IntentPerson` transfers only as itself (an `IntentValueRepresentation`). `canImport(AppIntents, _version:
  ...)` is false: the module has no version.
- **Not available on Android** (`@available(Android, unavailable)` or generated as unavailable, see
  [AppIntents.tsv](../../Tools/UIKitStubGen/Unavailable/AppIntents.tsv)): on-screen entities
  (`AppEntityUIElement`), Focus filters (`SetFocusFilterIntent`), the Smart Stack
  (`RelevantIntentManager`, `RelevantEntities`), system shortcuts (`RunSystemShortcutIntent`), PushToTalk, lock
  screen camera capture, workout controls, `AppIntentsExtension` and `updateAppShortcutParameters()`. Each needs
  part of iOS that Android doesn't have.
- **Snippet views.** `.result(view:)`, `.result(dialog:view:)`, `.result(value:dialog:view:)` and
  `requestConfirmation(...) { snippet }` take SwiftUI views and `@ViewBuilder` closures, as on iOS
  ([SwiftUISupport.swift](../../Sources/AppIntents/SwiftUISupport.swift)), so AppIntents depends on AndroidKit's SwiftUI;
  nothing shows the view on Android. Disfavored forms that take a view of any type are kept for code shared with
  targets that don't import SwiftUI. `ShowsSnippetView` takes any result whose snippet is a view or none (`Never`,
  a view on iOS), so `.result()` and `.result(dialog:)` can be returned as one.
- **`Never` is an `AppIntent`.** It stands for "no intent to open" in result types, so `Never.init()` exists and
  stops the program.
- **Localization.** Keys are looked up in the bundle's tables for the app's current language with
  `Bundle.localizedString(forKey:value:table:)`; a resource's `locale` only formats its numbers.

</details>

## Intents

All of SiriKit's intent domains, as values that an intents extension and the app share.

<details>
<summary>More about Intents</summary>

All of SiriKit's intent domains, as an intents extension and the app share them: messages (`INSendMessageIntent`,
`INSearchForMessagesIntent`, `INEditMessageIntent`, `INUnsendMessagesIntent`, `INMessage`, stickers, reactions,
link metadata), calls (`INStartCallIntent`, `INSearchCallHistoryIntent`, `INCallRecord`, call groups and filters),
payments (`INSendPaymentIntent`, `INRequestPaymentIntent`, accounts, bills, transfers, `INCurrencyAmount`,
`INBalanceAmount`), ride booking (`INRequestRideIntent`, `INListRideOptionsIntent`, `INGetRideStatusIntent`,
`INRideOption`, `INRideStatus`, `INRideDriver`, `INRideCompletionStatus`, `INPriceRange`), workouts, media
(`INPlayMediaIntent`, `INAddMediaIntent`, `INSearchForMediaIntent`, `INUpdateMediaAffinityIntent`, `INMediaItem`,
`INMediaSearch`, `INMediaDestination`), photos, lists and notes (`INTask`, `INTaskList`, `INNote`, triggers), the
car domains (CarPlay's climate, seat, radio and profiles, the car commands and `INCar`), visual codes, Focus
sharing, and the reservations apps donate (flights, trains, buses, boats, rental cars, lodging, ticketed events and
restaurants). Each intent comes with its response, response code and `...IntentHandling` protocol, with the
`...DomainHandling` protocols that group them, and every resolution result with its unsupported and confirmation
reasons. Also `INIntentError` (bridged to `NSError` in `INIntentErrorDomain`), the `...IntentIdentifier` names,
`INSpeakable`, `INObject`, `INObjectCollection` and `INObjectSection`, `INFile`, `INParameter` with
`INInteraction.parameterValue(for:)`, `INIntent`'s key-path `setImage(_:forParameterNamed:)`,
`image(forParameterNamed:)` and `keyImage()`, `INShortcut`, `INRelevantShortcut` with its relevance providers and
card template, `INPreferences`, `INRecurrenceRule`, `INPersonRelationship`, `NSUserActivity`'s
`suggestedInvocationPhrase` and `shortcutAvailability`, and `NSString.deferredLocalizedIntentsString(with:...)`.

The restaurant-booking domain an intents extension implements for Maps' table booking: the intents
`INBookRestaurantReservationIntent`, `INGetAvailableRestaurantReservationBookingsIntent`,
`INGetAvailableRestaurantReservationBookingDefaultsIntent`, `INGetUserCurrentRestaurantReservationBookingsIntent` and
`INGetRestaurantGuestIntent`, each with its response, response code and `...IntentHandling` protocol; the values
`INRestaurant`, `INRestaurantGuest` (an `INPerson`), `INRestaurantGuestDisplayPreferences`, `INRestaurantOffer`,
`INRestaurantReservationBooking`, `INRestaurantReservationUserBooking` (with its status) and `INTermsAndConditions`;
`INExtension` and `INIntentHandlerProviding`. An app or a test can make the extension and call its handlers
directly.

`INFocusStatusCenter` (`default`, `authorizationStatus`, `requestAuthorization` with a completion handler or
`async`, `focusStatus`) reports Android's Do Not Disturb: `isFocused` is true while
`NotificationManager.getCurrentInterruptionFilter()` holds notifications back (priority only, alarms only or
none), false while it lets them all through, read through JNI each time it's asked
([DeviceFeatures.swift](../../Sources/AndroidJNIServices/DeviceFeatures.swift)). Tests can set
`DeviceFeatureServices.focusStatusOverride` (UIKitPlatform) to a fake `FocusStatusService`.

The types are plain Swift: intents and values keep what they're made with (an intent made with `init()` has its
fields empty or at their first case, as on iOS), and value types such as `INCurrencyAmount`, `INMediaItem` or
`INTask` compare and hash by their fields. Enum cases, option sets and string constants have iOS's raw values
(`INPersonHandleLabel.home` is `com.apple.intents.PersonHandleLabel.Home`).

</details>

<details>
<summary>Limits (17 items)</summary>

- **No Siri.** Nothing sends intents, so no `INExtension` is loaded and no handler is called but by the app.
  `NSUserActivity.interaction` and `NSExtensionContext.intent` are always nil. `INPreferences.siriAuthorizationStatus()`
  is `.restricted`, as on a device where Siri is turned off by policy, `requestSiriAuthorization` calls back with it
  on the main queue without asking, and `siriLanguageCode()` is the user's preferred language.
- **Unavailable on Android.** What only Siri or the system reads is marked `@available(Android, unavailable)`, so
  using it is a compile error that says why (code shared with iOS wraps it in `#if !os(Android)`):
  `INInteraction`'s `donate` and deletes, `INVocabulary`, `INVoiceShortcutCenter`, `INRelevantShortcutStore`,
  `INUpcomingMediaManager` and `INUserContext.becomeCurrent()`. Their types and values stay available.
- **Focus is Do Not Disturb.** Android has one Do Not Disturb state rather than Focus modes, and every app may read
  it, so `requestAuthorization` grants at once without asking. The answer is kept in the standard user defaults, so
  `authorizationStatus` is `.notDetermined` until the app has asked once, then `.authorized`, and `isFocused` is nil
  until then, as on iOS. It's nil too when Android doesn't say, and without the services
  (`NDKPlatform.servicesFactory = nil`, or off Android). Nothing tells the app when it changes (iOS's
  `INShareFocusStatusIntent` comes from Siri): read it again when it matters.
- **Recurrence rules and coding.** `INDateComponentsRange(ekRecurrenceRule:)` keeps an EventKit rule's interval,
  frequency and weekly days (not its end or other day lists), and `ekRecurrenceRule()` is nil for a range that
  repeats every minute or hour, which EventKit can't. `INRideOption` is `NSSecureCoding` for its name, pickup date,
  metered fare flag, texts and identifier; its price range, party sizes, fare lines, badge image and booking
  activity aren't coded. Its `NSNumber` form of `usesMeteredFare` isn't there (Swift can't declare two properties
  of one name; the `Bool?` form is).
- **Handling protocols are Swift protocols.** The completion form of each `handle` is required. Every `confirm` and
  `resolve...` has a default (`confirm` calls back with a `.ready` response, or `.success` where the code has no
  `ready`, `resolve...` with `notRequired()`, or no results where it returns an array). The `async` forms are
  requirements too, whose defaults call the completion forms, so a handler can implement either form of an optional
  method; called through the completion form, a method implemented only in its `async` form gets the default.
  `@objc(handle...:completion:)` names on handler methods don't compile (see [ObjectiveC](objectivec.md)):
  drop them.
- **Async forms.** An `async` form returns the first response its completion form calls back with and ignores later
  ones; a completion form that never calls back leaves the `async` caller waiting.
- **Resolution results.** Results are made with their class methods as on iOS; `init()`, unavailable on iOS, is
  public here because those methods return `Self`. Nothing reads a result but the app.
- **Initializers iOS makes unavailable** (`init()` of responses, reservations, `INPerson` and other values) are
  internal here, so they can't be called either.
- **Parameters.** `INParameter(keyPath:)` keeps the Swift key path and `parameterValue(for:)` reads with it; its
  `parameterKeyPath` is the key path's description, as Swift can't name an `open` property's key path.
  `INParameter(for:keyPath:)` names a stored property, read through `Mirror`. `keyImage()` is the image set last.
- **Deprecated properties are separate.** A deprecated property and its replacement (`INSendMessageIntent`'s
  `groupName` and `speakableGroupName`, say) are stored apart: each reads what its own initializer was given.
- **Places.** `INRestaurantReservation`'s `restaurantLocation` is a CoreLocation `CLPlacemark` and `INRestaurant`'s
  `location` a `CLLocation`, so Intents depends on CoreLocation and Contacts.
  `CLPlacemark(location:name:postalAddress:)`, which Intents adds on iOS, comes from CoreLocation here (see its
  limits); it copies the address's parts into the placemark (empty parts read as nil) and keeps the address as its
  `postalAddress`. `INSendMessageIntent` and `INStartCallIntent` are UserNotifications'
  `UNNotificationContentProviding`, which `updating(from:)` doesn't support on Android.
- **Images and files.** `INImage` loads nothing: it keeps the name, data or URL it was made with. `INFile` made with
  a URL reads its `data` from the file each time; `removedOnCompletion` deletes nothing.
- **Defaults.** As on iOS, `INRestaurantReservationBooking`'s `isBookingAvailable` starts true and its
  `requires...` flags false; `INRestaurantGuestDisplayPreferences` starts with every field shown and editable and
  neither name part optional. A response's `providerImage` starts as an image with an empty name. `INRestaurantGuest`'s `personHandle` is nil; its `displayName` is the name's parts or else the email
  address or phone number. `INIntent.identifier` is made up when the intent is made; `intentDescription` is nil,
  as there are no intent definition files.
- **No copying or coding.** The values aren't `NSCopying` or `NSSecureCoding`: properties keep the object they're
  given rather than a copy, so changing an offer or guest after assigning it changes the booking or intent too.
- **Guest equality.** An `INRestaurantGuest` equals another guest when its person fields, phone number and email
  address match, and equals a plain `INPerson` when the person fields match.
- **`INSpeakable`.** `INSpeakableString` and `INPerson` (with its subclasses) conform; `INObject` doesn't, as its
  `alternativeSpeakableMatches` is `[INSpeakableString]?` where the protocol asks for `[any INSpeakable]?`.
- **Custom intents** from intent definition files aren't generated.

</details>

## WidgetKit

`WidgetCenter` (`reloadTimelines(ofKind:)`, `reloadAllTimelines()`, `getCurrentConfigurations`,
`currentConfigurations()`, `currentPushInfo`), `WidgetFamily`, `TimelineEntry`, `TimelineEntryRelevance`,
`Timeline`, `TimelineReloadPolicy`, `TimelineProvider` (with `relevance()`) and `TimelineProviderContext`, which has
an initializer here so an app can call its provider itself. Widgets configured with a SiriKit intent:

<details>
<summary>More about WidgetKit</summary>

`IntentTimelineProvider`, `IntentConfiguration` and `IntentRecommendation`; with an App Intent
(`WidgetConfigurationIntent`): `AppIntentTimelineProvider` (its `async` snapshot and timeline get the intent),
`AppIntentConfiguration`, `AppIntentRecommendation` and `WidgetRelevanceAttribute(configuration:group:)`. Relevance (`WidgetRelevance`,
`WidgetRelevanceAttribute` with a group, `WidgetRelevanceGroup`), controls (`ControlCenter`, `ControlInfo`,
`ControlValueProvider`, `ControlPushHandler`, `ControlPushInfo`), widget push (`WidgetPushHandler`,
`WidgetPushInfo`), `WidgetInfo` as `Identifiable` and `Hashable`, and the values widgets are described with
(`WidgetRenderingMode`, `WidgetAccentedRenderingMode`, `WidgetLocation`, `WidgetMountingStyle`, `LevelOfDetail`,
`ActivityFamily`, `ActivityPreviewViewKind`). Widget `#Preview`s with a timeline, a timeline provider, or an intent
and its provider compile and expand to nothing (see [Previews](swiftui.md#previews)). All of it is Swift: Android has no
WidgetKit, so nothing here goes through Java.

</details>

<details>
<summary>Limits (5 items)</summary>

- **No WidgetKit widgets.** Android's home-screen widgets are app widgets, declared in the manifest and drawn with
  `RemoteViews`, so nothing asks a provider for entries: reloads do nothing, and no widgets or controls are installed
  (`currentConfigurations()` and `currentControls()` are empty, `currentPushInfo` is nil, and push handlers are never
  called). To show the same data in an Android app widget, call the provider from the widget's code. Relevance is
  kept but never read, as Android has no smart stacks. The reloads aren't marked unavailable: they behave as on an
  iPhone where the user added none of the app's widgets, and apps call them whenever their data changes.
- **SwiftUI.** `Widget`, `WidgetConfiguration`, `StaticConfiguration`, `IntentConfiguration`, the configuration
  modifiers (`supportedFamilies`, `configurationDisplayName`, `description`, `contentMarginsDisabled`,
  `containerBackgroundRemovable`, `promptsForUserConfiguration`, `pushHandler`, `supportedMountingStyles`,
  `supplementalActivityFamilies`, `onBackgroundURLSessionEvents`), `widgetURL`, `containerBackground(for:)` and the
  widget environment values are declared in WidgetKit, on AndroidKit's SwiftUI
  ([Widgets.swift](../../Sources/WidgetKit/Widgets.swift)), where iOS's `Widget` and `WidgetConfiguration` are SwiftUI's
  own. A widget's `main()` makes the widget and returns; the modifiers (`widgetAccentable`, `widgetLabel`,
  `widgetCurvesContent`, `activityBackgroundTint`, `controlWidgetStatus`, …) return the view or configuration
  unchanged. `AccessoryWidgetBackground` draws a translucent gray. In the app's views the environment reports what a
  view outside a widget has: `widgetRenderingMode` is `.fullColor`, `levelOfDetail` `.default`, `showsWidgetLabel`
  false, `widgetContentMargins` 16 points on each edge (Android's default app widget padding), and
  `environmentVariants` has none.
- **App Intent widgets** are called by the app, like the others: `widgetConfigurationIntent(of:)` and
  `ControlInfo.configurationIntent(of:)` are nil, as no widgets or controls are installed, and recommendations are
  kept but never shown.
- **Unavailable on Android:** the Dynamic Island (`DynamicIsland` and its regions and modes, and
  `dynamicIsland(verticalPlacement:)`), which Android doesn't have, and control widgets (`ControlWidget`'s `main()`,
  `ControlWidgetButton`, `ControlWidgetToggle` and their default labels, `StaticControlConfiguration`,
  `AppIntentControlConfiguration`, `AppIntentControlValueProvider`), as Android's Quick Settings tiles are services
  the app declares, not views a widget describes ([WidgetKit.tsv](../../Tools/UIKitStubGen/Unavailable/WidgetKit.tsv)).
- **Not provided:** Live Activities
  (`ActivityConfiguration`, `ActivityViewContext`), which need ActivityKit; relevance by `RelevantContext`; and
  `WidgetPreviewContext`.

</details>

## CoreSpotlight

Android has no system-wide search that apps feed, so the index is the app's own, and its items are found by the
app's own searches. `CSSearchableIndex` (`default()`, named indexes with a protection class, indexing, updating
with `isUpdate`, deleting by identifier or domain, batches with client state, with completion handlers or `async`)
keeps the items in a binary property list in the app's Application Support folder, shared by all index names, and
drops them when they expire. `CSSearchableItemAttributeSet` has every attribute iOS's has, plus custom ones
(`CSCustomAttributeKey`, `setValue(_:forCustomKey:)`), `CSPerson` for authors and recipients, and
`NSUserActivity.contentAttributeSet`.

<details>
<summary>More about CoreSpotlight</summary>

- `CSSearchQuery` takes Spotlight's query strings: comparisons (`==`, `!=`, `<`, `>`, `<=`, `>=`) of an attribute
  (a property name such as `title`, a `kMDItem` name, a custom key, or `*` for any text) with a string, a number or
  a `$time.` value (`now`, `today`, `yesterday`, `this_week`, `this_month`, `this_year`, `iso(...)`), `InRange`,
  `&&`, `||`, `!` and parentheses. Strings take `*` and `?` wildcards and the `c`, `d` and `w` modifiers. Results
  come through `foundItemsHandler` and `completionHandler` on a background queue, or the `results` async
  sequence, with the attributes named in the context's `fetchAttributes`; `filterQueries` narrow them and
  `protectionClasses` pick the indexes' protection classes.
- `CSUserQuery` searches for what the user typed: each word must start a word of the item's text, in any case and
  accents. Titles and display names weigh most, then keywords and descriptions, and items the user picked
  (`userEngaged(_:visibleItems:interaction:)` with `.select`) rank higher. Suggestions (`CSSuggestion`, up to
  `maxSuggestionCount`, none by default) are titles, display names and keywords that complete the last word, through
  `foundSuggestionsHandler`, `suggestions` or `responses` (the suggestions, then the items).
- `CSSearchableItemAttributeSet`'s attributes are also `SearchableItemAttribute` values, whose raw value is the
  property's name.

</details>

<details>
<summary>Limits (6 items)</summary>

- **Nothing outside the app sees the index.** No system search shows the items, so no Spotlight activity
  (`CSSearchableItemActionType`, `CSQueryContinuationActionType`) opens the app. App Search
  (`androidx.appsearch`) is the nearest Android API for an app that wants Android's own search.
- **Unavailable on Android:** `CSImportExtension` and `CSIndexExtensionRequestHandler`, extensions the system
  Spotlight runs, which Android has no counterpart of.
- **Not provided:** `CSLocalizedString`, as Android's Foundation can't be subclassed for `NSString` outside it.
- **No reindexing or system updates.** The index keeps what it's given, so the delegate is never asked to reindex
  or for items, `searchableItemsDidUpdate(_:)` is never called, and `isPriority`, `textContentSummary` and
  `updateListenerOptions` have no effect. The protection class is recorded (Android encrypts app storage).
- **Matching is literal.** There's no stemming, synonyms or semantic search (`disableSemanticSearch` is recorded
  only), the `t` modifier is ignored, and suggestions carry no highlight attribute.
- **Indexes share items and the file.** Every `CSSearchableIndex` sees the same items; each name has its own client
  state. The file is rewritten after each change, which suits app-sized indexes, not very large ones.

</details>

## Messages

`MSMessagesAppViewController` (with its conversation and presentation methods to override, and
`MSMessagesAppTranscriptPresentation`), `MSConversation`, `MSMessage`, `MSSession`, `MSMessageTemplateLayout`,
`MSMessageLiveLayout`, the presentation style and context, and `MSMessageErrorCode` with iOS's codes.

<details>
<summary>More about Messages</summary>

Stickers work as views: `MSSticker(contentsOfFileURL:localizedDescription:)` checks the file as Messages does (a
file URL to an existing, readable PNG, APNG, GIF or JPEG of at most 500 KB) and throws an `NSError` in
`MSStickersErrorDomain` with the matching `MSMessageErrorCode` otherwise. `MSStickerView` shows a sticker's image
(and plays its frames, for an image UIKit decodes with frames), `MSStickerBrowserView` lays its data source's
stickers out in a scrolling grid of as many columns of `MSStickerSize`'s cells as fit, and
`MSStickerBrowserViewController` is a browser's controller and data source, to subclass. The critical messaging
values (`MSRecipient`, `MSCriticalMessage`, `MSCriticalMessagingAuthorizationStatus`, `MSCriticalMessagingError`,
which is a `LocalizedError` and `CustomNSError`) are plain values.

</details>

<details>
<summary>Limits (4 items)</summary>

- **No Messages app.** Nothing hosts an iMessage app: the controller's conversation methods are never called,
  `activeConversation` is nil and `presentationStyle` is `.expanded`. `requestPresentationStyle` changes nothing,
  and `dismiss()` dismisses the controller if it was presented. It can be shown as an ordinary view controller.
  The transcript presentation's tint and corner radius are never read.
- **No conversations.** There's no Messages conversation to put anything in, so `MSConversation`'s insert and send
  methods (messages, stickers, text and attachments, with completion handlers and async) are unavailable on Android
  (a compile error there). Share with `UIActivityViewController` instead. In Linux builds, which ignore the
  attribute, they call back on the main queue with `MSMessageErrorCode.apiUnavailableInPresentationContext` in
  `MSMessagesErrorDomain`, and their async forms throw it. The conversation's participants and selected message are
  there (none).
- **Stickers stay in the app.** Tapping or dragging a sticker doesn't put it anywhere. An animated GIF or APNG shows
  its first frame (UIKit decodes one frame of a file).
- **Not provided yet:** `MSCriticalSMSMessenger` and `MSUPIRequest` (both would send SMS through `SmsManager`).

</details>

## UserNotificationsUI

`UNNotificationContentExtension`, with defaults for its optional members (a response handler that dismisses and
forwards the action, and no media button), `UNNotificationContentExtensionResponseOption`,
`UNNotificationContentExtensionMediaPlayPauseButtonType`, and `NSExtensionContext`'s notification methods, with
`notificationActions` (kept, never shown) and `open(_:completionHandler:)`, which opens the URL as the app's
`UIApplication.open` does. `UNNotification` and `UNNotificationResponse` are the
[UserNotifications](usernotifications.md) module's.

<details>
<summary>Limits (2 items)</summary>

- **No content extensions.** Android lays out notifications itself, so no view controller is shown for one and
  nothing calls the protocol's methods.
- **Unavailable on Android:** `NSExtensionContext`'s `performNotificationDefaultAction()`,
  `dismissNotificationContentExtension()`, `mediaPlayingStarted()` and `mediaPlayingPaused()` act for a content
  extension, which Android never shows, so using them there is a compile error that says so. On Linux they do nothing.

</details>
