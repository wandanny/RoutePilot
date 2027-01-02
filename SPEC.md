# RoutePilot — Specification

Status: v1 approved and shipped as a debug APK; v2 approved by owner (label scanning + UI redesign).
Source of decisions: `grill-me` / `grilling` interviews.

## Problem Statement

As a courier working from an Android phone, I receive parcels with printed labels and a list of stops. Typing hundreds of addresses by hand is slow and error-prone. My current app works offline, but its UI is plain and finding the next stop in a long list is awkward. When a customer is unavailable I need to record why, and when a parcel cannot be delivered I need to know whether I already scanned it.

## Solution

A single-player, offline-first Android app that imports a daily stop list from CSV **or by photographing individual parcel labels**, works out a sensible order, hands stops off to the driver's preferred navigation app, and keeps a reliable local record of deliveries and failures. v2 adds rapid on-device label scanning with an editable confirmation step and a redesigned route screen based on the owner's visual reference.

## User Stories

### v1 — route helper (shipped)

1. As a courier, I want to import a CSV list of stops so that I do not have to retype addresses each morning.
2. As a courier, I want the importer to accept comma- or semicolon-separated files so that regional spreadsheet exports work.
3. As a courier, I want malformed rows reported so that I can fix my file before starting.
4. As a courier, I want to add a stop manually so that I can handle same-day additions.
5. As a courier, I want each stop to carry address, label, recipient, phone, notes, priority, time window and optional coordinates so that all information is in one place.
6. As a courier, I want to use supplied latitude/longitude when present and fall back to address strings otherwise so that partial data is usable.
7. As a courier, I want stops ordered by a nearest-neighbour calculation from my current location so that I spend less time driving.
8. As a courier, I want priority and time windows to influence ordering so that urgent deliveries are handled early.
9. As a courier, I want the order recomputed after each completed stop so that it reflects where I actually am.
10. As a courier, I want to pin a stop as next and drag stops to reorder so that I can override the computed order.
11. As a courier, I want to hand a stop off to Google Maps, Waze or another installed map app through a chooser so that I can use the app I already have.
12. As a courier, I want to mark a stop done with one tap and undo mis-taps so that progress tracking is fast.
13. As a courier, I want to mark a stop failed with a reason, note and retry time so that undeliverable parcels are recorded accurately.
14. As a courier, I want failed stops in an Exceptions list that stays in route history so that they are not lost.
15. As a courier, I want a notification before a delivery window starts so that I do not miss it.
16. As a courier, I want one active route with an archive so that yesterday's work is available but out of the way.
17. As a courier, I want JSON backup/restore and CSV export so that device loss does not destroy my records.
18. As a courier, I want location and notification permissions explained before they are requested so that I understand why they are needed.

### v2 — label scanning and UI redesign (approved, in progress)

19. As a courier, I want to photograph a parcel label and have the address extracted on-device so that I do not type hundreds of addresses.
20. As a courier, I want a torch toggle and a guide frame so that wrinkled, low-contrast labels like my SPX sample are readable.
21. As a courier, I want SPX/Shopee labels parsed using the "Recipient Details / Penerima" section so that the sender's address is never mistaken for the delivery address.
22. As a courier, I want other label formats to fall back to generic OCR so that a different carrier does not block me.
23. As a courier, I want the tracking-ID barcode read as a duplicate key so that the same parcel is not added twice.
24. As a courier, I want a duplicate warning offering Skip or Add anyway so that I decide what happens.
25. As a courier, I want to confirm and edit recipient, address and postcode before saving so that OCR mistakes are caught.
26. As a courier, I want uncertain fields highlighted and the raw OCR text available when parsing fails so that I can still enter the stop.
27. As a courier, I want the camera to restart immediately after saving so that I can work through a pile of labels quickly.
28. As a courier, I want a session counter so that I know how many labels I have added.
29. As a courier, I want the label photo discarded after extraction so that no unnecessary personal data is stored.
30. As a courier, I want the app restyled with light-grey surfaces, rounded cards, pill chips, an orange accent and a dark bottom sheet so that it matches the visual direction I supplied.
31. As a courier, I want a hero panel showing route progress and the next stop, with the ordered stop list in a draggable bottom sheet, so that the important information is visible at a glance.
32. As a courier, I want light and dark themes driven by Material 3 colour tokens so that the app works in different lighting.

