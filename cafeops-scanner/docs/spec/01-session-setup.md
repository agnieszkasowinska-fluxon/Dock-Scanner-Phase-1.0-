# Delivery session setup

Covers the **Session Entry Modal** ("New receiving"), the invoice camera ("Delivery invoice") and the date picker ("Select delivery date").

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building. **[decided]** = confirmed by the product owner (see [Overview › Decisions](00-overview.md#decisions)).

> **Prototype build [decided]:**
> - This screen is the app's **start screen**, and the user can **skip** it.
> - There is **no invoice photo** in this build (2026-10-30). Vendor, PO and date are **typed in by hand**. The invoice camera (§4) is hidden, not deleted.
> - Reading the invoice (OCR) will happen in CafeOps later. The design's on-device auto-fill states are removed (§3.6).

## 1. Purpose and user goal

Before scanning items, staff open a **batch** for the delivery. They enter the vendor, PO number and delivery date (the invoice is not photographed in this build). Linking the batch to the invoice and PO lets CafeOps match invoices.

## 2. Entry points and navigation

| From | Trigger | Lands on | Tag |
|---|---|---|---|
| App start | — | **Landing page** (§2.1), the first screen | [decided, 2026-11-03] |
| **Landing page** | **Start new receiving** | **Session Entry Modal** | [decided, 2026-11-03] |
| App start, with an interrupted item | The resume prompt opens over the landing page; "Start new" | **Landing page** (the item is discarded; the user then taps **Start new receiving**) | [decided, 2026-11-04] (was the Session Entry Modal) ([02 §7.5](02-item-capture.md#75-resume-an-interrupted-item-decided)) |
| App start, with an interrupted item | "Continue" in the resume prompt | The step the user left | [decided] |
| **Tag Assigned** | Finish scanning | **Landing page**, with the "batch saved" snackbar | [decided, 2026-11-03] (was the Session Entry Modal) |
| Guided Camera Scanner | Close X | **Session Entry Modal** (prototype build; the unfinished item is kept) | [decided] |

### 2.1 Landing page

- **R-S.24** [decided] (2026-11-03, layout 2026-11-04) The landing page is the first screen of the app, always, and where the user returns after **Finish scanning**. Layout from Figma 446:28265 ("QR assignment confirmation"): dark page with no top bar, a row of shapes about a quarter of the way down (a yellow flower running off the left edge, a purple burst running off the right, a green scanning tile with a white scan line in the middle), the name "Dock Scanner" (Headline Medium) and one line under it (14 px, at most 312 px wide), and a 96 px blue **Start new receiving** pill with a plus icon, 32 px from the sides and 40 px from the bottom. The shapes are drawn with the app's Material shapes and approximate the design's artwork [inferred]. The line of text is the one the team chose ("Scan, photograph, and tag the items received with each order."); the Figma frame words it slightly differently [decided].
- **R-S.27** [decided] (2026-11-16) **The landing illustration is animated.** The row of shapes of R-S.24 (a yellow flower, a green tile, a purple burst, 192 px apart, running off both edges) is a **conveyor of items** that repeats the three shapes without end. The item in the middle is **scanned**: the white scan line (6 px high, **23 px wider than the object it scans**: 123 px over the 100 px tile, 143 px over the 120 px shapes) **fades in at the top** of it, **moves to its bottom** and **fades out** there, in about 2 s. When that **scan is complete** the whole row **slides right by one place** (about 0.8 s, emphasized ease) and the next item is scanned the same way; a new item comes in from the left edge each time. **Blur (Figma 694:22915):** items not yet scanned are blurred (about 5 px); the part of the item above the line is sharp, so it **sharpens as the line passes**, the blur is drawn only **below the line**, so what the line has passed is sharp with no blur around it, and scanned items stay sharp. One round takes about 2.8 s and repeats while the page shows. With reduced motion the row stands still as drawn in R-S.24.
- **R-S.28** [decided] (2026-11-17) **The landing page opens with a loading transition.** When the page appears the **items of the row arrive**: each fades in and grows from 80% with a small overshoot, the middle one first (0 to 0.65 s) and the others a little later, 0.13 s more for each place further out. Then **"Dock Scanner"** (0.3 to 0.8 s), the **line under it** (0.5 to 1.0 s) and the **Start button** (0.7 to 1.3 s) each **fade in while rising 14 px** (ease-out), one after another, so the text arrives with a fade. **The scanning of R-S.27 starts only when the whole page has arrived** (the end of the 1.3 s), with the middle item still blurred until the line passes it. The page is already usable while it plays: Start can be tapped at once. With reduced motion everything is there from the first frame. It plays each time the page is shown [inferred: the page is built again on each return].
- **R-S.29** [decided] (2026-11-19, changed the same day) **The PO number field uses the phone's standard keyboard**, which has its own **123 / ABC key** to swap between numbers and letters. A web page cannot add a key to the phone's number pad, so the first version (number pad plus a switch icon in the field) is removed. The keyboard **opens on letters** (the standard layout), not on numbers; there is no web setting known to open it on numbers [inferred; not tested on a real phone]. The field accepts **letters, digits and `-`**, letters **uppercased as typed**; spaces and other symbols are dropped. [decided: the standard keyboard, letters first; inferred: uppercase]
- **R-S.30** [decided] (2026-11-20) **Two versions of the prototype, chosen on a new first page.** Before the landing page (R-S.24) there is a **group page** (dark, no top bar): the title **"Choose your group"**, one line "Select the group you were given to start.", and two 96 px blue pills at the bottom, **Group A** and **Group B**. Tapping one **keeps the choice while the app runs** and opens the landing page; from there both groups go through the same flow: Start, New receiving, the five camera steps, Review photos, Assign QR tag, Scan completed, and back to the landing page (the group page is not shown again until the app restarts). The groups differ in two places only: **Group A** has the **alternative camera layout** (R-C.84, R-C.87: pills for No barcode / No lot code / No ingredients / No nutrition and Add manually, flash chip, shutter and a Next button) and **Review photos one photo at a time** (R-C.89); **Group B** has the **original camera layout** (R-C.74: flash chip over the camera, No barcode / shutter / Add manually in one row, and the blue **Done • N** button that appears after the first photo, R-C.72) and **Review photos as one scrolling page** (R-C.116, R-C.117). **The layout switch in the camera top bar (R-C.84) and the one in Review photos (R-C.116) are removed**; the group decides. Before a group is picked (only in the dev emulator) the app behaves as Group A. The resume prompt of R-C.27 waits until a group has been picked. The dev emulator has jump buttons "Group page", "Group A, then Landing" and "Group B, then Landing". [decided: the two versions as listed, the page before Landing, no switches; inferred: the page's wording and look, the choice kept only while the app runs.]
- **R-S.31** [decided] (2026-11-24) **A third version, Group C.** The group page of R-S.30 gets a third blue pill, **Group C**, under Group B. Group C goes through the same flow (landing page, New receiving, five camera steps, review, Assign QR tag, Scan completed). It has **Group A's camera layout** (the pills, flash and shutter; R-C.84, R-C.87) **without the Next button**, and differs in two places only: **one picture per step with a drawer after each picture**, and **a review that is only a summary** (R-C.124). Before a group is picked the app still behaves as Group A. The dev emulator has the jump button "Group C, then Landing". [decided: Group C as described; inferred: that its camera is Group A's, the wording of the summary line.]
- **R-S.25** *Changed 2026-11-19 by R-X.16: the X now asks first and Leave discards the item.* [decided] (2026-11-06) **The X in the top bar of the camera steps and Review item goes to the landing page.** The item in progress is kept (R-C.26) and the user can pick it up again from the unfinished-item prompt of New receiving (R-C.35). The X of Assign QR tag asks "Cancel this item?" first (R-T.1) and, if the item is discarded, also lands on the landing page with the "discarded" snackbar. Photo sheets and the camera of a single retake keep their own close (R-C.63, R-C.69) [decided; the prompt after it is unchanged].
- **R-S.26** [decided] (2026-11-06) **The X on New receiving goes to the landing page, and Skip is gone for now.** The X (tooltip "Close") returns to the landing page; an unfinished item stays and is offered again when the user starts a new receiving (R-C.35). The way to open the camera without invoice details (R-S.21, the former Skip) is removed from the prototype; the details are required to start a receiving. R-S.21 stays in this document for when Skip comes back, but nothing in the screen triggers it [decided; Skip could return as a text button].
- **Start** (labelled "Start new receiving" until 2026-11-12) opens the **Session Entry Modal** (§3). It is the only action on the page.
- When an interrupted item exists at launch, the resume prompt ([02 §7.5](02-item-capture.md#75-resume-an-interrupted-item-decided)) opens on top of the landing page. **Start new** discards the item and stays on the landing page; **Continue** goes back to the step the user left.

In the design, **Dashboard** and **Navigation drawer** open this screen; both are out of scope.

| From the start screen | Goes to | Tag |
|---|---|---|
| Delivery date field | date picker dialog | [observed] |
| Start receiving (valid) | **Guided Camera Scanner**, step 1, for the new batch | [observed] |
| **Skip** (removed 2026-11-06, R-S.26) | **Guided Camera Scanner**, step 1, in a new batch without details (R-S.21) | [decided] / [decided, delegated] |

- **R-S.1** [observed] Every time the screen opens, the form resets: empty vendor and PO, date = today.

## 3. Session Entry Modal

### 3.1 Sections

1. **Details** [decided]
   - Fields, in the design's order: **Delivery date**, **Vendor name**, **PO number**, all entered by hand [decided]. The screen opens with the heading "Add invoice details" (2026-10-30 design).
   - Subtitle: "Required for invoice matching in CafeOps", and the same text as supporting text under **PO number**, as in the 2026-10-30 design [observed].
2. **Start receiving** (primary button, 96 px, pinned to the bottom). [observed]
3. **Skip** [decided]. Since 2026-10-30 it is the design's close icon (X), top left, with the tooltip "Skip" and the behavior of R-S.21, because the start screen has nothing underneath to return to. The top bar has no other icons, so the demo-controls (flask) icon is not shown here. The form card sits 4 px above the bottom edge, and no build label is shown under the form (Figma 216:19555).

### 3.2 States

| State | Behavior | Tag |
|---|---|---|
| Default | Fields empty except the date (today). | [observed] |
| Vendor focused | The other sections hide. A suggestion list shows under the field (§3.4). | [observed] |
| Validation error | Empty Vendor: "Enter the vendor to continue". Empty PO: "Enter the PO number to continue". Both fields show their error state. | [observed] |

### 3.3 Interactions

| Control | Action | Conditions / result | Tag |
|---|---|---|---|
| Photograph the invoice / Add more pages | Open the invoice camera | — | [observed] |
| Page thumbnail X | Remove that page | Pages renumber. | [observed] |
| Vendor name | Type a vendor | — | [observed] |
| Vendor suggestion | Pick a known vendor | Sets the vendor. | [observed] |
| PO number | Type the PO | Letters, digits and `-` are accepted, letters uppercased as typed (R-S.29, changed 2026-11-19; before: digits and `-` only). The PO format is to be defined later (Q-S.3); until then there's no format check. | [observed] |
| Delivery date | Open the date picker | — | [observed] |
| Start receiving | Validate, then create the batch | See R-S.8 – R-S.10. | [observed] |
| Skip | Leave setup and go to the camera | See R-S.21. If invoice pages were photographed, ask for confirmation first, because they will be discarded (R-S.18). | [decided] |

### 3.4 Vendor suggestions [observed]

- Shown while the Vendor field has focus.
- Source: vendors seen before. Filtered by case-insensitive "contains". The exact current value is excluded. At most 4 are shown.
- When nothing matches, the design says "New vendor · it will be added to CafeOps". Whether new vendors need approval is out of scope (Q-S.4).
- Tapping outside the field closes the list.

### 3.5 Rules

- **R-S.8** **Start receiving** requires:
  - a non-empty Vendor and a non-empty PO, after trimming [observed];
  - the delivery date, which defaults to today [decided]. No invoice photo is required (2026-10-30, overrides the earlier rule).
- **R-S.9** [observed] On success a batch is created with:
  - a new sequential id;
  - vendor (trimmed), PO (trimmed) and delivery date, with no invoice pages;
  - created = now;
  - status `unsynced` (Saved locally).
- **R-S.10** [observed] The new batch becomes the active batch and the camera opens at step 1.
- **R-S.18** [decided] *Hidden (2026-10-30):* with no invoice photo there are no pages to discard, so Skip and back never ask for confirmation. The rule returns with the invoice camera.
  Earlier wording: leaving the form while invoice pages are photographed must ask for confirmation, because the pages are discarded.
  [decided, delegated] Dialog in the same pattern as **Cancel this item?**:
  - title "Discard invoice photos?";
  - body "The N page(s) you photographed won't be saved.";
  - actions **Keep editing** / **Discard**.
- **R-S.21** [decided, delegated] **Skip** creates a new batch with no invoice, vendor or PO, delivery date = today, status Saved locally, and a `detailsSkipped` flag. It then opens the camera at step 1. Items scanned after Skip belong to this batch, and are never mixed into an earlier batch.
  - The camera screen no longer shows a vendor or PO in its header (R-C.48), so no "Receiving" fallback is shown there.
  - The Finish scanning snackbar starts "Batch saved." instead of "<Vendor> batch saved.", again the design's fallback. [observed]
  - The details can't be added later in the prototype build, because Batch Detail is out of scope. [inferred] When Batch Detail exists, a skipped batch should be flagged there so its details can be completed.
- **R-S.22** [decided, delegated] Android system back on this screen:
  - it does nothing in the web app, which can't close itself (R-S.18 is hidden).

  Back inside the invoice camera works like **Done** / close. Back on the date picker works like **Cancel**.

### 3.6 Removed from the design

**[decided]** Invoice reading on the device is out of scope. CafeOps will read invoices later (Q-S.2, Q-S.7, Q-S.8). These parts of the design are removed:

| Removed | Was |
|---|---|
| R-S.2 – R-S.5 | OCR runs when the first page is kept, then fills Vendor, PO and date. |
| R-S.6, R-S.7 | Vendor states found / mismatch, and the chip **Use "<vendor>" from invoice**. |
| R-S.17 (part) | The date help text "Found on invoice". |
| States | "Reading invoice…", "Filled from invoice", "Not found on invoice". |

## 4. Invoice camera ("Delivery invoice")

> **Hidden [decided] (2026-10-30).** Nothing on the start screen opens this camera. The screen and its code stay in the prototype for later; the rules below apply only if it returns.

### 4.1 Content [observed]

- Header: close (X), "Delivery invoice", page label ("Page N", or "Retaking page N"), flash control.
- Viewfinder with a page frame and a guidance pill.
- Bottom bar:
  - **Auto** toggle (auto-capture, on by default);
  - shutter;
  - strip of captured page thumbnails;
  - **Done · N** (shown once at least one page exists).

### 4.2 Live states

| State | Pill text | Tag |
|---|---|---|
| Searching | "Fit the whole page inside the frame" | [observed] |
| Page found, Auto on | "Page found · hold steady". Captures automatically after a short hold. | [observed] |
| Page found, Auto off | "Page found — tap to capture" | [observed] |
| Glare | "Glare on page · tilt or turn flash off" (warning style). Triggered by glare detected in the image. | [observed] copy / [decided] trigger |
| Analyzing | "Checking page…" overlay | [observed] |

### 4.3 Review sheet (after capture) [observed]

| Variant | Title | Quality checks | Actions |
|---|---|---|---|
| New page, readable | "Page N looks good" | Edges: Auto-cropped · Readability: Text readable · Glare: None, or "Minor glare" (warning) | **Retake**, **Keep page** |
| New page, unreadable | "Retake needed" | Edges: Auto-cropped · Readability: "Blurry · unreadable" (error) | **Retake**; **Keep page** disabled |
| Existing page (opened from the strip) | "Page N" | same checks | **Retake**, **Delete** |

### 4.4 Interactions

| Control | Result | Tag |
|---|---|---|
| Flash | Cycles Off → Auto → On → Off. | [observed] |
| Auto toggle | Turns auto-capture on or off. | [observed] |
| Shutter | Captures, then analyzes. Ignored while analyzing or while the review sheet is open. | [observed] |
| Keep page | Adds the page. In "retaking page N" mode, replaces page N instead and shows snackbar "Page N replaced." | [observed] |
| Retake (or drag the sheet down) | Back to the live view. For an existing page, enters "Retaking page N". | [observed] |
| Delete (existing page) | Removes the page. Snackbar "Page N deleted." | [observed] |
| Strip thumbnail | Opens that page's review sheet. | [observed] |
| Done · N / Close (X) | Back to the form. | [observed] |

- **R-S.11** [observed] An unreadable page cannot be kept.
- **R-S.12** [observed] The thumbnail of the page being reviewed or retaken is highlighted in the strip.
- **R-S.19** [decided] There is no maximum number of pages.

## 5. Date picker ("Select delivery date")

- **R-S.13** [observed] Modal calendar:
  - headline with the selected date (e.g. "Mon, Oct 12");
  - month label with previous/next arrows;
  - weekday header S M T W T F S.
- **R-S.14** [observed] Future dates are disabled. **Next month** is disabled while the current month is shown.
- **R-S.20** [decided] The delivery date can be at most one month in the past. Earlier dates are disabled, and **Previous month** stops at that limit. [inferred] "One month" means the same day of the previous month.
- **R-S.15** [observed] Today is outlined. The selected date is filled.
- **R-S.16** [observed] **Cancel** keeps the previous date. **OK** applies the selection.
- **R-S.17** [observed] Date help text below the field: "Today" or "Past delivery".

## 6. Data

| Field | Type | Required | Source | Editable |
|---|---|---|---|---|
| Invoice pages | ordered list of images | no (hidden 2026-10-30; empty on new batches) [decided] | camera | add / retake / delete / remove |
| Vendor name | string | yes, unless skipped | typed, or a suggestion [decided] | yes |
| PO number | string, digits and `-` (e.g. `4500-2479`); format to be defined | yes, unless skipped | typed [decided] | yes |
| Delivery date | date, today minus 1 month … today | yes (defaults to today) | picker [decided] | yes |
| Batch id | string, sequential | — | system | no |
| Created at | timestamp | — | system | no |
| detailsSkipped | bool | — | set by Skip (R-S.21) | no |

## 7. Edge cases

- Offline: the whole flow works, since nothing is read or sent. [decided]
- The user skips setup: a batch without details is created at once (R-S.21). [decided]

## 8. Open questions

- **Q-S.1** ✅ *Resolved, then reversed 2026-10-30:* an invoice photo was required to start receiving; it no longer is (R-S.8).
- **Q-S.2** ✅ *Resolved:* no invoice reading in this build. Vendor, PO and date are typed in (§3.6).
- **Q-S.3** ⏸ *Deferred:* the PO format is to be defined later. Until then: digits and `-` only, no format check.
- **Q-S.4** ✅ *Resolved:* vendor approval and mismatch reporting are out of scope for now.
- **Q-S.5** ✅ *Resolved:* the delivery date can be up to one month in the past (R-S.20).
- **Q-S.6** ✅ *Resolved:* leaving with photographed pages asks for confirmation (R-S.18).
- **Q-S.7** ✅ *Resolved:* the "not found on invoice" state is removed (§3.6).
- **Q-S.8** ✅ *Resolved:* invoice reading happens in CafeOps, not on the device (§3.6).
- **Q-S.9** ✅ *Resolved:* the glare warning is triggered by glare detected in the image (§4.2).
- **Q-S.10** ✅ *Resolved:* no maximum number of pages (R-S.19).
- **Q-S.11** ✅ *Superseded 2026-10-30:* the "Add a photo of the invoice to continue" message is gone with the invoice photo.
- **Q-S.12** ✅ *Resolved (delegated):* Skip creates a new batch without details and opens the camera (R-S.21).
- **Q-S.13** ✅ *Resolved (delegated):* "Enter the details from the invoice" (§3.1).
