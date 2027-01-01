[AndroidKit](../../README.md) / [Other frameworks](README.md)

# UserNotifications

`UNUserNotificationCenter` and its delegate, `UNMutableNotificationContent`, `UNNotificationRequest`, the time
interval, calendar, location and push triggers, `UNNotificationCategory` with `UNNotificationAction` and
`UNTextInputNotificationAction`, `UNNotification`, `UNNotificationResponse`, `UNNotificationSettings`,
`UNNotificationAttachment`, `UNNotificationSound`, `UNError` and `UNNotificationServiceExtension`. The
`UserNotificationsUI` module has `UNNotificationContentExtension` and the `NSExtensionContext` additions, so code shared
with a content extension compiles (it depends on UIKit, as on iOS). Both are in the `UserNotifications` product, and
UIKit's own API uses the module, so apps that import UIKit see it too.

<details>
<summary>More about UserNotifications</summary>

The public initializers of `UNNotificationRequest`, `UNNotificationContent` (and `UNMutableNotificationContent`) and
the time interval, calendar and location triggers are `required`, so a static factory in an extension can build
through `self.init(...)`, as iOS allows for these Objective-C classes. A subclass that adds its own designated
initializer must then implement them too.

The center works through AndroidKit's [UserNotificationBridge.java](../../Android/java/com/soumyamahunt/androidkit/UserNotificationBridge.java)
and the `UIKitNotificationReceiver` receiver (in the APK and manifest, as for
[local notifications](../uikit/services.md#documents-printing-and-notifications)):

- **Permission.** `requestAuthorization(options:)` asks for `POST_NOTIFICATIONS` on Android 13 and later (earlier
  versions allow notifications unless the user turned them off). `authorizationStatus` is `.notDetermined` until the
  app has asked, then `.authorized` or `.denied`; the other settings are `.enabled` when authorized.
- **Scheduling.** Time interval and calendar triggers become `AlarmManager` alarms. On Android 12 and later they're
  exact only when the app may set exact alarms (its manifest declares `SCHEDULE_EXACT_ALARM`, which the user can
  turn off, or `USE_EXACT_ALARM`); otherwise they're inexact and may fire minutes late. The receiver sets each repeat's alarm, so notifications fire while the app isn't running. Pending requests are
  kept in `UserDefaults`; `pendingNotificationRequests()` drops those that have fired (a location trigger that fired
  while the app wasn't in front, once the receiver has posted it). A request without a trigger is delivered at once. Attachments are copied into the app's Application Support folder when a request is added.
- **Posting.** Android shows the title (the app's name when it's empty), the subtitle as the sub-text, the body
  (expandable), the first image attachment as the large icon and expanded picture, and the badge as the
  notification's number. `threadIdentifier` groups notifications. Notifications with a sound, other than
  `.passive` ones, go to a channel with the default sound; the others to a silent channel.
- **Categories and actions.** A notification's category's first three actions are its buttons. A text input action's
  button opens a reply field (`RemoteInput`) whose hint is the placeholder, and its response is a
  `UNTextInputNotificationResponse`. `.foreground` actions open the app; the others are handled without opening it.
  With `.customDismissAction`, swiping the notification away sends `UNNotificationDismissActionIdentifier`.
- **The delegate.** Every method is optional, in its completion handler or `async` form. A notification that comes
  due while the app is in front goes to `willPresent`, and shows if the options include `.banner`, `.list`, `.alert` or
  `.sound`. Taps, actions and dismissals go to `didReceive`, one at a time: at once while the app runs, otherwise when
  it next becomes active (including the tap that launched it), or once a delegate is set. A tap or `.foreground`
  action while the app is running reaches the app as a new intent, so the activity must be
  [UIKitActivity](../../Android/java/com/soumyamahunt/androidkit/UIKitActivity.java) (or another that calls `setIntent` in
  `onNewIntent`): with plain `NativeActivity` that response is lost. A recreated activity doesn't hand the tap that
  launched it over again.
  `openSettingsFor` is called when the system's notification settings open the app's own: give the activity an intent
  filter for the action `android.intent.action.MAIN` with the category
  `android.intent.category.NOTIFICATION_PREFERENCES`.
- **Location triggers** watch the region's circle through `LocationManager.addProximityAlert`, which needs the app
  to hold location permission (`ACCESS_FINE_LOCATION`, and `ACCESS_BACKGROUND_LOCATION` to fire in the background).
  The circle is a `CLCircularRegion`'s (see [CoreLocation](corelocation.md)), or one a region adopting
  `UNGeofenceProviding` gives, else is read from a region's stored `center` (with `latitude` and `longitude`) and
  `radius`, with its `notifyOnEntry` and `notifyOnExit`. To use another provider (Play Services'
  Geofencing API, say), set `UNLocationNotificationTrigger.proximityBackend` to a `UNProximityBackend`, which calls
  `UNUserNotificationCenter.current().proximityTriggered(requestIdentifier:)` when a fence fires.
- **Badges.** `setBadgeCount(_:)` keeps the count and sets `UIApplication.applicationIconBadgeNumber`, and
  notifications posted from then on whose content has no badge carry it as their number. Launchers show a dot, not
  the number. A remote message's `badge` sets the count too: at once while the app isn't in front, otherwise only when
  the delegate's `willPresent` includes `.badge`, as on iOS.

</details>

<details>
<summary>Remote push</summary>

**Remote push.** Android's push service is Firebase Cloud Messaging. `RemotePush.provider` (a `RemotePushProvider`)
is `FirebaseRemotePushProvider` by default, which calls FCM when the app depends on
`com.google.firebase:firebase-messaging` and has its Firebase project's values (google-services.json's, as Android
resources; see [Play libraries](../uikit/packaging.md#play-libraries)). `UIApplication.registerForRemoteNotifications()`
asks the provider for a token, which the app delegate's `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`
gets (or `didFailToRegisterForRemoteNotificationsWithError`): FCM's registration token, as UTF-8 bytes, which the
app's server sends to through FCM rather than APNs. When FCM replaces the token, the delegate gets the new one the same
way. Set `RemotePush.provider` to use another push service. The provider hands each message to
`RemotePush.receive(_:completion:)` as a `RemotePushMessage` (its data and notification part), which:

1. turns it into the user info an APNs push would have, with `RemotePush.userInfo(from:)`: a data value `aps` that
   holds a JSON object is used as it is; otherwise `aps` is built from the data keys `title`, `subtitle` and `body`
   (the `alert`), `badge`, `sound`, `category` or `click_action`, `thread-id` or `thread_id`, `mutable-content`,
   `content-available`, `interruption-level`, `relevance-score` and `target-content-id`, falling back to the
   notification part. The other keys are custom keys at the top level: values holding a JSON object or array are
   decoded, the rest stay strings. FCM's own keys (`google.*`, `gcm.*`, `from`, `collapse_key`, `message_type`) are
   dropped;
2. calls the app delegate's `application(_:didReceiveRemoteNotification:fetchCompletionHandler:)` when the app is in
   front or the message has `content-available` (or, when the delegate doesn't implement it, the older
   `application(_:didReceiveRemoteNotification:)`, and then the completion at once);
3. shows a message with an alert or sound through the center, after the `UNNotificationServiceExtension` that
   `RemotePush.serviceExtension` makes, when it has `mutable-content` (with `RemotePush.serviceExtensionTimeLimit`,
   30 seconds, before `serviceExtensionTimeWillExpire()`). Its trigger is a `UNPushNotificationTrigger`.

`RemotePush.content(fromUserInfo:)` gives the content an APNs user info shows. `isRegisteredForRemoteNotifications`
is kept across launches, from the first token until `unregisterForRemoteNotifications()`.

`NSExtensionContext.open(_:completionHandler:)` opens the URL through the app's `UIApplication.open`, since code
shared with a content extension runs in the app here.

`NSString.localizedUserNotificationString(forKey:arguments:)` looks the key up in the main bundle's strings and
formats it with the arguments (numbers, strings and other `CVarArg` values). iOS waits until the notification shows to
look it up; here it's looked up when called, in the language the app runs in, which on Android is the one the
notification shows in. `UNNotificationAction` has both initializers, with and without an icon.

</details>

<details>
<summary>Limits (9 items)</summary>

- **FCM, not APNs.** Without the Firebase Messaging library (or another provider), registering fails and nothing
  arrives. Tokens are FCM's, and servers send through FCM. Messages reach the app only while it runs: FCM shows
  notification messages on its own while the app is in the background, but a data message that comes while the app
  isn't running waits, unshown, and reaches the app only if it's opened before Android ends the process.
- **Not kept across reboots.** Alarms and proximity alerts are cleared when the device restarts (there's no
  `BOOT_COMPLETED` receiver), and a pending request whose time passed while the device was off doesn't fire.
- **Location triggers** after a relaunch have a new `CLCircularRegion` with the same circle as their `region`, but
  not the original region's class or identifier. A region
  whose circle can't be read is pending but never fires. Without location permission, proximity alerts aren't set.
- **Calendar triggers** that repeat are matched by AndroidKit's receiver on the year, month, day, hour, minute,
  second and weekday, in the components' time zone; the era, week and weekday-ordinal components count only for the
  first date. Smaller time units than the smallest given are zero, as on iOS.
- **Background actions and dismissals** that come while the app isn't in front wait until it next becomes active;
  Android doesn't launch the app in the background for them.
- **Not supported:** content extensions (`supportsContentExtensions` is false, and a content extension never runs),
  communication notifications (`updating(from:)` throws, and `UNNotificationAttributedMessageContext` waits for
  Intents' `INSendMessageIntent`), critical alerts, CarPlay, announcements, provisional and
  ephemeral authorization, previews settings and summary formats. Named, ringtone and critical sounds play the
  default sound, action icons and `.destructive`/`.authenticationRequired` don't change the button, audio and
  video attachments aren't shown, and Android shows at most three actions.
- **Attachments are copied, not moved:** the original file stays. Copies stay in the folder until the app removes
  them.
- **Time interval triggers stop the app** for an interval that isn't positive, or under 60 seconds when repeating,
  as iOS does.
- **Delegate methods are `@MainActor`.** The center calls them on the main thread, and the annotation lets a
  main-actor type (an app delegate) conform in Swift 6 without `@preconcurrency`. A type that isn't isolated conforms
  as before, so Swift 5 code is unchanged. The requirements and their default implementations are
  `@preconcurrency`, so Swift 6 code that calls them off the main actor gets a warning rather than an error.

</details>