### v3 — opt-in cloud improvement (approved, in progress)

33. As a courier, I want an "Improve with AI" button on the confirm screen so that I can rescue a badly read label without typing the address.
34. As a courier, I want to enter my own lucif.ai API key once in an AI settings dialog so that no secret is shipped inside the app.
35. As a courier, I want the app to store that key encrypted on my phone so that it is not readable from the APK or app data.
36. As a courier, I want a one-time warning before the first cloud call so that I know the label image and address leave my device.
37. As a courier, I want only a cropped, downscaled version of the label sent so that the call is faster and cheaper.
38. As a courier, I want the cloud result to replace the extracted fields so that I can correct them afterwards in the same confirm screen.
39. As a courier, I want the on-device result kept if the cloud call fails or I have no signal so that I never lose the stop.
40. As a courier, I want a session counter for cloud improvements so that I can see how many calls I have made.

### v4 — AI-first scanning and optimized multi-stop route (approved, in progress)

41. As a courier, I want cloud AI to scan every label by default so that poor on-device OCR does not slow me down.
42. As a courier, I want on-device OCR used only when the cloud call fails or I have no signal so that scanning still works offline.
43. As a courier, I want a short note when AI was unavailable so that I know which method was used.
44. As a courier, I want addresses geocoded when a stop is added so that the route can be optimised before I leave.
45. As a courier, I want the route optimised on real road distances using OSRM so that I waste less time, fuel and energy.
46. As a courier, I want the route to end at the stop farthest from my start so that I do not zig-zag back.
47. As a courier, I want remaining stops re-optimised after each completed delivery so that the plan stays efficient.
48. As a courier, I want unresolved addresses appended at the end with a warning count so that they are never silently dropped.
49. As a courier, I want one prominent "Open optimized route" button on the hero panel so that the handoff is obvious.
50. As a courier, I want a confirmation sheet showing estimated distance, time and chunk count before Maps opens so that I know what to expect.
51. As a courier, I want Google Maps opened directly in driving navigation mode so that I do not have to copy links.
52. As a courier, I want routes longer than nine stops split into consecutive Maps routes so that Maps accepts all waypoints.
53. As a courier, I want the privacy dialog to name lucif.ai, Nominatim and OSRM so that I know who receives my data.

### v5 — external handoff and retention (approved, Android 2.1.0 / iOS 1.2.0)

54. As a courier, I want to share a Google Maps link or `geo:` destination into the app so that a stop found elsewhere lands in my route without retyping.
55. As a courier, I want `maps.app.goo.gl` short links resolved so that a normal Maps share works.
56. As a courier, I want coordinates-only shares reverse-geocoded into a label that I can edit, so that I still know where the stop is offline.
57. As a courier, I want unparseable share text shown with the reason and an editable form so that I can salvage odd formats myself.
58. As a courier, I want an optional lucif fallback, behind my existing consent, that reads share text and may use current GPS but never returns coordinates, so that difficult shares are rescued without breaking the no-AI-coordinates rule.
59. As a courier, I want every stop to carry its source and raw share text so that I can tell where it came from.
60. As a courier, I want duplicate detection by exact tracking ID on every add path, including manual add, CSV import and the cloud path, so that the same parcel is never silently added twice.
61. As a courier, I want an incoming share on a locked route appended to the end with no re-planning, and told that this happened, so that the lock stays meaningful.
62. As a courier, I want customer PII cleared from archived stops after 7 days while address and coordinates are kept, so that a lost phone does not expose a month of customer data but old locations remain reusable.
63. As a courier, I want existing archives left untouched until re-archived, so that upgrading does not surprise me by deleting old data.
64. As a courier, I want the archive list to show a "Cleared" badge and a visible on-device privacy statement, so that the retention rule is understandable.

### v6 — iOS parity and version alignment (approved, iOS 2.1.0 / build 11)

