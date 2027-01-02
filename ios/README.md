# RoutePilot for iPhone (SwiftUI) — v2.5.0 (build 17)

A native iOS rebuild of the Android courier route helper. It is **not** an APK wrapper. It is signed and sideloaded with a free Apple ID — no paid Apple Developer Program.

Design source of truth: `DESIGN.md`. Visual preview: `design-preview.html`. Product spec: `../SPEC.md`.

## Build

Push to GitHub. The workflow `.github/workflows/ios-build.yml` runs on a macOS runner:

1. Generates the Xcode project with XcodeGen from `project.yml`.
2. Runs unit tests for label parsing, CSV parsing, route ordering, the 7-day retention cutoff, Maps-link parsing, the draft URL round-trip, duplicate tracking-ID detection, reading order and address cleanup on the iOS simulator. A simulator UI test for the share handoff lives in `RoutePilotUITests` but is not part of the CI gate — its SwiftData setup proved unreliable on hosted runners.
3. Builds an unsigned release app (with the Share Extension embedded), packs an IPA and uploads it as `RoutePilot-unsigned-ipa`.

No Mac is needed on your side. The Windows development machine cannot compile Swift; CI is the real build check.

## Sideload with AltStore + AltServer

1. Install **AltServer** on your Windows PC and **AltStore** on the iPhone.
2. Sign in with your free Apple ID in AltStore.
3. Connect the iPhone by USB (or Wi-Fi with AltServer running) and trust the PC.
4. In AltStore, **Install from URL** with the GitHub release URL, or share the IPA from Files.
5. Free certificates expire after **7 days**. Keep AltServer running and use **Refresh All** in AltStore at least once a week.

## Included in v2.5.0 (build 17)

- Zone letters (A–Z) grouped by taman/kampung and editable on stop cards and details; a **Bag sort** camera mode scans barcodes continuously and shows a big **STOP #N** plus zone with haptics (also shown on duplicate AWB scans).
- Customer-shared Maps/`geo:` pin near a pending stop offers to update that stop's coordinates instead of adding a duplicate.
- Manual COD (RM) per stop and a configurable RM/parcel commission rate feed today and month-to-date earnings in Summary & earnings.
- Optional local proof-of-delivery photo (camera or gallery, compressed JPEG under app documents) on the stop detail sheet, deleted on the 7-day purge.

- Four tabs: Route, Scan, Map, Archive. Exceptions are the Failed filter on Route.
- AI-first label reading via lucif.ai with automatic on-device Apple Vision fallback, editable confirmation and a source badge. Reading order can be changed to on-device first in AI settings; both v2.2.1 defaults are AI first, backed by a 20-label accuracy test.
- Multi-photo import: select any number of label photos from the library; every image is read by AI, confirmed one at a time, and failed images are skipped with a final count.
- Draggable map pins (coordinates only, address text kept), import progress counter, time-window-aware optimization, and an adjustable Maps batch sheet with ↑/↓ reordering and manual start origin.
- Postcode-aware geocoding: online and cached matches more than 15 km from a known recipient postcode centroid are rejected.
- User-initiated list screenshot import: select one or more screenshots of a delivery list; lucif extracts rows into an editable review list with include toggles before adding. No accessibility service or background screen reading.
- Address cleanup on new stops strips AWB codes, section headers and postcodes that do not match the recipient block, keeping the original raw text.
- Local-first geocoding: bundled 5,944-entry OSM address index, then an optional TomTom key, then Apple `CLGeocoder` / Nominatim. No AI-estimated coordinates.
- TomTom or OSRM road-duration route optimization with open-path ordering and "Optimize now"; straight-line map fallback when routing is unavailable.
- Delivery windows editable in Add Stop and stop details; local notification 30 minutes before a window opens.
- Manual reorder with up/down buttons in the detail sheet.
- In-app MapKit map with numbered markers, route polyline and a glass stats panel.
- Google Maps handoff in chunks of nine stops.
- Done / Failed with reason, exceptions, archive, summary, reset with confirmation.
- JSON backup and restore via the Route options sheet. Data stays local; no account, backend or sync.
- Every stop carries `trackingId`, `source` and `rawText`; Add Stop and the scan confirm sheet let you edit all three. `source` is one of `share`, `geo`, `scan`, `csv`, `manual`, `lucif`. Backups carry the three fields and still restore older files with missing keys.
- Seven-day PII purge: resetting a route stamps `archivedAt` on its stops; on launch, stops on archived routes (and restored stops with no route) older than seven days have recipient, label, phone, notes, failure note, retry time, delivery windows and raw text cleared. Address, coordinates, tracking ID, status, order, failure reason, priority and source are kept. Archived routes whose stops are all cleared show a "Cleared" badge in the Archive tab. Existing archived stops without `archivedAt` are left untouched until re-archived.
- Privacy copy in consent, options, settings and summary: "All route data stays on this device", followed by "Label images, failed share text and reverse lookups may use network services when enabled." If AI/lucif is used, label images and share text may be sent.
- Custom app icon, iOS-specific route-line loading animation, full light/dark mode, Dynamic Type, VoiceOver and 48 pt targets.
- **Share Extension** (`Share to RoutePilot`): accepts shared text and web URLs. A pure Swift `MapsLinkParser` (shared with the host app) reads `maps.google.com/maps/dir/...` with `destination` or `q=`, `maps.app.goo.gl` short links, plain `lat,lng` and `geo:` URIs. It rejects a tracking number alone and arbitrary prose with plain-English reasons. Short links are resolved with a 5-second timeout; if resolution fails the original URL is handed back for an online retry. Parse failures still hand off the raw text plus the reason. Raw text is capped at 1,000 characters. The extension never calls lucif.
- **Draft handoff** uses the custom URL scheme `routepilot` (`routepilot://draft?...`, percent-encoded via `URLComponents`). No App Groups or keychain access groups are used, so a free Apple ID / AltStore signature is sufficient. The host app decodes the draft, reverse-geocodes coordinates-only drafts with `CLGeocoder`, retries unresolved short links when online, optionally reads failure text with lucif only when the existing consent flag and API key are present, and opens the existing Add Stop form pre-filled with a `share`/`geo` source badge, editable label/address/recipient/phone/tracking ID/raw text and the failure reason.
- **Duplicate detection**: one exact, non-blank tracking-ID helper is used by manual Add, Scan confirm, CSV import and the share handoff. Manual, Scan and share show an alert with **Open existing**, **Add anyway** (inserts a second stop with the same tracking ID) and **Skip**. CSV import skips duplicate rows and reports how many were skipped. Blank tracking IDs never warn.

