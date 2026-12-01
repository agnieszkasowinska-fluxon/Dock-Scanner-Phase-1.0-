# Dock Scanner: functional spec (overview)

This spec describes what the app **does**: behavior, rules, states and data. It does not describe visual styling. Color is mentioned only where it carries meaning.

## Scope

The current focus is the **core receiving loop**, which is the bulk of the app:

1. **Session setup**: enter vendor, PO and date, and open a batch (no invoice photo since 2026-10-30).
2. **Capture**: the 5 guided photos for each item.
3. **Tagging**: link each item to a QR tag, which saves it; then scan the next item or finish.

This is a **test prototype**: nothing is sent anywhere, there is no sign-in, and **New receiving** is the start screen ([Shared rules §2.1](04-shared-rules-and-data.md#21-prototype-build-decided)).

Everything else in the design (sign in, Dashboard, Intake Logs, Batch Detail, Item Detail, Profile, and the full status model) is kept in [context/](context/README.md). It is reference material for later; don't build it now. Where the core flows touch those screens, [Shared rules §2](04-shared-rules-and-data.md#2-scope-boundary) says how to handle the boundary.

## Source

| | |
|---|---|
| Design | Claude Design project `d46a7bed-f2b2-4d57-9204-aa43c69c4972`, file **`Dock Scanner.dc.html`** (Dock Scanner Mobile Prototype) |
| Local copy | [`cafeops-scanner/design/`](../../design/), exported as a zip (only the HTML and README are in git) |
| Context brief | `scanner.rtf`, the same text as [`design/README.md`](../../design/README.md) |
| Date read | 2026-10-22. The capture screen (chrome, photo strip, review sheet) was updated on 2026-10-28 from the Figma file "Mobile Scanner App - Design" (barcode capture frame `216:18029`, review frame `216:18524`). |
| Target platform | Android phones; Flutter with Material 3 Expressive |
| Audience | Developers implementing the Flutter app. Also usable by design and PM for review. |

### How to read the tags

- **[observed]**: visible in the design (copy, controls or prototype logic).
- **[inferred]**: an assumption that fills a gap. Confirm before building.
- **[decided]**: confirmed by the product owner. Overrides the prototype where they differ (see [Decisions](#decisions)).
- **[decided, delegated]**: the product owner asked the spec author to decide. Treat it as decided, but it's the easiest kind to revisit.
- **R-x.n** is a rule and **Q-x.n** an open question. The prefix shows the file:

  | Prefix | File |
  |---|---|
  | **S** | session setup |
  | **C** | capture |
  | **T** | tagging |
  | **X** | shared rules |
  | numeric (e.g. `Q-10.3`) | a [context/](context/README.md) file |

- Bold names (for example **Batch Detail**) are screen names from the design.

## Files

| File | Covers |
|---|---|
| [01-session-setup.md](01-session-setup.md) | Session Entry Modal ("New receiving"), invoice camera, date picker, vendor / PO / date rules |
| [02-item-capture.md](02-item-capture.md) | Guided Camera Scanner (5 steps), manual barcode, catalog, duplicate match, resume after relaunch; fix mode (deferred) |
| [03-qr-tagging.md](03-qr-tagging.md) | Tag Assignment, manual tag, tag conflict, cancel item, Tag Assigned; reassign mode (deferred) |
| [04-shared-rules-and-data.md](04-shared-rules-and-data.md) | Scope boundary, storage and upload, active batch, navigation, feedback, data model |
| [context/](context/README.md) | The rest of the app, for later |

## Decisions

Answers from the product owner. Each one is applied in the files listed.

| Date | Question | Decision | Applied in |
|---|---|---|---|
| 2026-10-22 | Q-T.1, Q-10.7 | Items upload one by one as soon as they're tagged while online. | [03](03-qr-tagging.md), [04](04-shared-rules-and-data.md), [context/sync](context/sync-and-status-model.md) |
| 2026-10-22 | Q-10.1 | Sync starts automatically when the phone gets its connection back. | [04](04-shared-rules-and-data.md), [context/sync](context/sync-and-status-model.md) |
| 2026-10-22 | Q-10.2 | Review results, and how they reach the device, belong to another part of the system and are out of scope. | [context/sync](context/sync-and-status-model.md) |
| 2026-10-22 | Q-10.6, Q-08.4 | Review happens in a separate tool. After a photo is replaced, the item is In review. It becomes Approved only when an admin approves it. | [02](02-item-capture.md), [context/item](context/item-detail.md), [context/sync](context/sync-and-status-model.md) |
| 2026-10-22 | Q-S.1 | An invoice photo is required to start receiving. | [01](01-session-setup.md), [04](04-shared-rules-and-data.md) |
| 2026-10-22 | Q-C.1 | Closing the camera keeps the item's progress. On the next app launch the user goes back to the step they left, after being asked whether to continue the last session or start a new one. | [02](02-item-capture.md), [context/dashboard](context/dashboard-and-navigation.md) |
| 2026-10-22 | Q-T.5 | QR tags are unique across the whole system. | [03](03-qr-tagging.md), [04](04-shared-rules-and-data.md) |
| 2026-10-22 | — | Focus on session setup, capture and tagging. Everything else moved to [context/](context/README.md) for later. | all |
| 2026-10-23 | Q-X.1 | Prototype: the start screen is always New receiving, with the option to skip. | [01](01-session-setup.md), [04](04-shared-rules-and-data.md) |
| 2026-10-23 | Q-X.2, Q-X.4 | Prototype is a test: no data is sent anywhere. | [03](03-qr-tagging.md), [04](04-shared-rules-and-data.md) |
| 2026-10-23 | Q-X.3 | Sign-in is out of scope for now. | [04](04-shared-rules-and-data.md) |
| 2026-10-23 | Q-S.2, Q-S.7, Q-S.8 | For now the invoice is only photographed; vendor, PO and date are typed in. Invoice reading will happen in CafeOps. On-device auto-fill removed. | [01](01-session-setup.md) |
| 2026-10-23 | Q-S.4 | Vendor approval is out of scope for now. | [01](01-session-setup.md) |
| 2026-10-23 | Q-S.5, Q-S.6, Q-S.9 – Q-S.11 | Delivery date up to one month back; confirm before discarding photographed pages; glare detected from the image; no page limit; error "Add a photo of the invoice to continue". | [01](01-session-setup.md) |
| 2026-10-23 | Q-C.4, Q-C.6, Q-C.7 | The camera recognizes barcodes; products always exist in the CafeOps database; duplicate check covers all of CafeOps; catalog is defined in CafeOps and works offline. | [02](02-item-capture.md), [04](04-shared-rules-and-data.md) |
| 2026-10-23 | Q-C.2, Q-C.8, Q-C.9, Q-C.11 | Readiness only advises; no quality override; use step coaching text; grid remembered, flash not. | [02](02-item-capture.md) |
| 2026-10-23 | Q-C.3, Q-C.5 (part) | Manual barcode entry only when the camera can't read it; best-by is `MM/DD/YYYY` and must be a real date. | [02](02-item-capture.md) |
| 2026-10-23 | Q-C.10 | Ingredients and nutrition are photos only, processed in CafeOps after the session. | [02](02-item-capture.md) |
| 2026-10-23 | Q-C.12 – Q-C.16 | Fix mode may correct data; resume only after sign-in by the same user; "start new" discards the item and opens New receiving; in-app Continue resumes too. | [02](02-item-capture.md) |
| 2026-10-23 | Q-T.2 – Q-T.8 | Close (X) on Tag Assigned removed; reassign checks conflicts; tags are detached before use, so always free; 6-digit numbers for now; detected tags read automatically. | [03](03-qr-tagging.md) |
| 2026-10-23 | Q-S.3 | PO format to be defined later; no format check until then. | [01](01-session-setup.md) |
| 2026-10-23 | Q-S.12 (delegated) | Skip creates a new batch without invoice, vendor or PO (flagged `detailsSkipped`) and opens the camera. | [01](01-session-setup.md), [04](04-shared-rules-and-data.md) |
| 2026-10-23 | Q-S.13 (delegated) | Details subtitle: "Enter the details from the invoice". | [01](01-session-setup.md) |
| 2026-10-23 | Q-C.3 (delegated) | Manual barcode entry: offered from the step-1 review when no barcode is detected; validation loop of length, GS1 check digit, product lookup and confirmation; the label photo is kept. | [02](02-item-capture.md) |
| 2026-10-23 | Q-C.5 | Best-by is required. | [02](02-item-capture.md) |
| 2026-10-23 | Q-T.9 (delegated) | The tag-in-use sheet stays only as a safeguard asking for a different tag. It never moves a tag. | [03](03-qr-tagging.md) |
| 2026-10-23 | Q-X.5 (delegated) | Android back: close the top sheet first, otherwise act like the screen's close; ignored on Tag Assigned. | [01](01-session-setup.md), [02](02-item-capture.md), [03](03-qr-tagging.md), [04](04-shared-rules-and-data.md) |
| 2026-10-23 | Q-X.6 (delegated) | Fix mode and tag reassign are deferred until Item Detail is built. | [04](04-shared-rules-and-data.md) |
| 2026-10-28 | — | Capture screen reskinned to the new Figma design on all 5 steps: top bar with the step name and "Step N / 5", dimmed viewfinder, photo strip, flash pill, large-photo review sheet. Vendor and PO leave the camera screen; the grid toggle stays. | [02](02-item-capture.md), [01](01-session-setup.md) |
| 2026-10-28 | — | Step 1: a keyboard icon opens manual barcode entry from the live camera; a help (?) icon opens the ingredient catalog; **No barcode?** is removed. | [02](02-item-capture.md) |
| 2026-10-28 | — | Finished steps show their photo in the strip and open it on tap; they can be retaken, and the item returns to the step it was on with all other data kept. Later steps can't be opened. | [02](02-item-capture.md) |
| 2026-10-29 | Q-C.11 (grid part) | Grid toggle and demo-controls (flask) button removed from the capture screen; no grid overlay is drawn. | [02](02-item-capture.md) |
| 2026-10-30 | — | New **Review pictures** screen after step 5 (all photos, retake to step 1, Assign tag). Tag Assigned: the X button finishes scanning, the item card's pencil re-assigns the tag, "Scan next item" is now "Add next item", chip "saved locally" with no user name. New receiving and Tag Assignment restyled to the Figma design. | [02](02-item-capture.md), [03](03-qr-tagging.md), [01](01-session-setup.md) |
| 2026-10-30 | — | The review sheet no longer opens after every photo; it opens only when the photo isn't good or the data can't be read. Good photos move on and show "Image was captured". | [02](02-item-capture.md) |
| 2026-10-30 | — | A captured photo that is too dark opens the review sheet with an error and Retake, on all 5 steps (R-C.55). Overrides R-C.10 for the capture result only. | [02](02-item-capture.md) |
| 2026-10-30 | — | The step-1 failure sheet matches Figma: title "Scanning barcode failed", Sharpness and Brightness rows, a GTIN / UPC field in the sheet, Retake and Next step. The Enter manually button on that sheet is removed (keyboard icon stays). | [02](02-item-capture.md) |
| 2026-10-30 | — | In the prototype, the number printed on the sample photo (00078742351829) is accepted as the Provolone product, although its check digit is wrong. All other numbers keep the checks of R-C.36. | [02](02-item-capture.md) |
| 2026-10-30 | — | The "Retake needed" (blurry) and "Image is too dark" sheets match Figma: red badge, no close X, Sharpness and Brightness or Readability rows, the message "Couldn’t identify data in the picture.", a wide Retake pill and a disabled next-arrow. | [02](02-item-capture.md) |
| 2026-10-30 | — | Review sheets get a 50% dark scrim over the screen. The failure sheets use Figma's fixed layout (777 px, 8 px gaps, divider #444746, handle margin 8). The barcode field keeps its one help line while the number is incomplete. | [02](02-item-capture.md) |
| 2026-10-30 | Q-C.6 | Duplicate detection matches only items scanned on this device in the prototype, so the match sheet shows from the second item on. The sheet is renamed "There is a match" and restyled to Figma: Assign QR tag, a camera button for Keep scanning steps 3-5, a close X, GTIN and Lot rows, the three reusable photos. | [02](02-item-capture.md) |
| 2026-10-30 | — | Step 1 camera view matches Figma: bare cutout, brackets that follow the barcode found by shape, "Center the barcode in the frame" until it sits inside the cutout, then "Ready — tap to capture" (advice only). Strip tiles and Review pictures show the cutout as a crop; the saved photo stays whole (R-C.57, R-C.58). | [02](02-item-capture.md) |
| 2026-11-03 | — | Steps 2 to 5 camera views get the same bare cutout in a 70% black overlay as step 1 (Figma 306:10942, 216:18322, 306:11668, 306:11773); step 1 overlay goes from 75% to 70%. Thumbnails of steps 2 to 5 now crop to that central square (R-C.58). Framing hints and the step 2 top bar title follow the same frames. | [02](02-item-capture.md) |
| 2026-11-03 | — | Enter barcode manually sheet matches Figma 408:26762 (heading, outlined GTIN field, square close and wide Check pill, 50% scrim) and opens the numeric keypad by itself (R-C.59). | [02](02-item-capture.md) |
| 2026-11-03 | — | A typed barcode is accepted after the length and check-digit tests, even for an unknown product; the button reads **Next step** with an arrow. The label photo is still required and does not replace the typed number (R-C.60, R-C.43). The "Use this product" card is retired (R-C.38, R-C.39). | [02](02-item-capture.md) |
| 2026-11-03 | — | A landing page with **Start new receiving** is the first screen and where Finish scanning returns to (R-S.24). The resume prompt opens over it. No Figma frame: built from the app's style. | [01](01-session-setup.md) |
| 2026-11-03 | — | The step 2 review sheet and the finished step 2 sheet follow Figma 323:22868: "Image looks good", "Automatically filled data" with Lot number and Expiration date fields, replay and Next step actions (R-C.3, R-C.5). | [02](02-item-capture.md) |
| 2026-11-03 | — | Photo sheets follow one pattern: a status header with an icon first (green check only for "Image looks good!"; "Image looks blurry", "Image is too dark", "Scanning barcode failed" with the red badge), light before sharpness and quality before a failed scan, no quality check rows, a replay icon for Retake. Good-photo sheets for steps 1 and 3 to 5 match Figma 323:23015 and 323:22966 (R-C.61, R-C.62). | [02](02-item-capture.md) |
| 2026-11-03 | — | Every photo sheet gets a close X at the top right of its header; it works like Retake (R-C.63). | [02](02-item-capture.md) |
| 2026-11-03 | — | Review pictures: **Assign tag** is disabled until the last photo has been seen (R-C.64); the screen matches Figma 444:27746 and 446:28080 with the title "Review item" and data cards under photos 1 and 2 (R-C.65, read-only for now). | [02](02-item-capture.md) |
| 2026-11-03 | — | Bug fix: a barcode with no product in CafeOps no longer blocks step 1 with "No product with this barcode". A valid number goes on (named from the PO); a camera-read unknown number opens the review so it can be corrected (R-C.36, R-C.43, R-C.54). | [02](02-item-capture.md) |
| 2026-11-03 | — | Step 2 gets **Enter data manually** (lot and date typed, photo still required, R-C.66) and **No lot number?** (flags no lot and/or no date; no lot means no photo and no duplicate check, R-C.67). The Review item date card and the finished step 2 sheet hide fields that were flagged. | [02](02-item-capture.md) |
| 2026-11-04 | — | The landing page follows Figma 446:28265 (shapes, title, line, wide button) and stays the first screen: "Start new" in the resume prompt now lands on it instead of New receiving (R-S.24). | [01](01-session-setup.md) |
| 2026-11-12 | — | Every capture step takes several photos; the strip shows one numbered tile per photo with dividers; the flash starts on Auto everywhere (R-C.95, R-C.93). | [02](02-item-capture.md) |
| 2026-11-12 | — | Review photos: trash on second and later photos, animated green check on Good, "Done" text on the last page (R-C.96). A retake from Review waits for Done (R-C.97). | [02](02-item-capture.md) |
| 2026-11-12 | — | On the camera screens, feedback messages show over the top of the camera view, where the hints are (R-X.16). | [04](04-shared-rules-and-data.md) |
| 2026-11-12 | — | Reading a tag shows a green "QR-… detected" hint, green corners, a white flash and a bumping count (R-T.22). | [03](03-qr-tagging.md) |
| 2026-11-12 | — | The Add manually pill is removed from step 2 in the alternative camera layout (R-C.98). | [02](02-item-capture.md) |
| 2026-11-12 | — | The shutter is a wider pill (128 x 80) in the alternative camera layout (R-C.99). | [02](02-item-capture.md) |
| 2026-11-12 | — | A good photo never opens the "Image looks good!" sheet by itself, even with an unknown barcode; it opens from the thumbnail (R-C.100). | [02](02-item-capture.md) |
| 2026-11-12 | — | The rows of the approved list arrive one after the other (fade and rise, check pops), as in the prototype (R-C.101). | [02](02-item-capture.md) |
| 2026-11-12 | — | All feedback messages show at the top of the screen; only messages with an action (Undo, Reload) stay at the bottom (R-X.17). | [04](04-shared-rules-and-data.md) |
| 2026-11-12 | — | The green "Ready — tap to capture" pill is removed from steps 2 to 5 (R-C.102). | [02](02-item-capture.md) |
| 2026-11-17 | — | The landing page opens with a loading transition: the shapes arrive, then the name, the line and the button fade in; scanning starts when all has arrived (R-S.28). | [01](01-session-setup.md) |
| 2026-11-17 | — | "No lot number?" sheet: the Expiration date field is hidden while "Expiration date not found" is ticked (R-C.104). | [02](02-item-capture.md) |
| 2026-11-17 | — | Photo sheets show the picture as a square cut to the camera mask, in every layout; the Review photos sheet reads "Step N • name" with no close X (R-C.103). | [02](02-item-capture.md) |
| 2026-11-19 | — | Step 2 has no lot or expiration date inputs: the data fields, the Enter data manually and No lot number? sheets and their buttons are removed, and a photo with nothing readable is no longer an error; the photo is enough to go on (R-C.105). | [02](02-item-capture.md) |
| 2026-11-19 | — | The barcode photo sheet no longer shows the product name under the GTIN field (R-C.106). | [02](02-item-capture.md) |
| 2026-11-19 | — | The top-left X on the camera steps and Review Photos asks "Leave review?"; Leave discards the item (R-X.16, replaces R-S.25). | [04](04-shared-rules-and-data.md) |
| 2026-11-19 | — | The PO number field uses the phone's standard keyboard with its own 123 / ABC key (letters first); the switch icon is removed; it accepts letters, digits and - (R-S.29). | [01](01-session-setup.md) |
| 2026-11-19 | — | Enter QR-tag manually and Enter barcode manually raise the number keypad in the tap itself, so it opens with the field on iPhone (R-C.107). | [02](02-item-capture.md) |
| 2026-11-19 | — | A scanned QR tag keeps its own number: a real camera never renumbers a tag scanned twice (refused instead), and with several tags in view the one nearest the middle is read (R-C.108). | [02](02-item-capture.md) |
| 2026-11-19 | — | The capture button on Assign QR tag is the wide pill, as on the camera steps (R-C.109). | [02](02-item-capture.md) |
| 2026-11-19 | — | Correct on the match sheet goes straight to Assign QR tag in one step, no flash of the Nutrition camera (R-C.110). | [02](02-item-capture.md) |
| 2026-11-19 | — | "Scanning barcode failed" sheet: the "!" icon is visible again (title and top tile), no X, Retake / Next step buttons as in Figma (R-C.111). | [02](02-item-capture.md) |
| 2026-11-19 | — | "Scanning barcode failed": product name removed; the two button layouts morph into each other: size, colour, corners, label (R-C.112). | [02](02-item-capture.md) |
| 2026-11-19 | — | A photo's thumbnail opens its sheet at once, also while the step is still the current one (R-C.113). | [02](02-item-capture.md) |
| 2026-11-19 | — | The X at the top right is removed from every bottom sheet (R-C.114). | [02](02-item-capture.md) |
| 2026-11-19 | — | "No lot code", "No ingredients" and "No nutrition" buttons on steps 2, 4 and 5: the step ends without a photo (R-C.115). | [02](02-item-capture.md) |
| 2026-11-20 | — | An alternative Review photos: all photos on one scrolling page, approved by scrolling, switched in the top bar (R-C.116). | [02](02-item-capture.md) |
| 2026-11-20 | — | The scrolling review matches the new Figma cards: one card per screen with a snap, retake over the photo, Assign tag that fills as photos are seen, and a bottom panel that opens at the end with the PO and "more identical items" (R-C.117). | [02](02-item-capture.md) |
| 2026-11-20 | — | Two versions: a new first page asks for Group A or Group B before the landing page; A has the pills camera and paged review, B the Done-button camera and the scrolling review; the layout switches are removed (R-S.30). | [01](01-session-setup.md) |
| 2026-11-20 | — | The flash starts Off; when the picture is too dark the shutter is blocked and the hint says to turn on the camera flash (R-C.118). | [02](02-item-capture.md) |
| 2026-11-20 | — | A new receiving erases the items saved before, so earlier QR tag numbers can be used again (R-T.24). | [03](03-qr-tagging.md) |
| 2026-11-20 | — | The barcode indicator turns with a rotated barcode; Ready — tap to capture needs the barcode big enough, well lit and sharp, with hints for each (R-C.119). | [02](02-item-capture.md) |
| 2026-11-20 | — | The blue button on Scan completed reads "Scan next item" with a camera icon (R-T.25). | [03](03-qr-tagging.md) |
| 2026-11-20 | — | Group B's match sheet reads "There is a match!" with new text; Group A is unchanged (R-C.120). | [02](02-item-capture.md) |
| 2026-11-20 | — | Group B's review: the first card rises in with a fade (R-C.121). The idle scroll hint tried the same day was removed. | [02](02-item-capture.md) |
| 2026-11-20 | — | Group B's review: Correct button per photo, trash over the photo, and a drawer ("Item #PO is ready!", more items like this, Assign tag) after the last Correct (R-C.122). | [02](02-item-capture.md) |
| 2026-11-24 | — | A step reported as not existing (No barcode / lot code / ingredients / nutrition) has a thumbnail state that opens a sheet to change the answer and take a picture, and its own page in both reviews (R-C.123). | [02](02-item-capture.md) |
| 2026-11-24 | — | Group C: a third version with one picture per step, a drawer with Retake / Correct after each picture, and a summary as the review (R-S.31, R-C.124). | [01](01-session-setup.md) |
| 2026-11-24 | — | Group C's drawer after a picture asks the step's question ("Is the barcode readable?" ...) instead of "Image looks good!" (R-C.125). | [02](02-item-capture.md) |
| 2026-11-25 | — | Group C: Add an extra picture from the drawer on steps 2 to 5; new drawer layouts for the barcode (Correct only) and steps 2 to 5 (Add + Correct) (R-C.126). | [02](02-item-capture.md) |
| 2026-11-25 | — | Group C: a picture deleted in the summary is retaken with the drawer, and Add now stays on the same step (it jumped to another step before) (R-C.128). | [02](02-item-capture.md) |
| 2026-11-25 | — | The photo in preview sheets can be zoomed (pinch, drag, double-tap) in all groups; the sheet does not dismiss while zoomed (R-X.18). | [04](04-shared-rules-and-data.md) |
| 2026-11-25 | — | Group C review: the banner card is replaced by the "Item #PO is ready!" bottom panel with the more-items switch and Assign tag (R-C.129). | [02](02-item-capture.md) |
| 2026-11-16 | — | Scan completed has no "saved locally" chip and its primary button reads "Add item" with a plus icon, in both variants (R-T.23). | [03](03-qr-tagging.md) |
| 2026-11-16 | — | The match sheet wording follows Figma 871:56697: "Is the lot code correct?", "Matching item found. Reuse its photos if the lot code and expiration date are the same.", buttons Incorrect and Correct (R-C.94). | [02](02-item-capture.md) |
| 2026-11-16 | — | The landing illustration is animated: a scan line moves down the middle item, then the row slides right to the next item; the line is wider than the item and the item sharpens from blurred as it is scanned (R-S.27). | [01](01-session-setup.md) |
| 2026-11-04 | — | Tapping a photo on Review item opens it full size in a bottom sheet with a close X (R-C.68). | [02](02-item-capture.md) |
| 2026-11-04 | — | The Review item photo sheet gets a replay button and **Save**: one photo can be retaken and the camera returns to Review item (R-C.68, R-C.69). | [02](02-item-capture.md) |
| 2026-11-05 | — | Each photo on Review item gets a retake icon (Figma 507:35841); after the new photo the list scrolls to it (R-C.70). | [02](02-item-capture.md) |
| 2026-11-05 | — | Review item photos show the whole framing cut-out over a blurred copy of itself (R-C.71). | [02](02-item-capture.md) |
| 2026-11-06 | — | Camera steps get the new colours and layout: the strip above the camera, the flash chip in the view, icon-and-label actions (R-C.74). | [02](02-item-capture.md) |
| 2026-11-06 | — | Steps 2 and 4 take several photos; a blue Done button moves on; Review item shows and retakes each photo (R-C.72, R-C.73). | [02](02-item-capture.md) |
| 2026-11-06 | — | The top bar X on the camera steps and Review item goes to the landing page (R-S.25). | [01](01-session-setup.md) |
| 2026-11-06 | — | Retaking all pictures from Review item goes to step 1 and removes every photo (R-C.51, changed). | [02](02-item-capture.md) |
| 2026-11-06 | — | The X on New receiving goes to the landing page; Skip is removed for now (R-S.26). | [01](01-session-setup.md) |
| 2026-11-06 | — | The strip tile splits in two with a spring when the second photo is taken (R-C.75). | [02](02-item-capture.md) |
| 2026-11-06 | — | The "saved locally" chip is removed from Review item (R-C.76). | [02](02-item-capture.md) |
| 2026-11-06 | — | The status bar takes the top bar colour #1E1F20; the flask button is removed from Assign QR tag (R-C.74). | [02](02-item-capture.md) |
| 2026-11-06 | — | Tapping a tile with several photos opens the "Images looks good" sheet with all of them (R-C.77). | [02](02-item-capture.md) |
| 2026-11-06 | — | The Done button grows from a blue dot into the full button with its label (R-C.78). | [02](02-item-capture.md) |
| 2026-11-06 | — | New column layout for Review item with a toggle, and a Number of items field that sets how many QR tags are scanned; several tags save several items and end on a list screen (R-C.79, R-C.80). | [02](02-item-capture.md) |
| 2026-11-06 | — | A second camera layout for the five capture steps (buttons over the camera) with a switch before the step strip; the original stays the default (R-C.84). | [02](02-item-capture.md) |
| 2026-11-12 | — | The alternative camera layout (buttons over the camera) is now the default; the switch goes back to the original (R-C.86). | [02](02-item-capture.md) |
| 2026-11-12 | — | In the alternative camera layout the buttons move to the page background under a shorter camera, with a Next button that is grey until a photo is taken (R-C.87). | [02](02-item-capture.md) |
| 2026-11-12 | — | The pills row fades and collapses smoothly between steps; Nutrition shows one "No nutrition" pill that skips the photo and goes to Review (R-C.88). | [02](02-item-capture.md) |
| 2026-11-12 | — | Review photos goes through the photos one by one (Retake / Good), then a list with "Are you adding many identical items?". The old two layouts and the Number of items field are replaced (R-C.89). | [02](02-item-capture.md) |
| 2026-11-12 | — | With many identical items, tags are scanned one after another until Done, with a "N tags assigned" panel and no preset count (R-C.90). | [02](02-item-capture.md) |
| 2026-11-12 | — | Swipe a row of the approved list left to delete a photo, with Undo; the only photo of a step opens its camera (R-C.91). | [02](02-item-capture.md) |
| 2026-11-12 | — | The tags panel drags up to list the tags with a wide Done • N items (R-C.92); the flash on Assign QR tag starts on Auto (R-C.93). | [02](02-item-capture.md) |
| 2026-11-12 | — | The match sheet asks "Are the lot and expiration date the same?" with Incorrect and Good; Good reuses the photos and goes straight to Assign QR tag (R-C.94). | [02](02-item-capture.md) |
| 2026-11-12 | — | Swipe a card of the several-tags list left to delete its tag, with Undo (R-T.21). | [03](03-qr-tagging.md) |
| 2026-11-12 | — | The landing page button reads **Start** (was Start new receiving) (R-S.24). | [01](01-session-setup.md) |
| 2026-11-06 | — | Each QR tag tile shows a thumbnail of its snapshot (R-C.81). | [02](02-item-capture.md) |
| 2026-11-06 | — | Snapshots of the same QR tag get the next free number for each item (R-C.82). | [02](02-item-capture.md) |
| 2026-11-06 | — | The last tag's thumbnail fills its tile before the success screen opens (R-C.83). | [02](02-item-capture.md) |
| 2026-11-06 | — | In the several-photos sheet each image has Delete instead of Retake; deleting the last photo returns to the step's camera with its thumbnail cleared (R-C.77, updated). | [02](02-item-capture.md) |
| 2026-11-04 | — | Bug fix: with the keyboard open the input in a manual-entry sheet could leave the viewport. Sheets with an input now fit above the keyboard, scroll, and bring the focused input into view (R-X.15). | [04](04-shared-rules-and-data.md) |
| 2026-11-04 | — | Enter QR-tag manually follows Figma 469:34103: new title, close X, outlined tag number field, square close button and a wide **Check** pill (was Cancel and Assign tag). | [03](03-qr-tagging.md) |
| 2026-11-04 | Q-T.7 | A QR tag is no longer read by itself: the user takes the picture with the shutter (R-T.1). The pill reads "Ready — tap to capture" while a tag is in view. | [03](03-qr-tagging.md) |
| 2026-11-04 | Q-C.6 | "There is a match" now appears right after the barcode of a second item, matching on the GTIN only (R-C.16). **Review photos** (arrow) reuses the lot, date and photos 2–5 and goes to Review item; the camera icon button became a close icon that keeps scanning (R-C.17). | [02](02-item-capture.md) |
| 2026-11-04 | Q-C.6 | The match sheet only looks at items saved in the same receiving, so the first item of a new receiving never shows it (R-C.16). | [02](02-item-capture.md) |
| 2026-11-04 | — | Bug fix: on a phone the camera preview froze on the second item and on QR tag scanning, because the browser paused the one shared video when it moved to the next screen. The camera now resumes it (checked every 200 ms). | [02](02-item-capture.md), [03](03-qr-tagging.md) |
| 2026-10-30 | — | New emulator switch "No Wifi": steps 1 and 2 always fail to read and the data is typed (new "Scanning text failed" sheet with Lot number and Expiration date), and items are named "#PO - 01", "#PO - 02" (R-C.56). | [02](02-item-capture.md) |
| 2026-10-30 | — | New receiving matches Figma: close X (Skip) instead of the Skip text and the flask icon, a darker card, even 32 px gaps (the date help line no longer takes space), 4 px under the card, and the build label under the form removed. | [01](01-session-setup.md) |
| 2026-10-30 | — | New receiving no longer photographs the invoice: date, vendor and PO are the only fields, and an invoice photo is no longer required (overrides R-S.8 and Q-S.1). The invoice camera is hidden, its code kept. Skip and back no longer ask about discarding photos (R-S.18 hidden). Stored invoice pages on the device are left in place and ignored. Screen matched to Figma node 216:19555. | [01](01-session-setup.md) |

## Glossary

| Term | Meaning |
|---|---|
| **CafeOps** | The back-office system the app reports to. Reviewers, inventory and invoice matching live there. |
| **Dock Scanner #1** | The name of a shared receiving device. It appears in the sign-in subtitle and as "Scanned by". |
| **Receiving / delivery / batch** | One inbound delivery from one vendor, linked to a PO and invoice. The design uses all three words. In code, call it a *batch*. |
| **Active batch** | The batch that **Continue last receiving** resumes. |
| **Item** | One product unit or case in a batch: 5 photos, extracted data and a QR tag. |
| **Step** | One of the 5 guided captures: 1 Barcode, 2 Lot & expiration, 3 Packaging, 4 Ingredients, 5 Nutrition. |
| **GTIN / UPC** | The product barcode number. "—" when the item has no barcode. |
| **Lot number** | The manufacturer's batch code from the date stamp. Required. |
| **Best by / Expiration date** | The expiry from the date stamp, `MM/DD/YYYY`. |
| **PO number** | The purchase order number, for example `4500-2479`. Required to start a batch. |
| **Invoice / ticket** | The paperwork delivered with the goods, photographed as one or more pages. |
| **OCR** | Reading text from photos: invoice vendor, PO and date; lot and expiry; GTIN digits. |
| **Quality check** | Analysis after each capture (sharpness, detection, readability, edges, glare) that decides "Image looks good!", "Image looks blurry" or "Image is too dark". |
| **QR tag** | A pre-printed sticker (`QR-NNN`) that links the physical item to its record. One item per tag. |
| **Tag conflict** | Scanning a tag that's already linked to another item. |
| **Duplicate match / reuse** | A new item with the same GTIN as a previous scan, found after the barcode. Its lot, date and photos 2–5 can be reused. |
| **Catalog** | The ingredient catalog for items without a barcode (produce, herbs, bakery). |
| **Reviewer** | A person at CafeOps who checks items the AI flagged. |
| **Needs attention / flagged / returned** | A reviewer sent the item back. Staff must retake one photo. |
| **Fix mode** | The camera opened to replace only the flagged photo. |
| **Rejected** | A reviewer refused the item (for example temperature or packaging). The vendor return is handled by the reviewer. |
| **Saved locally / Syncing / In review / Approved / Partly approved** | Display statuses. See [context/sync §3](context/sync-and-status-model.md#3-display-status-badges). |
| **Sync** | Uploading Saved-locally batches to CafeOps (Sync all / Force sync). |
| **Follow-up** | Items added to a batch after it was uploaded. |
| **Manager** | The person who creates accounts, issues help and handles changes after upload. |

## Flow map (core loop)

```mermaid
flowchart TD
  Start[App start] --> Entry[New receiving: Session Entry Modal]
  Start -->|interrupted item, same user| Resume{Continue last session?}
  Resume -->|Continue| Cam
  Resume -->|Start new: discard item| Entry
  Entry -->|Skip: batch without details| Cam
  Entry <--> InvCam[Invoice camera]
  Entry <--> DatePick[Date picker]
  Entry -->|Start receiving: invoice + vendor + PO| Cam[Guided Camera Scanner, steps 1-5]
  Cam -->|step 1: barcode not found| Manual[Enter barcode manually: check loop] --> Cam
  Cam -->|step 1 alt| Catalog[Find in ingredient catalog] --> Cam
  Cam -->|step 2: same GTIN + lot| Match{There is a match}
  Match -->|Assign QR tag| Tag
  Match -->|Keep scanning| Cam
  Cam -->|step 5: Review photos| Review[Review pictures]
  Review -->|Assign tag| Tag[Tag Assignment]
  Review -->|retake| Cam
  Cam -->|close: progress kept| Entry
  Tag -->|Enter manually| TagManual[Enter QR tag manually] --> Tag
  Tag -->|tag in use: safeguard| InUse{Use a different tag} --> Tag
  Tag -->|close| Cancel{Cancel this item?} -->|Discard item| Entry
  Tag --> Assigned[Tag Assigned: item saved]
  Assigned -->|Add item| Cam
  Assigned -->|Finish scanning| Entry
```

The full-app flow map is in [context/README.md](context/README.md#full-app-flow-map).

## Prototype artifacts excluded

These behaviors exist only to make the prototype clickable and are **not** requirements:

- **Sample data**:
  - user "Alex Miller", manager "Dana R.", reviewer "Maria K.";
  - the batches, items and vendors;
  - "today" fixed to Oct 12, 2026;
  - PO numbers derived from batch ids;
  - the "Scanned today" offset (+61);
  - 14 MB per item for storage.
- **Simulated results**:
  - a password under 6 characters counts as wrong; code `000000` counts as expired;
  - the first step-3 capture and the first invoice page 2 are always blurry;
  - glare whenever flash is On;
  - OCR always returns "Northwest Foodservice Supply";
  - a re-assigned tag is always `QR-150`;
  - the product sequence rotates through 4 sample products;
  - sync turns everything Approved.
- **Fixed timers**:
  - sign-in about 0.9 s;
  - capture analysis about 0.75 s;
  - viewfinder "settled" after about 1.4 s;
  - invoice auto-capture after about 2.6 s;
  - sync about 2.6 s.
- **Prototype-only UI**:
  - auto-typing into fields on focus;
  - the custom on-screen keyboards (use the system keyboard);
  - the screen-jump menu;
  - Tweaks (dark mode, offline, action-required, low light, sign-in scenario);
  - animation details.
- **Unused code paths**: a manager reset-code flow (raised as Q-01.4), an old "finish" handler, and unused copy strings (raised where relevant).

## Open questions (core)

**0 open, 1 deferred.** ✅ = resolved, ⏸ = deferred to later. Resolved rows are kept for traceability.

| ID | Topic | Question / answer (short) |
|---|---|---|
| Q-S.1 | Session setup | ✅ Resolved: an invoice photo is required to start receiving. |
| Q-S.2 | Session setup | ✅ Resolved: no invoice reading in this build. Vendor, PO and date are typed in. |
| Q-S.3 | Session setup | ⏸ Deferred: the PO format is to be defined later. Until then: digits and `-` only, no format check. |
| Q-S.4 | Session setup | ✅ Resolved: vendor approval and mismatch reporting are out of scope for now. |
| Q-S.5 | Session setup | ✅ Resolved: the delivery date can be up to one month in the past. |
| Q-S.6 | Session setup | ✅ Resolved: leaving with photographed pages asks for confirmation. |
| Q-S.7 | Session setup | ✅ Resolved: the "not found on invoice" state is removed. |
| Q-S.8 | Session setup | ✅ Resolved: invoice reading happens in CafeOps, not on the device. |
| Q-S.9 | Session setup | ✅ Resolved: the glare warning is triggered by glare detected in the image. |
| Q-S.10 | Session setup | ✅ Resolved: no maximum number of pages. |
| Q-S.11 | Session setup | ✅ Resolved: "Add a photo of the invoice to continue", under the invoice section. |
| Q-S.12 | Session setup | ✅ Resolved (delegated): Skip creates a new batch without details and opens the camera. |
| Q-S.13 | Session setup | ✅ Resolved (delegated): "Enter the details from the invoice". |
| Q-C.1 | Capture | ✅ Resolved: closing the camera keeps the item's progress. The next app launch asks whether to continue the last session or start a new one. |
| Q-C.2 | Capture | ✅ Resolved: low light and not-ready only advise. |
| Q-C.3 | Capture | ✅ Resolved (delegated): manual entry is a validation loop: length, GS1 check digit, product lookup, then the user confirms the product. |
| Q-C.4 | Capture | ✅ Resolved: the camera recognizes the barcode and the product comes from the CafeOps product database, where it always exists. |
| Q-C.5 | Capture | ✅ Resolved: best-by can't be empty. |
| Q-C.6 | Capture | ✅ Resolved: duplicate detection covers all of CafeOps. |
| Q-C.7 | Capture | ✅ Resolved: the catalog is defined in CafeOps and works offline. |
| Q-C.8 | Capture | ✅ Resolved: no override for a failed quality check. |
| Q-C.9 | Capture | ✅ Resolved: live guidance uses the step-specific coaching text. |
| Q-C.10 | Capture | ✅ Resolved: photos only; CafeOps processes them after the session. |
| Q-C.11 | Capture | ✅ Resolved: grid is remembered, flash is not. |
| Q-C.12 | Capture | ✅ Resolved: yes, when the processed data doesn't match the real item. |
| Q-C.13 | Capture | ✅ Resolved: the prompt shows after sign-in, only to the user who started the session. The prompt's look is [inferred]. |
| Q-C.14 | Capture | ✅ Resolved: discard the item and open New receiving. |
| Q-C.15 | Capture | ✅ Resolved: yes. |
| Q-C.16 | Capture | ✅ Resolved: no, only the same user. |
| Q-T.1 | Tagging | ✅ Resolved: each item uploads as soon as it's tagged while online, so "Synced to CafeOps" is correct. |
| Q-T.2 | Tagging | ✅ Resolved: the close (X) on Tag Assigned is removed. |
| Q-T.3 | Tagging | ✅ Resolved: yes, reassign mode checks for conflicts. |
| Q-T.4 | Tagging | ✅ Resolved: tags given to staff are already detached from earlier products, so tags aren't moved between items during scanning. |
| Q-T.5 | Tagging | ✅ Resolved: QR tags are unique across the whole system. |
| Q-T.6 | Tagging | ✅ Resolved: 6 digits for now; may change, not enforced yet. |
| Q-T.7 | Tagging | ✅ Resolved: yes, detected tags are read automatically. |
| Q-T.8 | Tagging | ✅ Resolved: available tags are always free, so a conflict found on upload isn't expected. |
| Q-T.9 | Tagging | ✅ Resolved (delegated): keep it as a safeguard that only asks for a different tag; it never moves a tag. |
| Q-X.1 | Boundary | ✅ Resolved: the start screen is always New receiving, with Skip. |
| Q-X.2 | Boundary | ✅ Resolved: nothing is sent in the test build. Exits return to New receiving [inferred]. |
| Q-X.3 | Boundary | ✅ Resolved: sign-in is out of scope for now. |
| Q-X.4 | Shared | ✅ Resolved for the prototype: nothing is sent, so there's nothing to retry. Needs an answer before real sync is built. |
| Q-X.5 | Shared | ✅ Resolved (delegated): close the top sheet first, otherwise act like the screen's own close; never lose data silently. |
| Q-X.6 | Boundary | ✅ Resolved (delegated): yes, fix mode and tag reassign wait until Item Detail is built. |

Questions about the screens outside the core flows are in [context/README.md](context/README.md#open-questions-context).