65. As a courier, I want to share a Maps link or `geo:` destination into the iPhone app so that both platforms accept the same input.
66. As a courier, I want the shared stop confirmed in the same Add sheet with editable source, tracking ID and raw text, so that the two apps behave the same.
67. As a courier, I want duplicate tracking IDs detected on Add, Scan, CSV import and shared stops, with Open existing / Add anyway / Skip, so that the iPhone app no longer silently adds the same parcel twice.
68. As a courier, I want both apps to report version 2.1.0 so that the release set is unambiguous.

### v7 — reading-order setting and photo-library fix (approved, 2.2.0 both)

69. As a courier, I want to choose whether label reading starts on-device or with AI, so that I can trade speed and privacy against accuracy on a bad label.
70. As a courier, I want each platform to ship with the default that suits its recogniser — on-device on iOS, AI on Android — while both offer the same two choices.
71. As a courier, I want the other reader tried automatically only when the first fails or finds nothing, never just because it reported warnings.
72. As a courier, I want an explicit "Improve with AI" action so a weak result can be rescued without a surprise network call.
73. As a courier, I want "Choose from photo library" to open the library on the first tap after using the camera.

### v8 — evidence-backed defaults, address cleanup and batch import (approved, 2.2.1 both)

74. As a courier, I want AI first to be the default on both platforms, because a 20-label test showed it reads names and postcodes better than either on-device engine.
75. As a courier, I want saved addresses stripped of AWB codes, label section headers and postcodes that do not match the recipient block, so a wrong city code cannot send my route across Malaysia.
76. As a courier, I want to select many label photos at once and have every one read by AI, confirming each result in turn, so a morning batch takes one selection instead of twenty.
77. As a courier, I want failed images skipped with a final count, so one bad photo does not block the rest.

### v9 — user-initiated list screenshot import (approved, 2.3.0 both)

78. As a courier, I want to select screenshots of my To-do list myself and have RoutePilot extract the stops via AI, so I can optimise the whole day's list in one go.
79. As a courier, I want to edit or untick any extracted row in a bulk review list before adding, so a bad read never silently enters the route.
80. As a courier, I want to scan an SPX QR/barcode and have it match an existing stop by AWB, offering Open existing / Mark Done / Skip.

## Implementation Decisions

