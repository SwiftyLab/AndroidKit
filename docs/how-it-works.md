[AndroidKit](../README.md)

# How it works

How UIKit runs on Android, from the API surface down to the pixels. Start with the overview below, then open the topic you need. Each page keeps a short summary visible; expand a section for the details.

## UIKit

The goal is that ordinary UIKit code (an `@main` app delegate, view
controllers, views, `UIColor`, `UIFont`, `UIImage`, Auto Layout) compiles unchanged and runs as an
Android app. It has no Android views and almost no Java: it uses the NDK's C APIs, plus a few
Android framework APIs called through JNI (window insets, the soft keyboard, the clipboard and
accessibility settings), and a few small Java classes for what only Java can do: letting TalkBack read
UIKit's views (see [Accessibility](uikit/accessibility.md#accessibility)), connecting the input method to UIKit's text (see
[Text input](uikit/text.md#text-input)), spell checking (see [Text services](uikit/text.md#text-services)), starting system pickers,
printing and notifications (see
[Documents, printing and notifications](uikit/services.md#documents-printing-and-notifications)), and keeping new intents (see
[System and environment](uikit/services.md#system-and-environment)). AndroidKit draws every pixel itself, the way Core
Animation and UIKit do on iOS. The only Android views that draw are web views (see [WebKit](frameworks/webkit.md#webkit)) and
video (an `AVPlayerLayer`'s `TextureView`, see [AVFoundation](frameworks/avfoundation.md#avfoundation)), each in a panel window kept
over its place on screen;
`SFSafariViewController`, the system pickers and the composers open other apps' screens (see
[SafariServices](frameworks/webkit.md#safariservices) and [System apps' frameworks](frameworks/system-apps.md)). Apps have Android's
Material look by default, with the device's colors, and can switch to iOS's or a look of their own (see
[Themes](uikit/themes-and-controls.md#themes)).

AndroidKit is an independent project. It isn't affiliated with or endorsed by Apple, and contains none of
Apple's implementation code or artwork: the API's names, signatures and constant values follow the iOS SDK, and
what's behind them is written here, on the [third-party libraries](../README.md#third-party-code) listed in the README.

## Topics

| Page | What it covers |
| --- | --- |
| [API surface, app lifecycle and views](uikit/architecture.md) | How UIKit's API is generated and filled in, how an app starts and runs on Android's threads, and how views and windows map to the screen.. |
| [Rendering, animation and drawing](uikit/rendering.md) | How layers become pixels: drawing off the main thread, the Vulkan renderer and the CPU fallback, and Core Animation's animations.. |
| [Text, TextKit and text input](uikit/text.md) | Text drawing and layout, TextKit 1 and 2, the input method bridge and the text services (spell checking, find and replace).. |
| [Auto Layout, scrolling and gestures](uikit/layout-and-gestures.md) | Auto Layout's solver, scroll views and gesture recognizers, and menus and interactions.. |
| [Tables, collections and drag and drop](uikit/lists-and-drag-drop.md) | Table and collection views, compositional layouts and lists, and drag and drop inside the app.. |
| [Navigation, containers and presentation](uikit/navigation-and-presentation.md) | Navigation controllers, the container view controllers, presenting view controllers and the app-wide controllers (status bar, storyboards, keyboard shortcuts).. |
| [Interface Builder files](uikit/interface-builder.md) | Compiling `.xib` and `.storyboard` files to Swift with `ibcodegen`, and what they may hold. |
| [JNI services, system and environment](uikit/services.md) | Documents, printing and notifications, the Android services UIKit reaches through JNI, and what UIKit reports about the device and its environment.. |
| [Accessibility and keyboard focus](uikit/accessibility.md) | How TalkBack reads UIKit's views, the accessibility settings, and the focus system a hardware keyboard drives.. |
| [Packaging](uikit/packaging.md) | How an app becomes an APK: the plain packaging script, and Gradle for Android libraries from Maven and iOS resources.. |
| [Themes, controls and pickers](uikit/themes-and-controls.md) | The app's look (Material by default, iOS's or a theme of its own), how controls draw in each theme, and the pickers, calendar and search bar.. |
| [Limits](uikit/limits.md) | Where UIKit on Android behaves differently from iOS, or does less. |
