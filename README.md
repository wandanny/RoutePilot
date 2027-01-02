# RoutePilot

Offline-first courier route helper for a small delivery operation around Taiping, Kamunting and Simpang, Perak. There are two native apps in this repository:

| Platform | Location | Status |
|---|---|---|
| Android | `app/` | Native Kotlin/Compose app, v2.5.0, debug build and tests passing |
| iPhone | `ios/` | Native SwiftUI app, v2.5.0, unsigned IPA built on GitHub Actions and sideloaded with AltStore |

Product decisions are in `SPEC.md`. Visual systems are in `DESIGN.md` (Android) and `ios/DESIGN.md` (iOS), with a preview at `ios/design-preview.html`.

## What both apps do

- Scan a parcel label with the camera. AI reads it first; on-device OCR is the automatic fallback when the AI key is missing, a request fails, or there is no signal. You confirm the recipient, address, postcode and phone before anything is saved.
- Share a Google Maps link or `geo:` destination into either app; both confirm it as a stop before saving. Both detect duplicate tracking IDs and let you open the existing stop, add anyway, or skip.
- Choose **Reading order** in AI settings: on-device first or AI first. Both platforms now default to **AI first**, backed by a 20-label accuracy test; on-device stays available as a faster, private option. An explicit "Improve with AI" button rescues a weak label in either mode.
- Multi-photo import: select a batch from the gallery and every image goes through AI, with one confirm sheet per label and a final count of failures.
- Duplicate tracking-ID detection is scoped to the active route, so resetting for a new shift doesn't block re-importing the same parcels.
- **Postcode-aware geocoding + cluster guard**: matches more than 15 km from a known recipient postcode are rejected, and with 3+ geocoded stops any point more than 50 km from the route cluster is cleared as unresolved. This stops simplified list addresses from adding 185 km detours.
- **Screenshot import**: select one or more screenshots of a courier delivery list; AI extracts rows with a valid AWB into an editable review list where you untick or fix anything before adding all selected stops. User-initiated only — no background screen reading.
- **QR match**: scanning an SPX QR/barcode matches the AWB against saved stops and offers Open existing / Mark Done / Skip.
- Saved addresses are cleaned before geocoding: AWB codes, label section headers and postcodes that don't match the recipient block are removed, keeping the original raw text.
- Keep stops in a local, offline-first store. No account, no backend, no sync, no required proof-of-delivery submission or signatures. An optional local POD photo can be attached per stop and is deleted with the 7-day purge.
- Order stops with road durations, ending at the farthest efficient stop. "Optimize now" re-plans on demand, and the order is refreshed as stops are completed.
- Show an in-app map with numbered stops, a route line and recenter, plus a Google Maps handoff that splits long routes into batches of nine stops.
- Record Done / Failed with reasons, exceptions and an archive; review a summary; reset a route after confirmation.
- Support delivery windows with a notification 30 minutes before a window opens.
- Back up and restore all data as a local JSON file. Route data is stored on-device; label images, failed share text and reverse lookups may use network services when enabled. A fixed 7-day purge clears customer PII from archived stops while keeping the address and coordinates for reuse.

## Android