- **Stack**: Kotlin, Jetpack Compose (Material 3), Room, Koin, Navigation-free screen state, kotlinx.serialization, WorkManager. Single `app` module.
- **Offline-first**: all stop data stays local. No account, no backend, no remote storage.
- **Label recognition**: CameraX photo capture plus ML Kit Text Recognition with **bundled** on-device models — no network, no API key. The barcode/QR is read by ML Kit Barcode Scanning for the tracking ID only; it never supplies an address.
- **Label parsing**: pure-Kotlin parser. SPX labels are anchored on "Recipient Details / Penerima"; the sender section is ignored. 5-digit Malaysian postcodes are parsed. Phone is captured when present but is commonly absent on SPX labels. Generic fallback extracts the best-looking address block when the SPX anchor is missing.
- **Tracking ID**: stored on the stop as a dedicated field, used only for duplicate detection and backup.
- **Capture flow**: scan → confirm (editable, with raw OCR fallback) → save → camera restarts; photo is held in memory only and discarded.
- **Confidence**: fields are flagged when the parser could not find a postcode/name pattern or when text is unusually short; the driver must explicitly save.
- **Coordinates**: labels have no coordinates. Scanned stops are stored address-only and therefore sort after stops with coordinates in the current route engine. Navigation handoff still works from the address string.
- **Map**: embedded maps, MapLibre and geocoding are explicitly **out of scope** after evaluation. Keep the existing navigation-app chooser.
- **UI**: the owner's screenshot is a **visual style reference only**. Route screen is restructured to a hero panel (route progress + next stop) with pill chips (route name, progress) and a draggable dark bottom sheet containing the ordered stop list and its existing actions. Material 3 colour tokens with light/dark themes.
- **Operating area**: Taiping / Simpang / Kamunting, Perak, Malaysia. Sample data should use Malaysian addresses.
- **Optional cloud upgrade**: a driver-initiated "Improve with AI" action calls `POST https://lucif.ai/v1/chat/completions` with alias `lucif` and asks for strict JSON containing recipient name, address and postcode. The captured bitmap stays in memory only until the confirm screen closes; it is cropped to the recognised text bounds (fallback: guide frame), downscaled and compressed before upload. No photo is written to disk and no upload happens without the button press.
- **Key and consent**: the API key is entered in an AI settings dialog on the confirm screen and stored in EncryptedSharedPreferences. A one-time consent dialog explains that the image and address leave the device. The key is never compiled into the APK.
- **Cloud result handling**: replace all extracted fields, then let the driver edit and save as usual. Invalid JSON, a failed request or no connectivity keeps the on-device result and shows a short message. A session counter tracks cloud improvements; there is no hard cap.
- **AI-first scanning (v4)**: the cloud VLM runs on capture; on-device OCR is invoked only as a fallback. Consent copy is reworded because cloud is now the default. No cap on calls.
- **Route optimisation (v4)**: addresses are geocoded via Nominatim on import/scan and cached in the Stop's coordinate fields. OSRM's table service supplies road distances; a local open-path TSP solver orders stops, starting at current GPS (fallback: first stop) and ending at the stop farthest from the start. Remaining stops are re-optimised after each completion using cached road data. Failed geocodes are appended last with a visible warning count.
- **Maps handoff (v4)**: Google Maps URLs are opened directly with `travelmode=driving` and `dir_action=navigate`. Google Maps URLs do not optimise waypoints, so ordering happens in the app before handoff. Routes are split into chunks of at most nine stops. A confirmation sheet shows total distance, time and chunk count. Offline or failed optimisation falls back to the existing straight-line order.
- **Privacy (v4)**: the one-time consent dialog lists lucif.ai (label AI), Nominatim (geocoding) and OSRM (route optimisation).
- **UI redesign (v4)**: full redesign governed by `DESIGN.md` — professional_minimal mood, light warm base, coral accent, Outfit/Satoshi bundled fonts, single-column compact layout, bottom navigation, and designed empty/loading/error/offline states. The redesign-skill audit drives fixes; no framework change.
- **External handoff (v5)**: a dedicated non-launcher exported Activity receives `ACTION_SEND` `text/plain` and `geo:` intents. A pure-Kotlin `domain/MapsLinkParser` accepts `maps.google.com/dir`, `?q=`, `maps.app.goo.gl`, plain `lat,lng` and `geo:`; AWB-only text and arbitrary prose are rejected. Short links are resolved with the existing OkHttp dependency; coordinates-only shares are reverse-geocoded through Nominatim and cached by coordinate. Every input requires a confirm sheet. The lucif fallback is last-resort only, consent-gated, receives raw text plus current GPS, and returns address text only — AI coordinates remain forbidden.
- **Provenance (v5)**: stops carry `source` (share/geo/scan/csv/manual/lucif) and `rawText`. Both are editable in the Android confirm sheet and the iOS Add/Scan forms. CSV export includes source and tracking ID but not raw text. Backups carry the new fields; old backups restore with defaults.
- **Retention (v5)**: stop-level `archivedAt` is stamped when its route is archived. A fixed 7-day purge, running on app start and daily via WorkManager (iOS: existing `.task` hook), clears recipient, label, phone, notes, failure note, retry time, window times and raw text from archived stops. Address, coordinates, tracking ID, status, order index and failure reason survive. Stops without a timestamp — all pre-existing archives — are untouched until re-archived. Backups are otherwise unchanged, so restoring an old file can reintroduce expired PII; this is accepted. Android DB moves 4 → 5 with an additive migration.
- **iOS parity (v6)**: a native Share Extension accepts text and URLs, parses the same Maps shapes in pure Swift shared by both targets, resolves short links with URLSession, and hands a draft to the host app via `routepilot://draft` — no App Group entitlement, so free-certificate AltStore signing stays viable. The host app reverse-geocodes coordinates via CLGeocoder and prefills the existing Add sheet; lucif remains host-side behind the existing consent. Duplicate detection is one exact, non-blank tracking-ID helper used by Add, Scan, CSV and Share; CSV skips duplicate rows and reports the count. The share extension version matches the host at 2.1.0 / build 11.
- **Reading order (v7)**: AI settings on both platforms carry `on_device` / `ai`, stored in EncryptedSharedPreferences (Android) and UserDefaults (iOS). Defaults are platform-specific: AI on Android (ML Kit is weaker on creased labels), on-device on iOS. The other reader is tried only on failure or when both name and address are blank; warnings never trigger an automatic cloud call. The source badge reflects the reader that actually ran. iOS adds an explicit Improve with AI button; Android keeps its existing one. The photo-library sheet resets on dismiss and rebuilds its picker per source, so the first library tap opens the library. Simulator UI tests remain local-only; CI stays on the unit-test target.
- **Borrowed planning improvements (v10)**: draggable map pins move coordinates only and keep the printed address text; multi-screenshot/batch import shows a progress counter; the local solver adds arrival-time window penalties and priority bonuses on top of the road matrix; and the Maps batch sheet shows numbered stops with ↑/↓ that persist to the saved route order (allowed even when locked), an optional manual origin, and appends `34000` to coordinate-less stop addresses so Google Maps does not place them in another state. All offline; no backend, account or subscription.
- **Cluster outlier guard (v9)**: after geocoding, when at least 3 pending stops have coordinates, a pure median-based guard clears any point more than 50 km from the route cluster and counts it as unresolved. This catches simplified list addresses without a postcode (e.g. "273, Lorong 18" resolving to Jenjarom) that would otherwise add a 185 km detour.
- **Duplicate scope (v9)**: exact tracking-ID dedupe searches only the active route, so resetting starts a fresh day and archived parcels cannot block re-importing the same list.
- **Postcode guard (v9)**: a 20-label real To-do import showed online geocoders placing Taiping addresses ~185 km away in Seberang Perai because the 50 km area toggle is off by default. Both platforms now compute a centroid per 5-digit postcode from the bundled local index and reject any cached or online geocode more than 15 km from that centroid when the address contains a known postcode. Addresses without a known postcode are unaffected.
- **QR match (v9)**: ML Kit barcode/QR payloads are searched for an AWB pattern (`SPXMY`/`MY` followed by 8+ alphanumerics) so QR URLs resolve to the tracking ID. A global `findByTrackingId` match opens a four-action dialog: Open existing, Mark Done, Add anyway, Skip. Android only.
- **Screenshot import (v9)**: a separate button in the Scan tab lets the user select multiple screenshots of a courier delivery list. Key and consent are checked once; each image is sent to lucif with a prompt requiring a JSON array of `{name, address, postcode, trackingId}`, parsed by a pure `ScreenshotListParser` on both platforms. Only rows carrying a valid AWB are kept, which removes map-screen junk; rows appear in a bulk review list with edit fields and include/exclude toggles; on Add, addresses pass through `AddressCleaner`, duplicates are caught by exact tracking ID, and source is `lucif`. This is strictly user-initiated — no accessibility service or background screen reading.
- **Courier workflow additions (v11 / 2.5.0)**: inspired by RouteKing but fully local and offline-first — a `ZoneAssigner` groups pending stops by taman/kampung into editable zone letters (A–Z) shown as a badge on the stop card and in the detail sheet; barcode scan (including a continuous bag-sort camera mode) shows a big **STOP #N** plus zone letter and vibrates/haptics when a scanned AWB matches an active route stop; a customer's shared `geo:` or Maps pin within 400 m of a pending stop offers to update that stop's coordinates instead of creating a duplicate; per-stop manual COD (RM) plus a configurable per-parcel commission rate feed an earnings summary (today's delivered count, commission, COD and month-to-date totals); an optional local proof-of-delivery photo (camera or gallery, compressed JPEG under app files, deleted on the 7-day purge) can be attached on the stop detail sheet. No backend, accounts, subscriptions, bulk WhatsApp automation or spam.
- **Evidence-backed defaults (v8)**: a 20-label test gave lucif 12/20 exact names, 20/20 postcodes and 0.950 address recall, against iOS Vision 9/20, 14/20, 0.945 and Android ML Kit 10/20, 12/20, 0.931 on detected addresses with six hard failures. AI first is therefore the default on both platforms, with on-device still selectable. An `AddressCleaner` strips AWB codes, Buyer/Seller/Order/Recipient section headers, `penerima`/`pengirim`, `M - M`/`COD`/`NSS`, labelled postcodes and any 5-digit number not matching the recipient postcode (lot/plot/no contexts are preserved). It runs on new stops only; raw text is kept. Batch import uses native multi-select on both platforms, always calls lucif after one consent/key check, confirms each result in order, skips failures and reports the count; no hard size limit.

