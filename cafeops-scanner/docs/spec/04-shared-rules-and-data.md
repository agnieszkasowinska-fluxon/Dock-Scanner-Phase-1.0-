# Shared rules and data (core flows)

The rules that session setup ([01](01-session-setup.md)), capture ([02](02-item-capture.md)) and tagging ([03](03-qr-tagging.md)) all depend on, plus their shared data model. The full-app versions of these rules, covering all screens, are in [context/](context/README.md).

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building. **[decided]** = confirmed by the product owner (see [Overview › Decisions](00-overview.md#decisions)).

## 1. The core loop

```
New receiving ──► Guided Camera Scanner (steps 1–5) ──► Tag Assignment ──► Tag Assigned
 (invoice, vendor,         ▲                                                  │
  PO, date)                └──────────────── Add item ◄─────────────────┤
                                                                              └─► Finish scanning
```

One **batch** (delivery) contains many **items**. Each item is 5 photos, the data read from them, and one QR tag. An item is saved only when its tag is assigned.

## 2. Scope boundary

### 2.1 Prototype build [decided]

The current build is a **test prototype** of the core loop:

| Decision | Effect | Source |
|---|---|---|
| The start screen is always **New receiving** (Session Entry Modal), and the user can skip it. | No Dashboard or home screen. **Skip** creates a batch without details and opens the camera ([01 R-S.21](01-session-setup.md#35-rules)). | Q-X.1, Q-S.12 |
| Data isn't sent anywhere. | No upload or sync in this build. Everything stays on the device. Messages use the saved-on-device wording. | Q-X.2 |
| Sign-in is out of scope. | No sign-in screen. [inferred] A fixed test user and device name fill "created by" and "scanned by". | Q-X.3 |
| The invoice is only photographed. | Vendor, PO and date are typed in by hand. | Q-S.2 |
| Ingredients and nutrition are processed in CafeOps after the session. | They are photos only on the device. | Q-C.10 |

### 2.2 Boundary with out-of-scope screens

The core flows are entered from, and exit to, screens that are **outside the current scope**. Those screens are specified in [context/](context/README.md) and will be built later.

| Boundary | Out-of-scope screen in the design | Prototype build |
|---|---|---|
| Start a batch | **Dashboard** "New delivery", **Navigation drawer** "Start new receiving" | App start opens **New receiving** directly [decided] |
| Continue a batch | **Dashboard** "Continue last receiving" | The resume prompt on launch ([02 §7.5](02-item-capture.md#75-resume-an-interrupted-item-decided)) [decided] |
| Add items | **Batch Detail** "Add items" | Not available |
| Close camera / discard item | **Batch Detail** | Back to **New receiving** [inferred] |
| Finish scanning | **Intake Logs** › Not synced | Back to **New receiving**, with the snackbar [inferred] |
| Fix a flagged photo | **Item Detail** "Fix now" | **Deferred** until Item Detail is built [decided, delegated] |
| Re-assign an item's tag | **Item Detail** "Re-assign" | **Deferred** until Item Detail is built [decided, delegated] |
| Who is signed in | **Sign in** | Out of scope; assume a test user [decided] / [inferred] |

## 3. Identity

- **R-X.1** [observed] Every batch records **created by** (the signed-in user) and **created at**. Every item records **scanned by** (user and device name, for example "Dock Scanner #1") and the **scan time**.

## 4. Storage and upload

- **R-X.2** [observed] Everything is stored on the device first: batches, invoice pages, items, photos and tags. All three core flows work offline.
- **R-X.3** [observed] A batch is created with status **Saved locally** (`unsynced`) when the user taps **Start receiving**.
- **R-X.4** [observed] An item is committed with status `local` when the user taps **Add item**, **Finish scanning** or the close (X) on **Tag Assigned**.
  [decided] While online, the item is uploaded to CafeOps right away. While offline, it waits.
- **R-X.5** [decided] Anything waiting syncs automatically as soon as the device gets its connection back.
- **R-X.13** [decided] The prototype build sends nothing, so R-X.4 and R-X.5 apply to the real app only. Retry for failed uploads is not designed yet (Q-X.4).

### 4.1 Offline signals inside the core flows [observed]

| Where | Online | Offline |
|---|---|---|
| **Tag Assigned** sync line | "Synced to CafeOps" | "Saved to local cache · no internet connection" |
| Finish scanning snackbar | "<Vendor> batch saved. N item(s) synced." | "<Vendor> batch saved. N item(s) saved to local cache." |

## 5. Active batch

- **R-X.6** [observed] The batch opened with **Start receiving**, or last scanned into, becomes the **active batch**. Continuing goes back to it.
- **R-X.7** [observed] Each session counts the items saved in it. **Finish scanning** reports that count.

## 6. Navigation

- **R-X.8** [observed] The **Guided Camera Scanner** and **Tag Assignment** are never added to the back stack. Going back from a screen opened after them skips over them.
- **R-X.9** [observed] **Finish scanning** clears the back stack.
- **R-X.14** [decided, delegated] Android system back follows one principle: close the topmost sheet or dialog first. Otherwise, do what the screen's own close or cancel control does. It never silently loses data.
- **R-X.15** [decided] (2026-11-04) **The keyboard never hides the input.** A sheet that holds an input (Enter barcode manually, Enter data manually, Enter QR tag manually, the catalog search) is laid out in what the keyboard leaves of the screen. When it does not fit it scrolls, and the focused input is scrolled to the middle of the visible part when the keyboard opens (checked again after 350 ms, when the keyboard has settled). The step 1 and step 2 review sheets keep the focus of their field when they switch to their scrolling layout. The fix is built from the code and a test with a simulated keyboard; it has not been confirmed on a real phone [inferred].
- **R-X.16** [decided] (2026-11-12) **On the camera screens, feedback messages appear over the top of the camera view**, where the camera hints are (24 px below its top edge, 16 px in from the sides), not as a snackbar at the bottom over the shutter. This holds on the five capture steps and on Assign QR tag for every message without an action. The note is a rounded light card with dark text, fades in and out and goes after about 4 s; a new one replaces the one showing; it covers the hint while it shows. A message sent just as a camera screen is about to open ("Item saved with QR-104544. Scan the next item." after **Add item**, "Lot, date and photos 2–5 reused…" after Good on the match sheet) waits and shows over that screen's camera once it has opened (dropped if it takes more than 3 s). Messages with an action (Undo, the update notice) and messages on other screens stay snackbars as in R-X.10.
- **R-X.17** [decided] (2026-11-12) **Every feedback message shows at the top of the screen; only messages with an action stay snackbars at the bottom.** This widens R-X.16 from the camera screens to the whole app: on any screen a message without an action ("US Foods batch saved. 1 item saved to local cache.", "Page 2 deleted.", "QR-… removed. Scan a new tag.", "Item … discarded.") appears as the same light rounded note, 12 px below the top safe area and 16 px in from the sides, over whatever is there, fading in and out and going after about 4 s; a success message has a green check at its left. On a camera screen it still sits over the top of the camera view (R-X.16). A note outlives the screen it was shown from. Messages with an action (**Undo** after deleting a photo or a tag, the update notice **Reload**) stay snackbars as in R-X.10.
- **R-X.18** [decided] (2026-11-25) **The photo in a preview sheet can be zoomed, in every group.** On the photo of the sheets that show one picture (the photo preview from Review, the match sheet, the drawer after a capture in Group C, the success and failed sheets) the user can **pinch** to zoom (up to 5x), **drag with one finger** to move around once zoomed, and **double-tap** to zoom to 2.5x or back to normal size. The photo stays inside its square frame (the zoomed part is clipped). Pinching below normal size snaps back to 1x. **While the photo is zoomed, or two fingers are down, dragging down does not dismiss the sheet**; at normal size it dismisses as before (R-C.63). Zoom resets when the sheet closes. The several-photos sheet is not zoomable, because its list scroll would conflict [inferred]. Not tried on a phone yet.

  | Screen | System back |
  |---|---|
  | New receiving (start screen) | With photographed pages: the discard dialog ([01 R-S.22](01-session-setup.md#35-rules)). Otherwise: leave the app. |
  | Invoice camera | Same as **Done** / close: back to the form |
  | Date picker | Same as **Cancel** |
  | Guided Camera Scanner | Close the open sheet. Otherwise same as Close (X); progress is kept ([02 §6](02-item-capture.md#6-interactions)). |
  | Tag Assignment | Close the open sheet or dialog. Otherwise same as Close (X): **Cancel this item?** ([03](03-qr-tagging.md)) |
  | Tag Assigned | Ignored; the user must choose **Add item** or **Finish scanning** ([03 R-T.20](03-qr-tagging.md#71-content-observed)) |

## 7. Feedback

- **R-X.10** [observed] Short confirmations use a snackbar. Only one shows at a time, and a new one replaces the current one. It auto-dismisses after about 4 seconds and has a close (X) button.
- **R-X.11** [observed] Bottom sheets (review, manual entry, catalog, duplicate match, tag conflict) can be dismissed by dragging them down. The effect is the same as their secondary action.
- **R-X.12** [observed] Destructive steps use a confirmation dialog (for example **Cancel this item?**).
- **R-X.16** [decided] (2026-11-19) **"Leave review?" when the top-left X leaves the flow** (Figma 881:68043, basic dialog, black scrim at 32%). The X of the **camera steps 1 to 5** and of **Review Photos** (also Android back on the camera) opens a dialog: title **Leave review?**, text "Leaving at this step will erase your progress and delete the images.", **Cancel** (text button, primary colour) and **Leave** (filled, error-container colour). **Cancel** closes the dialog and nothing changes. **Leave** **discards the item**: the draft and its photos are deleted, the app goes to the landing page and the usual "discarded" snackbar shows (R-T.1); the open batch stays. **Not asked** when a single photo is being retaken from Review item (the X only goes back to Review item, R-C.69). The Assign QR tag X keeps its own **Cancel this item?** dialog (R-T.1). This replaces R-S.25, where the X kept the item for the unfinished-item prompt [decided: both screens, Leave discards; inferred: the dialog also on camera steps with no photo yet, Android back on Review Photos unchanged]. The title says "review" on the camera steps too, as the one design has it.

## 8. Data model

### 8.1 Batch

| Field | Type | Required | Source |
|---|---|---|---|
| id | string, sequential | yes | system |
| vendor | string | yes (unless skipped, Q-S.12) | typed or suggestion [decided] |
| po | string, digits and `-` | yes (unless skipped) | typed [decided] |
| deliveryDate | date, today minus 1 month … today [decided] | yes (defaults to today) | picker |
| invoicePages | list of InvoicePage | no: empty on new batches since 2026-10-30; stored pages are ignored [decided] | invoice camera (hidden) |
| createdAt / createdBy | timestamp / user | yes | system |
| status | `unsynced` at creation; later values in [context/sync-and-status-model.md](context/sync-and-status-model.md) | yes | system |
| detailsSkipped | bool | — | set when the user taps Skip [decided, delegated] |

### 8.2 InvoicePage

| Field | Type | Notes |
|---|---|---|
| index | int, 1-based | renumbered when a page is removed |
| image | image | auto-cropped |
| quality | edges, readability, glare | an unreadable page can't be kept |

### 8.3 Item

| Field | Type | Required | Source |
|---|---|---|---|
| id | string | yes | system |
| batchId | ref | yes | session |
| name | string | yes | CafeOps product database by GTIN [decided], catalog pick, or previous match |
| gtin | 14 digits, zero-padded, valid GS1 check digit; or "—" | yes ("—" for catalog items) | recognized by the camera; typed only as a fallback, through the validation loop ([02 §7.1](02-item-capture.md#71-enter-barcode-manually-validation-loop)) [decided] |
| lot | string, uppercase | yes | step 2 OCR or typed |
| bestBy | `MM/DD/YYYY`, a real date [decided] | yes [decided] | step 2 OCR or typed |
| photos | 5 × CapturePhoto | see [02 §9](02-item-capture.md#9-data) | camera or reused |
| photosReused | bool | — | duplicate match (photos 2 to 5, with the lot and date) |
| qrTag | `QR-NNN` | yes | tag flow |
| scannedAt / scannedBy | timestamp / user + device | yes | system |
| status | `local` at commit | yes | system |

### 8.4 CapturePhoto

| Field | Type | Notes |
|---|---|---|
| step | 1–5 | Barcode, Lot & exp., Packaging, Ingredients, Nutrition |
| image | image | missing only for step 1 of catalog items; kept after manual barcode entry [decided, delegated] |
| quality | sharpness, barcode detected, OCR readability (word count), regions found, package edges | must pass to continue |
| reusedFrom | item ref | set for steps 3–5 when reused |

### 8.5 QR tag

| Field | Type | Notes |
|---|---|---|
| id | `QR-` + 6 digits for now; format may change [decided] | unique across the whole system; always free when handed out [decided] |
| item | ref | one item per tag |

### 8.6 InProgressItem (resume draft) [decided]

| Field | Type | Notes |
|---|---|---|
| batchId | ref | |
| step | 1–5 | where the user left |
| photos and data so far | partial Item | kept until the item is committed or discarded |
| owner | user | only the same user can resume it [decided] |

### 8.7 Reference data

| Entity | Fields | Source |
|---|---|---|
| Vendor | name | vendors seen before; new vendors are created in CafeOps [observed] |
| Product | GTIN, name | CafeOps product database; every scanned product exists there [decided] |
| Catalog entry | name, category | defined in CafeOps, available offline [decided] |

## 9. Decisions made while building [inferred]

Gaps the spec doesn't cover, filled while building the prototype (2026-10-23). Each one is easy to change.

| Area | Decision |
|---|---|
| Review pictures (R-C.50 to R-C.52) | The scan time is the moment the screen opens. A retake keeps photos until each step is shot again. The screen is not a saved draft phase, so resume opens step 5. The step-5 button reads "Review photos". |
| Auto-advance (R-C.54) | "Image was captured" shows for about 2 seconds in the readiness pill. The photo strip tile fills with the photo as before. |
| Barcode shape detector (R-C.57) | A small grayscale heuristic on 320 px frames (vertical-edge blocks, size and edge-ratio checks), tuned on the sample photos only. It can miss a barcode that is tilted, very small or low contrast; the barcode reader is unaffected. The simulated preview's 1.04 zoom is built into the bracket placement. |
| No Wifi mock (R-C.56) | It is an emulator and demo-controls switch, not a real connection check. Offline, any GTIN with a valid check digit passes and the item is named from the PO and its number in the batch ("Item 01" without a PO). The expiration date is picked from a calendar, from last year to ten years ahead. |
| Sample photo GTIN (prototype only) | The sample label photo prints 00078742351829, which fails the check digit. The prototype maps it to the Provolone product 00078742351827 so typing what the photo shows works, also without the last digit (0007874235182) (`lib/dev/demo_photo_gtin.dart`). Real labels are unaffected; remove with the sample photo. |
| Scanning barcode failed sheet (R-C.32) | A dark or blurry photo is caught earlier and gets its own header (R-C.61). The catalog link (R-C.38) is no longer offered from this sheet; it stays on the help icon of the live camera. Figma node 308:19158 no longer exists; frame 323:23877 was used. |
| New receiving look (2026-10-30) | Typos in the design ("recieving") are not copied. The Skip text button stays where the design shows a close (X), as before. The date help line under the date field is kept. |
| Too-dark capture (R-C.55) | The prototype reuses the live Low light brightness threshold for the captured photo, and the darkness check runs before sharpness. A real threshold for captures is unconfirmed. |
| Tag screens look (2026-10-30) | The help (?) icon from the design isn't used on Tag Assignment. "saved locally" is always shown on Tag Assigned; the online wording has no design. Typos in the design ("recieving") are not copied. |
| Stored grid setting | After the grid toggle was removed (R-C.49), a grid value already saved on a device is left in place and ignored. |
| Unfinished item + new batch | Starting a new batch or skipping while an item is unfinished asks "Discard the unfinished item?", with **Resume item** / **Discard**. |
| Resume prompt | A dialog titled "Continue last session?" showing vendor, PO and the step reached, with **Start new** / **Continue**. |
| App closed on Tag Assigned | Resumes at Tag Assignment; the tag is read again. |
| QR payload | `QR-<digits>` (any case) or bare digits; anything else is ignored. |
| Tag in use, still in view | The rejected tag is ignored while it stays in frame, and read again only after 2 s out of frame. |
| Shutter on Tag Assignment | The only camera way to read a tag (R-T.1); reads the tag seen in the last 1.5 s, otherwise "No QR tag found. Center the tag in the frame." |
| Invoice auto-capture | After a page is kept, auto-capture waits until the page has left the frame, so the same page isn't captured twice. |
| Flash "Auto" on the web | The torch turns on while low light is detected. |
| Invoice "Auto-cropped" | The photo as framed; no perspective correction. |
| Batch ids | `B-0001`, `B-0002`, … |
| Lot / best-by reading | In-browser OCR (Tesseract.js, self-hosted, cached after first use). Low-confidence text leaves the fields empty. |
| Demo data | Seeded CafeOps history (one provolone item, lot B8491, tag QR-104118) to demo the tag-in-use safeguard. It no longer triggers the duplicate match (2026-10-30): scan the same product and lot twice to see it. |
| Capture screen reskin (2026-10-28) | The blue box on the barcode is a fixed marker, not tracking. A finished step with no photo can't be tapped. The saved-photo sheet shows only the checks every saved photo passed. Retaking step 1 keeps lot, best-by and later photos and doesn't re-run duplicate detection. Retake's primary button reads "Keep photo". Manual entry from the camera leaves the item without a step-1 photo. See [02 §7.6](02-item-capture.md). |
| System back on the start screen | A web app can't close itself, so back does nothing unless invoice pages need the discard dialog. |

## 10. Open questions

- **Q-X.1** ✅ *Resolved:* the start screen is always New receiving, with Skip (§2.1).
- **Q-X.2** ✅ *Resolved:* nothing is sent in the test build. Exits return to New receiving [inferred] (§2.2).
- **Q-X.3** ✅ *Resolved:* sign-in is out of scope for now (§2.1).
- **Q-X.4** ✅ *Resolved for the prototype:* nothing is sent, so there's nothing to retry (R-X.13). Needs an answer before real sync is built.
- **Q-X.5** ✅ *Resolved (delegated):* close the top sheet first, otherwise act like the screen's own close; never lose data silently (R-X.14).
- **Q-X.6** ✅ *Resolved (delegated):* yes, fix mode and tag reassign wait until Item Detail is built (§2.2).