- **v2.5.0 adds RouteKing-inspired courier workflow tools, all local** — zone letters (A–Z) auto-grouped by taman/kampung and editable on the stop card/detail sheet; a **Bag sort** camera mode that scans barcodes continuously and shows a big **STOP #N** plus zone letter with vibration; the same big STOP #N appears on a duplicate AWB scan; a customer's shared Maps/`geo:` pin near a pending stop offers to update that stop's pin; manual COD per stop and a configurable RM/parcel rate feed today + month-to-date earnings in Summary & earnings; and an optional local POD photo (camera or gallery).
- **v2.4.0 adds adjustable Maps handoff, draggable pins, time-window-aware optimization and import progress** — reorder stops with ↑/↓ inside the batch sheet (works even when locked), set a manual start origin, drag a misplaced pin onto the right door, and see "Reading 3 of 9" during long imports.
- **v2.3.1 adds postcode-aware geocoding** so imported Taiping addresses cannot be pinned 185 km away in Seberang Perai.
- **v2.3.0 adds screenshot import**: take a screenshot of the To-do list yourself and RoutePilot extracts the rows via AI into a bulk review sheet, then optimises and hands the route to Google Maps as usual.
- **v2.2.1 makes AI the default on both platforms**, adds multi-photo AI batch import and cleans saved addresses before geocoding so stray AWB codes and sender postcodes cannot send the map to the wrong city.
- **v2.2.0 adds a Reading order setting**: AI settings now lets you choose On-device first or AI first for label scanning. Android defaults to AI first (its on-device recogniser is weaker on creased labels); iOS defaults to on-device first for speed and privacy. The other reader runs automatically only on failure or an empty result — warnings alone never trigger a silent cloud call.
- **v2.1.0 adds share/geo: receivers**: share a Google Maps link or `geo:` destination into RoutePilot and confirm it as a stop. Short links are resolved online; coordinates-only shares get a reverse-geocoded label; unparseable text is shown for manual editing, with an optional lucif fallback when you have consented. Every stop carries a source badge and its raw share text.
- **v2.0.0 reached parity with iOS v1.1.0**: the shared enriched offline address index, a per-route **Lock route order** pill, and the same four-destination layout (Route, Scan, Map, Archive) with a Failed filter chip.
- Kotlin, Jetpack Compose (Material 3), Room, Koin, CameraX + ML Kit, WorkManager, single module.
- Parcel labels are parsed from "Recipient Details / Penerima"; the barcode is used only as a duplicate tracking-ID key.
- Geocoding tries the shared enriched offline index first, then TomTom, Android's geocoder and Nominatim. No AI-estimated coordinates are used. Routing uses OSRM road durations plus a local open-path solver. While the route is locked, geocoding still runs but the saved stop order stays fixed until you unlock; an incoming share is appended without re-planning.
- Includes CSV import/export (appended to the active route, with source and tracking-ID columns), drag/pin/manual reorder, Waze/Google Maps chooser with a batch sheet, mini-map stop previews, light/dark themes and an opening route-line loading animation. Duplicate detection by exact tracking ID now runs on every add path.
- AI requests use your own lucif.ai key, stored encrypted on-device, behind a one-time consent sheet. The label image is cropped and downscaled before sending.

Build (JDK 21, Android SDK platform 36):

```powershell
cd app
.\gradlew.bat assembleDebug
```

APK: `app/build/outputs/apk/debug/app-debug.apk`

