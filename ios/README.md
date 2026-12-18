# Time Bands for iPhone

The native iOS version of [Time Bands](https://time-bands.netlify.app), written in SwiftUI, with Home Screen and Lock Screen widgets. It has the same features as the web app:

- Synced, scrollable bands for each place, with **Now** to return to the current time
- Daylight shading from real sunrise and sunset, which can be turned off
- A colour per place
- Office hours per place (9:00–18:00 by default) and default sleep hours
- Pinned times, saved under a name
- Go to any date and time, in any of your places' local time
- Default and minimal layouts, home place, rename, reorder
- Light and dark mode

Plus two widgets:

- **Can I reach them?** shows whether each place is in office hours, early, evening, weekend, awake or asleep, and when that changes. Small, medium and Lock Screen sizes.
- **Pinned time** shows your next pinned time in every place, with a countdown. Small, medium and two Lock Screen sizes.

Requires iOS 17 or later.

## Building

The Xcode project is described in [`project.yml`](project.yml) and generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen), so the repo holds only source files.

1. Install Xcode and XcodeGen (`brew install xcodegen`).
2. In this `ios` folder, change the placeholder ids to your own:
   - the bundle ids `com.example.timebands` and `com.example.timebands.widgets` in `project.yml`
   - the App Group `group.com.example.timebands` in `project.yml` and in `AppGroup.id` at the top of `TimeBands/Model.swift`
3. Run `xcodegen` to create `TimeBands.xcodeproj`, then open it.
4. For both targets, under **Signing & Capabilities**, choose your Team.
5. Select the **TimeBands** scheme and your iPhone, then press **⌘R**.

With a free Apple ID, apps installed from Xcode stop opening after 7 days; run them from Xcode again to renew.

## Source files

| Path | What it does |
|---|---|
| `project.yml` | Xcode project description for XcodeGen |
| `TimeBands/TimeBandsApp.swift` | App entry point |
| `TimeBands/ContentView.swift` | Main screen: dragging, Now, Pin and Go to date buttons, menu |
| `TimeBands/BandView.swift` | One band: header, shading, hour ticks, the "now" line |
| `TimeBands/Sheets.swift` | Add place, Edit places, Go to date, Default hours & sleep, Pinned times, Band settings |
| `TimeBands/Store.swift` | Places and settings; saves them where the widgets can read them |
| `TimeBands/Model.swift` * | Places, office hours, sleep hours, pinned times, saving |
| `TimeBands/TimeMath.swift` * | Local time, formatting, colours, sun position |
| `TimeBands/Locations.swift` * | Coordinates for each time zone, used for sunrise and sunset |
| `TimeBands/Availability.swift` * | In office / early / evening / weekend / awake / asleep, and when that changes |
| `TimeBands/Assets.xcassets` | App icon |
| `TimeBandsWidgets/TimeBandsWidgets.swift` | Both widgets, all sizes |
| `*.entitlements`, `TimeBandsWidgets/Info.plist` | App Group access and widget extension settings |

\* Shared by the app and the widget extension.

## Data

The same as the web version: time zones and daylight saving rules come from the IANA Time Zone Database built into iOS, updated with iOS updates. Sunrise and sunset are calculated on the device using the US Naval Observatory's approximate solar position formulas. Coordinates come from the IANA `zone.tab` reference cities. The app makes no network requests.