## Version History

| Version | Platform | Change |
|---|---|---|
| 2.5.0 / 9 | Android | Zone letters & bag-sort barcode mode, big STOP #N + vibrate, shared-pin match, COD & earnings dashboard, optional local POD photo |
| 2.5.0 / 17 | iOS | Zone letters & bag-sort barcode mode, big STOP #N + haptics, shared-pin match, COD & earnings dashboard, optional local POD photo |
| 2.4.0 / 8 | Android | Draggable pins, import progress, window-aware solver, adjustable batch handoff, origin override |
| 2.4.0 / 16 | iOS | Draggable pins, import progress, window-aware solver, adjustable batch handoff, origin override |
| 2.3.1 / 7 | Android | Postcode-aware geocoding guard, scanner navigation-bar padding |
| 2.3.1 / 15 | iOS | Postcode-aware geocoding guard |
| 2.3.0 / 6 | Android | User-initiated multi-screenshot list import with bulk review |
| 2.3.0 / 14 | iOS | User-initiated multi-screenshot list import with bulk review |
| 2.2.1 / 5 | Android | AI default retained, address cleanup, multi-photo AI batch import |
| 2.2.1 / 13 | iOS | AI default, address cleanup, multi-photo AI batch import |
| 2.2.0 / 4 | Android | Reading-order setting (AI default), Improve with AI retained, pure helper tests |
| 2.2.0 / 12 | iOS | Reading-order setting (on-device default), Improve button, photo-library picker fix, version alignment |
| 2.1.0 / 11 | iOS | Share Extension, Maps-link parsing, exact-tracking-ID dedupe on all paths, version alignment with Android |
| 2.1.0 / 3 | Android | Share/geo: receivers, Maps-link parsing, provenance fields, exact-tracking-ID dedupe on all paths, 7-day PII purge, privacy copy |
| 1.2.0 / 10 | iOS | Field parity, 7-day PII purge with Cleared badge, matching privacy copy |
| 2.0.0 / 2 | Android | Parity with iOS 1.1.0: enriched index, lock, four destinations |
| 1.1.0 / 9 | iOS | Enriched index, lock, batches, reset fixes |

## Testing Decisions

A good test asserts externally observable behaviour through a public entry point, never internal helpers. The label parser is the main pure-Kotlin seam, tested with OCR text transcribed from the real SPX sample (recipient section, sender section, wrapped address lines, postcode) plus a generic label and an unreadable case. Route-engine and CSV-parser tests remain. Repository tests use an in-memory Room database. UI tests cover the confirm screen's required edits and duplicate warning. Camera hardware stays out of JVM tests.

## Out of Scope

- Barcode/QR as an address source (it only resolves an existing AWB to STOP #N / zone), backend/accounts/multi-driver dispatch.
- Mandatory proof-of-delivery: v2.5.0 adds an **optional** local POD photo per stop (camera or gallery), never a required signature or SPX-side submission.
- Embedded maps, MapLibre, Google Maps SDK, geocoding, turn-by-turn navigation, traffic and road-network routing.
- Real `.xlsx` import, cloud extraction with no network or no key (OCR fallback covers it), Wear OS, tablets, Play Store publishing and release signing.
- Storing label photos on disk, logging API keys or images, and sending data to any service other than the driver-configured lucif.ai endpoint.
- Reading sender addresses for returns; only the recipient address becomes a stop.