### Share inputs that work

- `https://www.google.com/maps/dir/?api=1&destination=3.51,101.77`
- `https://www.google.com/maps/dir/?api=1&destination=No%2012%20Jalan%20Kota`
- `https://maps.google.com/maps?q=No%208%20Jalan%20Kota`
- `https://maps.app.goo.gl/AbCdEf` (resolved by the extension, or by the host app when back online)
- `3.5012, 101.7623`
- `geo:3.5012,101.7623?q=12%20Jalan%20Kota` and `geo:0,0?q=No%204%20Jalan%20Taman`

v1.0.3 adds an optional TomTom key (Route options → Maps settings) for better Malaysia address geocoding and road routing, with Apple/Nominatim/OSRM as fallbacks. A benchmark set of 20 public Taiping addresses with known coordinates is in `benchmark/taiping-addresses.csv`; run `TOMTOM_API_KEY=... python ios/benchmark/test_tomtom.py` to measure match accuracy. v1.0.4 corrects the TomTom Matrix request to the verified POST form. v1.0.5 bundles a 5,944-entry offline OSM address index for Taiping/Kamunting/Simpang, tries it before any online geocoder, permanently caches successful lookups, checks for index updates weekly (manual button in Maps settings), and carries ODbL attribution. v1.0.2 added Apple-first geocoding with an optional 50 km area restriction (off by default so public test labels from other cities still work), silent launch-time optimization, a straight-line map fallback when OSRM is down, correct solver ordering when some stops are unresolved, and permission requests held on the loading screen. v1.0.7 adds an optional per-route **Lock route order** switch in Route options. While locked, geocoding still runs but no re-ordering happens, new stops append, pin/reorder are disabled, "Optimize now" asks before unlocking, and the Maps batch sheet confirms batches follow the saved order. CSV export is intentionally out of scope for v1.0. v1.1.0 bundles the shared enriched 8,754-entry offline index (OSM, Overture Places, MCMC/GeoNames), the same index shipped in Android v2.0.0; the v1.0.7 Lock route order switch remains available. v1.2.0 (build 10) adds stop source/tracking/raw-text fields, the 7-day PII purge and matching privacy copy; no network or geocoding behaviour changed. v2.1.0 (build 11) reaches Android 2.1.0 parity: the Share Extension, `routepilot://draft` handoff, short-link resolution with offline retry, reverse-geocoded coordinates-only drafts, exact duplicate tracking-ID detection with the three-choice alert and duplicate-skipping CSV import. Unit tests cover the parser, the handoff URL, the duplicate helper and retention; a simulator UI test for prefill and the duplicate alert is available locally but excluded from CI.

## Distribution

Free AltStore sideloading from a GitHub release is the final channel. TestFlight and the App Store require the paid Apple Developer Program, which this project deliberately avoids.
