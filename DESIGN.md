# RoutePilot Design System

## Visual Theme & Atmosphere
- Mood: `professional_minimal`
- Feel: clean, confident, restrained. A working tool for a courier, not a marketing page.
- Direction: warm light surfaces, charcoal text, one considered orange accent, generous tap targets, no decorative noise.
- Excluded: gradients, stock photos, AI-cliché copy.

## Color Palette & Roles
- Background: `#F7F5F1` (warm off-white)
- Surface: `#FFFFFF`
- Surface muted: `#EDE9E2`
- Dark surface (route sheet / chips): `#262625`
- Text primary: `#1F1D1A`
- Text secondary: `#6B6560`
- Accent fill: `#F97316` (coral)
- Accent text / pressed: `#C2410C` (darker coral for WCAG AA on light surfaces)
- On accent: `#FFFFFF`
- Error: `#B3261E`
- Success: `#2E7D32`
- Divider: `#1F1D1A` at 12% opacity

Only one accent hue is used. The darker coral is for text and small icons where contrast matters; the brighter coral is for fills and decorative marks.

## Typography Rules
- Display: Outfit, 600, 32sp / 36sp line height, -0.02em tracking
- Headline: Outfit, 600, 24sp / 28sp
- Title: Outfit, 500, 18sp / 24sp
- Body: Satoshi, 400, 14sp / 20sp
- Label: Satoshi, 500, 12sp / 16sp, +0.02em tracking
- Mono (numbers, postcodes, ETAs): JetBrains Mono, 500, 14sp, tabular figures
- Both Outfit and Satoshi are bundled as app assets; no runtime font download.

## Component Stylings
- Buttons: 48dp minimum height, 16dp radius, filled accent or tonal outline; pressed state reduces opacity to 0.88 and scales 0.98.
- Cards: surface colour, 16dp radius, no border; elevation only when it communicates hierarchy.
- Inputs: 12dp radius, surface-muted fill, 1dp divider stroke, 48dp height.
- Bottom navigation: 72dp height, four destinations — Route, Scan, Map, Archive; active item uses accent text and a short indicator. Failed is a filter chip on Route, not a destination.
- Chips: pill shape, surface-muted fill, 12sp label.
- Progress: linear indicator in accent fill with Track colour surface-muted.
- Snackbars: dark surface with light text, no exclamation marks in copy.

## Layout Principles
- Layout model: `single_column`
- Content padding: 16dp horizontal, 20dp between major blocks
- Section spacing: 24dp
- No max-width constraint needed on phone; content is edge-to-edge with safe-area insets.
- Bottom sheet for the ordered stop list; hero panel above it for progress and next stop.
- Large tap targets: 48dp minimum, 8dp minimum spacing between adjacent controls.

## Depth & Elevation
- Shadows: none decorative; at most 2dp elevation on the bottom sheet.
- Borders: 1dp divider on inputs only.
- No gradients. No coloured shadows. Lighting direction irrelevant without shadows.

## Do's and Don'ts
- DO use the declared tokens exclusively.
- DO keep one accent hue and one accent family.
- DO write short, direct copy ("Connection failed. Tap to retry.").
- DO show empty, loading, error and offline states with actions.
- DON'T invent colours outside the palette.
- DON'T use gradients, stock photos, exclamation marks or AI clichés.
- DON'T use more than two typefaces (Outfit and Satoshi; JetBrains Mono is a utility face for numbers).

## Responsive Behavior
- Phone portrait first. Landscape keeps the hero compact and moves the stop list to a full sheet.
- Tablets are out of scope for v1 but would use a two-pane layout later.
- Text scales with system font size; use `sp` everywhere.

## Non-happy states
- Empty: "No stops yet. Import a CSV or scan a label to get started." with both actions.
- Loading: logo pulse plus wordmark and tagline.
- Error: "Couldn't read the label. Try again or enter the address manually."
- Offline: "You're offline. Stops are saved on this device; route optimisation will run when you reconnect."

## Information architecture (v2.0 parity decisions)

- Four destinations: Route, Scan, Map, Archive. Route's filter chips are All / Pending / Done / **Failed**; the Failed chip uses a small symbol plus the word, never colour alone.
- Route options hold the per-route **Lock route order** switch; a **Locked** pill sits beside the Route title. While locked, reorder/pin and re-plan are guarded with "Unlock to change order", and new stops append.
- Google Maps handoff opens a batch sheet: chunks of nine in saved order, opened one at a time with a visible tally.
- Stop cards carry a static mini-map preview (one pin, no route line, 88dp tall, 12dp radius); unresolved addresses show a neutral "Location not found" placeholder instead of an estimated pin.
- The opening route-line drawing also acts as the app-switcher cover: branded charcoal panel with the logo, "RoutePilot" wordmark and "Your route, sorted.", shown while loading and when the app goes to the background.
- Accessibility: 48dp targets, system font scaling without clipping, screen-reader labels on every control, status by word and symbol, and Reduce Motion replaces the route-line draw with a cross-fade.

## External input and retention (v2.1)

- The share/`geo:` confirm sheet is a Material 3 bottom sheet, never a full screen. It shows a source badge (share / geo / scan / csv / manual / lucif), editable Label, Address, Recipient, Phone, Tracking ID and Raw text, and a short locked-route note when applicable.
- Parse failures explain why in plain text above the editable fields; they never silently discard what was shared.
- Duplicate matches offer Open existing / Add anyway / Skip. The destructive or irreversible choice is never the default.
- Archive entries whose PII has been purged carry a small "Cleared" label; the address and map pin remain visible, so the list still looks like a route history rather than an emptied one.
- The privacy statement sits under the counts in Route options, in the same small secondary text as the existing "stored on this device" copy.
- The iPhone share extension uses the system share sheet only; it hands a draft to the same Add sheet, so there is no second visual language to maintain. Duplicate warnings use the native alert with Open existing / Add anyway / Skip.
- The Reading order control is a two-option segmented row in the Android AI settings dialog and a Picker in the iOS AI settings form. Neither platform changes the scan confirm sheet layout except for an explicit "Improve with AI" secondary button above Save.
- Multi-photo import reuses that same confirm sheet once per selected image. No separate review screen is introduced, and a failed image is skipped without a modal error — the final count is shown as a short message.
- Screenshot list import uses a dedicated bulk review sheet: one editable card per row with an include checkbox and a single "Add N stops" action. It sits beside the batch gallery button in the Scan tab and makes no attempt to read another app's screen automatically.

## Agent Prompt Guide
- Use Material 3 components with the tokens above.
- Accent fill appears at most three times per screen.
- All interactive elements need a visible focus/pressed state.
- Do NOT add decorative shadows, gradients or images.