The v2.5.0 build is published at the [v2.5.0-android release](https://github.com/wandanny/RoutePilot/releases/download/v2.5.0-android/RoutePilot-v2.5.0.apk) as `RoutePilot-v2.5.0.apk`. It is debug-signed, so it can be sideloaded directly.

Install on a connected device or emulator:

```powershell
adb install -r app\build\outputs\apk\debug\app-debug.apk
```

Run JVM unit tests:

```powershell
cd app
.\gradlew.bat test
```

## iPhone

SwiftUI, SwiftData, MapKit, iOS 17+, no third-party SDK. Built unsigned by `.github/workflows/ios-build.yml` on a macOS runner, then signed on your iPhone with AltStore and a free Apple ID. No paid Apple Developer Program, no Mac required locally.

Key features in v2.5.0:

- Four tabs: Route, Scan, Map, Archive. Exceptions are the Failed filter on Route.
- AI-first scanning with automatic Apple Vision fallback, editable confirmation, and a "Read by AI" / "Read on device" badge.
- **Local-first geocoding**: a bundled 8,754-entry enriched offline index for Taiping/Kamunting/Simpang (OSM addresses, Overture Places, MCMC/GeoNames postcodes and aliases) is tried first. Matches are conservative (house number + street, postcode when present); ambiguous addresses fall through to an online geocoder. The same index ships with Android v2.2.0.
- Optional free TomTom key (Route options → Maps settings) for better Malaysia address coverage and road routing. Apple `CLGeocoder` and Nominatim remain fallbacks; OSRM and a straight-line polyline are used when routing is unavailable.
- Every successful geocode is cached permanently on-device. The index checks for updates weekly, with a manual check and cache-clear control in Maps settings.
- MapKit map with numbered markers, route polyline and a glass stats panel; batched Google Maps handoff with a visible batch tally.
- Delivery windows in Add/Edit, 30-minute notifications, up/down reorder in the detail sheet, JSON backup/restore, custom app icon, route-line loading animation, full light/dark mode, Dynamic Type and VoiceOver.
- Optional per-route **Lock route order** switch: while locked, geocoding still runs but the saved stop order stays fixed until you unlock; new stops append, and "Optimize now" asks before overriding. A **Locked** pill sits beside the Route title.
- **v2.5.0 adds RouteKing-inspired courier workflow tools, all local** — zone letters (A–Z) auto-grouped by taman/kampung and editable on the stop card/detail sheet; a **Bag sort** camera mode that scans barcodes continuously and shows a big **STOP #N** plus zone letter with vibration; the same big STOP #N appears on a duplicate AWB scan; a customer's shared Maps/`geo:` pin near a pending stop offers to update that stop's pin; manual COD per stop and a configurable RM/parcel rate feed today + month-to-date earnings in Summary & earnings; and an optional local POD photo (camera or gallery).
- **v2.4.0 adds adjustable Maps handoff, draggable pins, time-window-aware optimization and import progress** — reorder stops with ↑/↓ inside the batch sheet (works even when locked), set a manual start origin, drag a misplaced pin onto the right door, and see "Reading 3 of 9" during long imports.
- **v2.3.1 adds postcode-aware geocoding** using the bundled index's postcode centroids (15 km guard) for both cached and online results.
- **v2.3.0 adds user-initiated screenshot import**: select one or more delivery-list screenshots; AI extracts rows into an editable review list before adding them to the route.
- **v2.2.1 makes AI first the default**, adds multi-photo AI import from the library, and cleans addresses before geocoding using the recipient postcode only.
- **v2.2.0 adds Reading order and fixes the photo-library picker**: AI settings now offers On-device first / AI first, defaulting to on-device on iOS (Android defaults to AI), plus an explicit "Improve with AI" button on the scan confirm sheet. Choosing a label from the photo library now opens the library on the first tap.
- **v2.1.0 reaches feature parity with Android 2.1.0**: a "Share to RoutePilot" extension accepts Maps links and `geo:` destinations, hands them to the app through `routepilot://draft`, reverse-geocodes coordinates with MapKit and opens the same pre-filled Add sheet. Exact tracking-ID duplicate detection now runs on Add, Scan, CSV import and shared stops, with Open existing / Add anyway / Skip.
- v1.2.0 added editable Tracking ID, Source and Raw text fields on Add/Scan, a 7-day PII purge for archived stops with a "Cleared" badge, and the same on-device/privacy wording as Android. CSV export remains intentionally out of scope on iOS.

Download the latest published unsigned IPA from the [v2.5.0-ios release](https://github.com/wandanny/RoutePilot/releases/download/v2.5.0-ios/RoutePilot-v2.5.0.ipa). In AltStore, use **Install from URL** with that link, or share the IPA from Files.

Because the signing certificate is free, it expires after **7 days**. Keep AltServer running on the PC and use **Refresh All** in AltStore at least weekly, or the app will stop opening. See `ios/README.md` for full sideload instructions.

## Build and test the iPhone app

No Mac is needed locally. Push to GitHub; the workflow generates the Xcode project with XcodeGen, runs unit tests on an iOS simulator, builds an unsigned release app, packs the IPA and uploads it as the `RoutePilot-unsigned-ipa` artifact. CI is the only Swift compile check — the Windows development machine cannot build iOS code.

Unit tests cover label parsing, CSV parsing, the route solver, area validation and the 7-day retention cutoff. CI runs them on the macOS simulator.

## Repository layout

- `SPEC.md` — approved product spec and version history.
- `DESIGN.md`, `brief-preview.html` — Android visual system.
- `ios/DESIGN.md`, `ios/design-preview.html` — iOS visual system and preview.
- `app/` — Android Gradle project.
- `ios/RoutePilot/` — SwiftUI sources; `ios/data/` and `ios/benchmark/` contain the generated address index, its version file and the benchmark scripts. `ios/benchmark/generate_enriched_index.py` builds the shared enriched index bundled by both apps (`app/app/src/main/assets/taiping-addresses.jsonl`, `ios/RoutePilot/taiping-addresses.jsonl`).
- `logo-concepts/` — brand mark concepts; concept 2 is the chosen mark.
- `sample-stops.csv` — example CSV import file for Android.

## Licence and attribution

Route data is stored locally and is never sold or synced. The shared enriched offline index combines OpenStreetMap data (Open Database Licence), Overture Places (CDLA Permissive 2.0 / Apache 2.0) and MCMC/GeoNames postal data (CC BY 4.0); attribution appears in the iOS Maps settings and Summary screens. Map tiles and routing data carry their own provider terms.

## Out of scope

No backend, accounts, cloud sync, required proof-of-delivery submission/signatures, real `.xlsx` support, Wear OS, tablets, or paid Apple Developer Program features such as TestFlight/App Store distribution.
