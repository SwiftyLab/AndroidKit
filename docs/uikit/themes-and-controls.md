[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Themes, controls and pickers

The app's look (Material by default, iOS's or a theme of its own), how controls draw in each theme, and the pickers,
calendar and search bar.

On this page:

- [Themes](#themes)
  - [Controls in themes](#controls-in-themes)
  - [Bars in themes](#bars-in-themes)
  - [Lists in themes](#lists-in-themes)
  - [Alerts, menus, sheets and pickers in themes](#alerts-menus-sheets-and-pickers-in-themes)
  - [Motion in themes](#motion-in-themes)
  - [Phone makers' looks](#phone-makers-looks)
  - [Choosing the theme at build time](#choosing-the-theme-at-build-time)
- [Controls](#controls)
- [Pickers, calendar and search](#pickers-calendar-and-search)

## Themes

`UITheme` holds the values behind UIKit's semantic colors (`label`, `systemBackground`, `separator`, …), the default
tint and the text styles ([Implemented/Theme](../../Sources/UIKit/Implemented/Theme)), and Material's color roles
(`surfaceContainer`, `onPrimary`, …), and the sizes, shapes and colors of controls, bars, lists, alerts, menus, sheets
and pickers, and how they move. The built-in themes:

<details>
<summary>More about Themes</summary>

- **`.material`**, the default: Material 3's colors, text sizes, controls, bars, lists and overlays (see below). On Android 12 and later it takes the device's own colors (from
  the wallpaper) and follows them when they change; elsewhere it has Material's baseline colors.
- **`.iOS`**: the look of iOS. `UITheme.current = .iOS`, or `make apk THEME=iOS`, gives the whole app this look.
  Its bars and sheets are iOS 26's: a tab bar floating in a capsule over the content, bar button items and the back
  button (the chevron alone) in glass capsules in a 54-point navigation bar, and sheets below full height inset from
  the screen's edges with 38-point corners. As on iOS 26, items in glass are in the label color, not the bar's
  `tintColor` (an item's own tint still applies), and segmented controls are capsules without dividers. Glass is a nearly opaque color here, without blur or refraction; image
  items share a capsule and titled ones have their own, but capsules don't merge or morph as they change; the tab bar
  doesn't minimize or show a separate search tab, its lens doesn't follow a drag across the items, and with fewer than
  four tabs its capsule is a little wider than iOS's. A floating
  sheet's content is laid out at the sheet's width, where iOS lays it out at the screen's and scales it down.
- **`.iOSCompatible`** (`THEME="iOS Compatible"`): iOS before iOS 26, which an app keeps there with
  `UIDesignRequiresCompatibility`: plain bar items with the back title in a 44-point bar, a tab bar across the screen,
  sheets at the screen's edges, and segmented controls with rounded corners and dividers. Choose it yourself: Android doesn't read that Info.plist key.
- **`.material(seed:)`**: the same with colors made from a brand color, the same on every device.

```swift
var theme = UITheme.iOS
theme.name = "Brand"
theme.colors.primary = UITheme.Color(light: .systemGreen, dark: .systemMint)
theme.typography[.headline] = .init(size: 18, weight: .bold)

UITheme.current = theme                 // the whole app, at launch or while it runs
UITheme.current = .material(seed: .systemGreen)
someView.traitOverrides.theme = .iOS    // one view or view controller, and what's inside it
```

- The theme is a trait (`UITraitTheme`), so it's inherited, and `registerForTraitChanges` hears when it changes.
- What the app sets itself, or through `appearance()`, wins over the theme.
- Colors named after a hue (`systemBlue`, `systemRed`, …) are the same in every theme. `tintColor` follows it.
- A copy of `.material` with some colors changed still follows the device for the rest.
- `UITheme.named("material")` finds a theme by its name, in any case. `UITheme.register(theme)` adds the app's own.
- `theme.withoutDeviceColors()` keeps a theme that follows the device's colors to its own colors.
- Themes are `Codable`. `UITheme` isn't part of Apple's UIKit, so wrap its uses in `#if os(Android)` in shared code.

</details>

### Controls in themes

`theme.controls` has one style for each of these controls, with its sizes, corners, colors in each state, and what its
parts look like ([UITheme+Controls.swift](../../Sources/UIKit/Implemented/Theme/UITheme+Controls.swift)). `.iOS` has iOS's
measurements. `.material` has the values of androidx material3's tokens
([UITheme+MaterialControls.swift](../../Sources/UIKit/Implemented/Theme/UITheme+MaterialControls.swift) names each source):

<details>
<summary>More about Controls in themes</summary>

| Control | In `.material` |
| --- | --- |
| `UIButton` with a configuration | `.filled()` and `.borderedProminent()` are filled buttons, `.plain()` and `.borderless()` text buttons, or outlined ones with a `background.strokeWidth`, and the others tonal. They're 40 points high by default (Material's Small), 32 for `.mini` and `.small` (XSmall) and 56 for `.large` (Medium). The round corners get smaller while pressed. `.destructive` buttons have the error colors. Material has no glass: `.glass()` and `.clearGlass()` are tonal capsules, without blur, rim or shadow, whatever the tint (glass doesn't take it on iOS either), and the prominent glass styles are filled. |
| `UIButton(type: .system)` | A text button's font and colors in the layout it had: the padding shows only in the state layer. Close, info and add buttons have Material's plain glyphs. `.custom` buttons are the app's own and stay as they are. |
| `UISegmentedControl` | A connected button group of tonal buttons, 40 points high, with the selected one as a capsule. |
| `UIStepper` | Material has none. This is a connected group of two tonal buttons, as wide as iOS's and 40 points high. |
| `UITextField` with `.roundedRect` | An outlined text field with a 2-point primary border while editing. It's outlined, not filled, as a `UITextField` has no label to fill the room a filled one keeps for it. 56 points is its intrinsic height; a frame or constraint can make it shorter. Other border styles stay as they are. |
| `UISwitch` | 52 × 32 points, with an outline when off. The thumb is 16 points when off, 24 when on and 28 while pressed. |
| `UISlider` | A 16-point track with a gap on either side of a narrow bar, and a dot at its end. Value images, ticks, neutral values and the app's own images still work. |
| `UIProgressView` | A gap between the filled part and the rest of the track, and a dot at its end. `.bar` has square ends. |
| `UIActivityIndicatorView` | Compose's turning arc, with its timing: 40 points for `.large`, 20 for `.medium`. |
| `UIPageControl` | 8-point dots in primary and outlineVariant. Material has no page dots, so these sizes and colors are ours. |
| `UIRefreshControl` | An arrow on a 40-point disc that becomes the turning arc. It still makes room above the content, as UIKit does, where Material's floats over it. |
| `UIVisualEffectView` with a `UIGlassEffect` | Not glass: a surface in the view's corners, surfaceContainerHigh with a shadow (one for Material's Level 1), as a search bar or an elevated chip over a map. `.clear` glass is 85% opaque, and glass with a `tintColor` is that color. `theme.controls.glass` holds these; without it, as in `.iOS`, glass blurs. |

```swift
var theme = UITheme.material
theme.controls.switch.onTrack.normal = .init(\.tertiary)    // follows theme.colors.tertiary
theme.controls.slider.trackCorner = .small                  // theme.shapes.small
theme.shapes.small = 6
```

- `onTintColor`, `minimumTrackTintColor`, `thumbTintColor` and so on win over the theme's colors, also when they're set
  through `appearance()`. Sliders and progress views are filled with `tintColor`. In a disabled control the app's color gets
  the theme's disabled opacity.
- In a button, the configuration's `cornerStyle`, `background`, `baseForegroundColor`, `baseBackgroundColor`, `imagePadding`
  and `contentInsets` win, as does a `tintColor` of its own: the button then has iOS's shades of it. So do a segmented
  control's `selectedSegmentTintColor` and title attributes. Without title attributes, the title on such a tint is black or white.
- A change of theme changes the controls' intrinsic sizes, so Auto Layout and stack views lay them out again. A control
  that had the old theme's size as its frame gets the new one's, except page controls, whose dots stay centered in it,
  buttons and text fields.
- Selected text has the tint behind it at `textSelectionOpacity`: 0.25 in `.iOS` and 0.4 in `.material`.
- Material's switch shows a state layer around its thumb while touched, under a pointer or focused, and buttons, segments
  and steppers show one over themselves, where iOS's dim
  ([ControlStateLayer.swift](../../Sources/UIKit/Implemented/Controls/ControlStateLayer.swift)). A press is a
  [ripple](#motion-in-themes).
- In `.material`, buttons, segmented controls, steppers, switches, sliders and page controls take touches in at least 48 × 48 points around their center
  (`minimumTouchTarget`), without taking more room. Other controls under the finger come first, and as always in UIKit a
  superview only passes on touches inside its own bounds.

</details>

### Bars in themes

`theme.controls` also has `navigationBar`, `toolbar`, `tabBar` and `searchBar`
([UITheme+Bars.swift](../../Sources/UIKit/Implemented/Theme/UITheme+Bars.swift), which names the source of each Material value):

<details>
<summary>More about Bars in themes</summary>

| Bar | In `.material` |
| --- | --- |
| `UINavigationBar` | A top app bar of 64 points. The title is at the leading side, unless the app sets `titleAlignment = .center` or a `titleView`. The back button is an arrow without the previous title, which screen readers still read; a `backButtonTitle`, `backBarButtonItem` title or back indicator image that the app sets shows. Icons are 24 points in touch targets of 48. Cancel items (`.cancel`) are the close icon, as in a full-screen dialog, and still read "Cancel" (`showsCancelAsClose`); in toolbars they keep their title. Instead of a blur and a line, the bar turns from clear to surfaceContainer when content scrolls under it. |
| Large titles | The medium flexible app bar: 112 points, or 136 with a subtitle, which collapse to 64 as iOS's do. |
| `UIToolbar` | A docked toolbar of 64 points in surfaceContainer. Items that don't fit at its spacing move closer together. |
| `UITabBar` | A short navigation bar of 64 points above the safe area, with a capsule behind the selected icon, or behind the icon and title where they're side by side. More than five tabs still get the More tab. |
| Badges | 16 points high, or a dot of 6, in error, on tabs and bar button items. |
| `UISearchBar`, `UISearchTextField` | A capsule of 56 points in surfaceContainerHigh. The scope bar looks like the segmented control. |

- `UINavigationBarAppearance`, `UITabBarAppearance` and `UIToolbarAppearance`, `barTintColor`, title attributes and images win
  over the theme. So does a `tintColor` on a bar, an item or anything they're in: icons then have it, and the selected tab's
  capsule is a light shade of it.
- In compact height (a phone held sideways) Material's bars are 48 points high, as high as a touch target, where Material
  itself keeps 64.
- The content's safe area and scroll insets follow the bars' heights when the theme changes.
- The text in bars doesn't follow the text size setting in any theme, as on iOS.

</details>

### Lists in themes

`theme.controls.list` ([UITheme+Lists.swift](../../Sources/UIKit/Implemented/Theme/UITheme+Lists.swift), which names the source of each
Material value) is for `UITableView`, list layouts (`UICollectionLayoutListConfiguration`) and their cells' configurations:

<details>
<summary>More about Lists in themes</summary>

| Part | In `.material` |
| --- | --- |
| Rows | Self-sizing rows are at least 56 points high, or 72 and 88 with two and three lines. Text is 16 points and secondary text 14, or 11 at the trailing side (`.value1`, `valueCell()`). Template images are onSurfaceVariant. |
| Inset grouped sections | Material's segmented lists: each row is a container with small corners, 2 points from the next, and the section's outer corners are large. Highlighted, selected and dragged rows have large corners all round. |
| Grouped and plain sections | Rows as wide as the list, so without round corners. Grouped ones have the same gaps, and plain ones nothing between them. |
| Separators | None, until the app sets `separatorStyle` or `separatorColor`, or in a list configuration `showsSeparators`, `separatorConfiguration` or `itemSeparatorHandler`. Then the lines take the gaps' place. `separatorInset` applies to them. |
| States | A state layer over highlighted and focused rows, secondaryContainer for selected ones, also in edit mode, and tertiaryContainer for rows being reordered. |
| Headers and footers | Headers are 14 points medium as they're written, not uppercase: primary in grouped lists and onSurfaceVariant in plain ones. Footers are 12 points. |
| Sidebars | A navigation drawer's rows: 14 points medium, in a capsule when selected. |
| Accessories | Material's 24-point icons, with checkboxes for `multiselect`. |
| Swipe actions | Error for destructive actions and secondary for the others, unless `backgroundColor` is set. |

- `rowHeight`, `heightForRowAt`, section heights, `selectedBackgroundView`, background colors, and what the app changes in a content or
  background configuration win. The rest of a configuration takes the theme's values when it's shown, so its properties
  still read as UIKit's. Cells laid out with constraints of the app's are as high as those say.
- Text in `.label` or `.secondaryLabel`, whoever set it, takes the color that goes with a selected or dragged row's background.
- The gaps are between rows, not in them, so a section is higher than its rows together. The positions of `rectForRow(at:)` include them, its heights don't.
- When the theme changes, rows on screen are styled and measured again, and the others as they come.
- SwiftUI's `List` and `Form` take the same rows: inset sections with the theme's corners at their ends, Material's
  segments with their gaps and no lines (a row's `listRowSeparator(.visible)` still draws one), headers in the theme's
  style, and the theme's row height as `defaultMinListRowHeight` unless the app sets one. They follow a change of theme too.
- The section index looks the same in every theme, in the tint. The keyboard's focus ring does too.

</details>

### Alerts, menus, sheets and pickers in themes

`theme.controls` also has `alert`, `actionSheet`, `menu`, `editMenu`, `sheet`, `popover`, `scrim`, `picker`, `calendar`,
`compactDatePicker` and `searchToken`
([UITheme+Overlays.swift](../../Sources/UIKit/Implemented/Theme/UITheme+Overlays.swift), which names the source of each Material value):

<details>
<summary>More about Alerts, menus, sheets and pickers in themes</summary>

| Part | In `.material` |
| --- | --- |
| `UIAlertController`, `.alert` | A basic dialog, 280 to 560 points wide, with its texts at the leading side. The actions are text buttons in a row at the trailing side, cancel first, or below each other with cancel last where they don't fit. Destructive ones are in error, and the `preferredAction` is bold. Text fields are outlined. |
| `.actionSheet` | A bottom sheet with a drag handle and the actions as rows of 56 points, cancel last. The handle only marks it as a sheet: as on iOS, an action sheet can't be dragged. In regular widths it's a popover. |
| Menus | 112 to 280 points wide in surfaceContainer, with rows of 48. Images are before the titles. So are checkmarks, or after them in a group with images. Lines are between groups, not rows. Submenus still open in place. |
| Edit menus | Android's floating toolbar: 48 points high, without an arrow. |
| Sheets | Large corners at the top and the scrim behind them. The screen behind doesn't shrink. The grabber, which shows only with `prefersGrabberVisible`, is Material's handle. surfaceContainerLow shows where the content has no background. |
| Popovers | surfaceContainer with medium corners and no arrow, 4 points from their source. |
| Calendars | One-letter weekdays, the selected day in primary and an outline around today. The month and year are still picked with wheels, not in Material's grid of years. |
| Compact date pickers | Outlined chips of 32 points, which open a card like Material's date picker. |
| Wheels | Material has none. These are iOS's, with a secondaryContainer band behind the selection. |
| Search tokens | Outlined input chips of 32 points, filled when selected. |

- `preferredCornerRadius`, a popover's `backgroundColor` and `popoverBackgroundViewClass` (which keeps its arrow),
  `tokenBackgroundColor`, and what the app changes in an alert's text fields win over the theme.
- A popover has no arrow even when the app sets `permittedArrowDirections`, as most apps use that to place it. It still goes
  to those sides, and `arrowDirection` says which.
- These follow a change of theme while they're on screen.

</details>

### Motion in themes

`theme.motion` has the springs, durations and choices behind what UIKit moves by itself
([UITheme+Motion.swift](../../Sources/UIKit/Implemented/Theme/UITheme+Motion.swift) names the source of each Material value).
What the app animates (`UIView.animate`, its own transitions) keeps the app's timing in every theme.

<details>
<summary>More about Motion in themes</summary>

| | `.iOS` | `.material` |
| --- | --- | --- |
| Switches, button corners, segments, the tab indicator | iOS's springs | Material's FastSpatial spring |
| Presses of controls, list rows, tabs, menu and dialog items | Dim, or a gray background | A ripple from the finger, clipped to the part's corners, also for quick taps ([Ripple.swift](../../Sources/UIKit/Implemented/Controls/Ripple.swift)) |
| Push and pop | The screen slides over the whole width | Android's activity transition: both screens move by 96 points and the upper one fades, mirrored in right-to-left layouts. The swipe from the edge follows the finger in both themes, and Android's back pops. |
| Alerts | Scale and fade | Rise and fade, as Android's dialogs |
| Menus, popovers, date picker cards | Grow from the middle, or fade | Grow from the side at their source, and fade faster |
| Sheets and action sheets | Slide, ease out | Slide, Material's DefaultSpatial spring in and FastEffects out |
| Tabs | No animation | No animation |
| Past a scroll view's edge (`overscroll`) | The content moves and bounces back | The content stretches from the edge, by the distances and spring of Android's `EdgeEffect` |
| After a fling (`fling`) | `decelerationRate` | Android's `OverScroller` curve, unless the app sets `decelerationRate` |

```swift
var theme = UITheme.material
theme.motion.switch = .spring(stiffness: 800, damping: 0.6)
theme.motion.overscroll = .bounce
```

In a theme file an animation is `{ "stiffness": 800, "damping": 0.6 }`, `{ "duration": 0.3, "damping": 0.8 }` or
`{ "duration": 0.3, "curve": [0.2, 0, 0, 1] }`.

- While the content stretches, `contentOffset` stays in range, as scroll positions do on Android, so `scrollViewDidScroll` isn't
  called. Touches and `convert` follow the stretch. Nothing stretches with `bounces = false`.
- A scroll view with a `refreshControl` still moves at the top, which is how the control is shown and pulled.
- The stretch scales all of the content evenly. Android's bends it, more at the edge than far from it; the far side moves
  equally far.
- A ripple's clip has one radius, so on a part with different corners it's rounded by the largest of them.
- During a push or pop, the sides that the screens move away from show the view's `backgroundColor`, where Android extends the pixels at
  the edge.
- With the device's animations removed (`UIAccessibility.isReduceMotionEnabled`), Material's overlays and presses only fade,
  controls change at once, and nothing stretches.
- The full-screen presentation styles and the sliding of bars are the same in every theme.

</details>

### Phone makers' looks

The `UIKitThemes` product has presets after the looks of popular phones' Android versions:

<details>
<summary>More about Phone makers' looks</summary>

```swift
import UIKitThemes

UITheme.current = .oneUI
UITheme.current = .matchingDevice       // the preset for the phone's maker, otherwise .material
```

| Preset | `matchingDevice` picks it on | Based on |
| --- | --- | --- |
| `.oneUI` | Samsung | The accent in [Samsung's One UI guidelines](https://developer.samsung.com/one-ui/color/system.html), and the greys and text sizes in a community copy of Samsung's androidx resources ([sesl-androidx](https://github.com/tribalfs/sesl-androidx)). |
| `.hyperOS` | Xiaomi, Redmi, POCO | Colors and text sizes of [Miuix](https://github.com/compose-miuix-ui/miuix), a community project. |
| `.colorOS` | OPPO, realme | Colors of [COUI-Kit](https://github.com/ItosEO/COUI-Kit), a community project. Some greys are ours. |
| `.oxygenOS` | OnePlus | `.colorOS`. |
| `.originOS` | vivo, iQOO | vivo's brand blue as listed by [Simple Icons](https://github.com/simple-icons/simple-icons). The rest is ours. |
| `.nothingOS` | Nothing, CMF | Black, white and red as [a design site](https://madegooddesigns.com/nothing-brand-guidelines/) describes the brand. Most greys are ours. |

- **They're our own approximations**, made from public sources and not checked against the phones. They aren't affiliated
  with or endorsed by the manufacturers, whose names only say which look a preset is after, and contain none of their
  fonts, icons or artwork. [Presets.swift](../../Sources/UIKitThemes/Presets.swift) names the source of each set of values, and says which are ours.
- They cover colors and text sizes. Controls are `.material`'s, with the few measurements the sources have: button corners
  in `.oneUI`, button and text field corners and the switch's size in `.hyperOS`, and the height and padding of buttons in
  `.colorOS` and `.oxygenOS`.
- On Android 12 and later they follow the device's own colors, as `.material` does, so on the same phone they differ
  mostly in text sizes. `.oneUI.withoutDeviceColors()` has the preset's colors on every phone.
- `make apk THEME=oneUI` works with them, as does `THEME=matchingDevice`, if the app links `UIKitThemes`.

</details>

### Choosing the theme at build time

`make apk THEME=material` (also `make run` and `make install`) packages the app with a theme, without changing its code.
`THEME_FILE=mytheme.json` packages one written as JSON, with only the values that differ from its base:

<details>
<summary>More about Choosing the theme at build time</summary>

```json
{
  "base": "Material",
  "name": "Brand",
  "colors": {
    "primary": { "light": "#006E1C", "dark": "#7EDB7B" },
    "separator": "#80808080"
  },
  "typography": { "headline": { "size": 18, "weight": "bold" } }
}
```

| Key | Value |
| --- | --- |
| `base` | The name of the theme to start from, as `UITheme.named(_:)` takes it. Without it, the default theme. |
| `name` | The theme's own name. Without it, its base's. |
| `seed` | A brand color, `"#34C759"`, to make Material's colors from, as `.material(seed:)` does. `base` can only be `Material` then. |
| `colors` | By the names in `UITheme.Colors`: `"#RRGGBB"` or `"#RRGGBBAA"` for both appearances, or an object with `light`, `dark` and `elevatedDark` (dark sheets and popovers). An appearance that's left out keeps the base's color, but a new `dark` replaces the base's `elevatedDark` too. |
| `shapes` | The corner radii that controls share: `extraSmall`, `small`, `medium`, `large`, `extraLarge`. |
| `controls` | By the names in `UITheme.Controls` (`button`, `segmentedControl`, `stepper`, `textField`, `switch`, `slider`, `progress`, `activityIndicator`, `pageControl`, `refreshControl`, `navigationBar`, `toolbar`, `tabBar`, `searchBar`, `list`, `glass`, `stateLayer`, `minimumTouchTarget`, `textSelectionOpacity`), an object with the properties that differ: `{ "switch": { "size": [56, 32], "corner": "medium", "onTrack": "tertiary" } }`. Corners are a name from `shapes`, `none`, `full` or a radius. Titles and other text take a `size`, a `weight` or both, as in `typography`. Colors are a name from `colors`, `tint`, `"#RRGGBB"`, an object with `light` and `dark`, or `{ "color": "onSurface", "opacity": 0.38 }`. Where a color goes by state, it's one of these for every state but disabled, or an object with `normal`, `hovered`, `focused`, `pressed` and `disabled`. Lengths are from 0 to 1000, and opacities from 0 to 1. |
| `typography` | By the names of `UIFont.TextStyle` (`largeTitle`, `title1`, `headline`, `body`, …): `size` (up to 1000), `weight` (`ultraLight`, `thin`, `light`, `regular`, `medium`, `semibold`, `bold`, `heavy`, `black`), or both. |

- UIKit reads it (`assets/AndroidKit/theme.json` in the APK) before it makes the app delegate. `UITheme.current` set in code wins.
- An app's own theme can be picked by name if the app registers it by the time it has launched, for instance in
  `didFinishLaunchingWithOptions`.
- Packaging fails if the file isn't JSON. At launch, an unknown key or a bad value is logged as an error that names it
  (`make logs`) and skipped. A file that can't be read as a theme, or has an unknown `base`, is logged and the app uses
  the default theme.
- `JSONDecoder` reads the same format into a `UITheme` (it needs `base` or `seed`), and `THEME_FILE` also takes a whole
  theme encoded with `JSONEncoder`.
- `UITheme.named(_:)` also asks a C function named `androidkit_theme_named`, if the app links one. `UIKitThemes` exports
  it, so UIKit finds the presets without depending on that module. [ThemeFile.swift](../../Sources/UIKit/Implemented/Theme/ThemeFile.swift)
  documents its signature.

</details>

## Controls

The standard controls draw themselves to iOS's metrics, or to the theme's.

<details>
<summary>More about Controls</summary>

The standard controls live in [Sources/UIKit/Implemented/Controls](../../Sources/UIKit/Implemented/Controls) and
draw themselves to iOS's metrics and system colors, some of them to the theme's (see
[Controls in themes](#controls-in-themes)): `UISwitch`, `UISlider`, `UIStepper`,
`UISegmentedControl`, `UIProgressView`, `UIActivityIndicatorView`, `UIPageControl`, `UIColorWell` and
`UIButton`, both classic (`setTitle(_:for:)`, the system button types' glyphs, edge insets) and configured
(`UIButton.Configuration` with its styles, `configurationUpdateHandler`, `updateConfiguration()`, image
placement, subtitles and activity indicators; per-state titles and images set the classic way still win, as on
iOS, and a configured title wraps, so Auto Layout gives the button the height for its solved width, as it does
multi-line labels). They track touches through `UIControl`'s
`beginTracking`/`continueTracking`/`endTracking`, send their events to `UIAction`s and targets, dim when
disabled, follow `tintColor`, size themselves for Auto Layout and expose iOS's accessibility traits and
values (a stepper exposes its two halves as buttons, a segmented control one element per segment; the close,
info and add button types read as "Close", "More Info" and "Add"). A switch is mirrored right to left, a
momentary segmented control has a `selectedSegmentIndex` only while its actions run, and a sideways drag that
starts on a slider's thumb is kept from an enclosing scroll view's pan.
Shared pieces (per-state values, glyphs, drawing views) are in
[ControlSupport.swift](../../Sources/UIKit/Implemented/Controls/ControlSupport.swift). HelloUIKit's
[ControlsDemoViewController.swift](../../Examples/HelloUIKit/Sources/HelloUIKit/ControlsDemoViewController.swift)
shows each of them.

</details>

## Pickers, calendar and search

[Implemented/Pickers](../../Sources/UIKit/Implemented/Pickers) draws these controls in Swift, in the theme's look (see [Themes](#themes)):

<details>
<summary>More about Pickers, calendar and search</summary>

- [UIPickerView](../../Sources/UIKit/Implemented/Pickers/UIPickerView.swift) gives each component a wheel, a
  `UIScrollView` whose rows sit on a cylinder (scaled and faded with their angle) and that snaps to a row
  after a drag or flick. Titles, attributed titles or reused views come from the delegate; tapping a row turns
  to it. Each wheel is an adjustable accessibility element ("Medium, 2 of 4"; swipe up or down to change).
- [UIDatePicker](../../Sources/UIKit/Implemented/Pickers/UIDatePicker.swift) builds its wheels, inline calendar or
  compact pills from the mode, style, locale, calendar and time zone, with column order and 12/24-hour time from
  the locale's date format. `.automatic` is compact (count-down and year-and-month are always wheels). A
  compact pill opens the calendar or time wheels in an overlay card
  ([PickerPopover.swift](../../Sources/UIKit/Implemented/Pickers/PickerPopover.swift)). A `minimumDate` later than
  the `maximumDate` switches both off, and with no `timeZone` set the calendar's is used, as on iOS. The date
  picker isn't an accessibility element itself: TalkBack goes to its wheels ("Month", "December"), days and
  compact buttons.
- [UICalendarView](../../Sources/UIKit/Implemented/Pickers/UICalendarView.swift) shares the month grid
  ([CalendarGrid.swift](../../Sources/UIKit/Implemented/Pickers/CalendarGrid.swift)) with the inline date picker:
  swipe or use the chevrons to change month, tap the title for month and year wheels (which stay inside
  `availableDateRange`). It supports single-date, multi-date and week-of-year selection, and dot, image and
  custom-view decorations. Tapping the selected date of a single-date selection clears it, unless the
  delegate's `canSelectDate` refuses `nil`.
- [UISearchBar](../../Sources/UIKit/Implemented/Pickers/UISearchBar.swift) wraps a
  [UISearchTextField](../../Sources/UIKit/Implemented/Pickers/UISearchTextField.swift) (magnifier, clear button,
  Search return key, tokens shown as chips before the text) with a prompt, cancel, bookmark and results-list
  buttons, and a scope bar. It works on its own or as a table's header view.

</details>
