# Time Bands

An app for tracking time across time zones, as a web app (PWA) and a native iPhone app with widgets.

**Try it: [time-bands.netlify.app](https://time-bands.netlify.app)**

Rather than just listing the current time in different places, Time Bands is designed to answer two questions:

1. When it is X o'clock where I am, what time will it be in places A, B, C…?
2. When it is Y o'clock in place A, what time will it be for me (and in B, C…)?

Each place is a horizontal band of hours. Drag any band and all of them move together, so the line in the middle always marks the same moment everywhere.

The UI is inspired by an iOS app called Synchronize, which I used for exactly this until it disappeared from the App Store and didn't come back after I moved to a new phone. It seemed like a perfect case for vibe-coding, and here we are.

## Features

- **Synced bands.** Places are shown as scrollable horizontal bands that move together. Drag to scrub through time, tap a spot to jump there, and use **Now** to return to the current time.
- **Daylight shading** from real sunrise and sunset for each place and date, so you can see when it's dawn, day, dusk or night there. It can be turned off.
- **A colour per place**, which also follows the day and night shading.
- **Office hours per place**, shown as a strip along the bottom of the band, with 9:00–18:00 as the default. Leave them off for places where you don't work with anyone, like family.
- **Sleep hours**, a default window when people are likely asleep.
- **Pinned times**: save a moment under a name (e.g. "Team call") and jump back to it later.
- **Go to any date and time**, entered in any of your places' local time. Daylight saving changes and seasonal daylight are taken into account.
- **Two layouts**: default, and a minimal one with the name and time drawn on the band itself.
- **Rename, reorder and choose a home place.**
- **Light and dark mode**, following your system setting.
- **Works offline** once installed.

## Repository layout

| Folder | What's in it |
|---|---|
| [`web/`](web) | The web app (PWA), ready to deploy as-is |
| [`ios/`](ios) | The native iPhone app (SwiftUI) with Home Screen and Lock Screen widgets. See [`ios/README.md`](ios/README.md) |

## Install

Time Bands is a progressive web app (PWA). Open [time-bands.netlify.app](https://time-bands.netlify.app) in a browser, then:

- **iPhone / iPad (Safari):** Share → Add to Home Screen.
- **Android (Chrome):** use **Install app** in the Time Bands menu, or Chrome's own ⋮ → Add to Home screen / Install app.
- **Desktop (Chrome, Edge):** the install icon in the address bar, or **Install app** in the Time Bands menu. It then opens in its own window.

After the first visit it runs without an internet connection.

### iPhone app

There's also a native iPhone version with the same features, plus two widgets: **Can I reach them?** (who's in office hours, awake or asleep, and when that changes) and **Pinned time** (your next pinned time in every place, with a countdown). It isn't on the App Store; build it from [`ios/`](ios) with Xcode.

## How the web app works

- **No dependencies, no build step.** Everything is in one `index.html`: plain HTML, CSS and JavaScript, with the bands drawn on `<canvas>`. Fonts are the system font (San Francisco on Apple devices).
- **Everything runs on the device.** After loading, the app makes no network requests. There are no accounts, analytics or trackers.
- **Storage:** places and settings are saved in the browser's `localStorage`, so they stay on the device and don't sync between devices or browsers.
- **Offline:** `sw.js`, a service worker, caches the app. The page itself is fetched network-first, so a new version arrives as soon as you open the app online; the saved copy is used offline.

### Files (in `web/`)

| File | Purpose |
|---|---|
| `index.html` | The whole app |
| `sw.js` | Service worker for offline use |
| `manifest.webmanifest` | App name, colours and icons for installing |
| `icon-*.png`, `apple-touch-icon.png` | App icons, including maskable versions for Android |

### Running locally

Serve the `web` folder with any static web server, for example:

```sh
cd web
python3 -m http.server 8000
```

Then open <http://localhost:8000>. Service workers only run on `https://` or `localhost`, so offline mode and installing won't work from a `file://` address.

### Deploying

The app uses relative paths only, so any static host works: GitHub Pages, Netlify, Cloudflare Pages and so on. Publish the `web` folder; on Netlify, set **Publish directory** to `web` when connecting the repo. Installing requires HTTPS.

## Where the data comes from

### Time zones and daylight saving time

Time Bands has no time zone data of its own. The web app uses the browser's built-in [`Intl`](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Intl) API, which is backed by the [IANA Time Zone Database](https://www.iana.org/time-zones) (also called tzdata or the Olson database), shipped inside the browser and operating system via ICU. The iPhone app uses the same database through iOS's `TimeZone`.

**Keeping it up to date:** when a country changes its time zone or daylight saving rules, IANA publishes a new tzdata release, and browser and OS vendors include it in their regular updates. Keeping the browser or iOS up to date is enough; the app itself needs no changes.

The list of searchable places comes from the browser too (`Intl.supportedValuesOf('timeZone')`). A few extras are built in:

- **City aliases** such as San Francisco, Munich or Mumbai, for cities that share a time zone with a better-known city.
- **Ukrainian spellings** (Kyiv, Zaporizhzhia, Uzhhorod) in place of older transliterations that still appear in some time zone identifiers, e.g. `Europe/Kiev`.

### Sunrise, sunset and daylight shading

Daylight shading is calculated, not downloaded. For every quarter hour on a band, the app computes the sun's elevation for that place and moment using the US Naval Observatory's low-precision formulas for the sun's position and Greenwich sidereal time. These are accurate to well under a degree, which is more than enough for shading.

- **Below −12°** (nautical twilight) is night. Between −12° and the horizon the band shades through twilight. Low sun is warm-toned, and full daylight starts around 10°.
- Because it's calculated, it's correct for any date, past or future, including polar day and night.

**Location coordinates:** each time zone uses the coordinates of its reference city from the IANA database's `zone.tab` / `zone1970.tab` files, embedded in the app. The built-in city aliases carry their own coordinates. These only change if the IANA database adds new zones, in which case the embedded list can be regenerated from the latest release.

## Credits

- Inspired by **Synchronize**, an iOS app that's no longer available.
- Time zone data: [IANA Time Zone Database](https://www.iana.org/time-zones) (public domain), via the browser's `Intl` API and iOS.
- Solar position: formulas published by the [US Naval Observatory](https://aa.usno.navy.mil/faq/sun_approx).
- Built with the help of [Claude](https://claude.ai) by Anthropic.
