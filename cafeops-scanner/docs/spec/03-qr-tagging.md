# QR tag assignment

Covers **Tag Assignment** (camera), the **Enter QR tag manually** sheet, the tag-in-use safeguard sheet, the **Cancel this item?** dialog and **Tag Assigned**, in both new-item and reassign modes.

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building. **[decided]** = confirmed by the product owner (see [Overview › Decisions](00-overview.md#decisions)).

> **Prototype build [decided]:**
> - Nothing is sent anywhere.
> - QR tags handed to staff have already been detached from earlier products, so every tag scanned is free to use.

## 1. Purpose and user goal

Staff stick a pre-printed QR tag on the physical item and scan it. That links the item to its digital record so reviewers and inventory can find it. Assigning the tag is the step that **saves** the item. Afterwards staff either scan the next item or finish the batch.

## 2. Entry points and navigation

**Item Detail**, **Batch Detail** and **Intake Logs** are outside the core scope. **Reassign mode** is entered from Item Detail, so it is *deferred*; it is kept here because it reuses these screens (Q-X.6). First-build exits: [Shared rules §2](04-shared-rules-and-data.md#2-scope-boundary).

| From | Trigger | Mode | Tag |
|---|---|---|---|
| **Review pictures** (after step 5) | Assign tag | new | [decided] |
| **Matches a recent scan** | Skip to QR tag | new (photos reused) | [observed] |
| **Item Detail** | Re-assign (Physical tracking) | reassign (*deferred*) | [observed] |

| From | Action | Goes to | Tag |
|---|---|---|---|
| Tag Assignment (new) | Close (X) | **Cancel this item?** dialog | [observed] |
| Tag Assignment (reassign) | Close (X) | **Item Detail**, nothing changed | [observed] |
| Tag Assignment | Tag read with no conflict | **Tag Assigned** | [observed] |
| Tag Assignment (new) | Tag read, tag already in use | tag-in-use sheet (§5) | [observed] |
| **Tag Assigned** (new) | Add item | **Guided Camera Scanner**, step 1 | [observed] |
| **Tag Assigned** (new) | Finish scanning | **Intake Logs** › Not synced in the design. In the prototype build, the start screen (**Session Entry Modal**). Back stack cleared. | [observed] / [inferred] destination |
| **Tag Assigned** (new) | Re-assign tag | back to Tag Assignment (instruct) | [observed] |
| **Tag Assigned** (reassign) | Save tag | **Item Detail** | [observed] |

## 3. Tag Assignment (camera)

### 3.1 Content [observed]

- Header:
  - Close (X), labelled "Cancel" in new mode and "Back to item" in reassign mode;
  - title "Assign QR tag" (restyled 2026-10-30 to the capture screens' look; the item name and the flash moved) [decided].
- Viewfinder with a square tag frame and the message "Center the QR tag in the frame" at the top.
- Bottom bar: **Flash** (cycles Off → Auto → On), the shutter (the same white shutter as the photo steps, label "Capture photo") and a keyboard icon for **Enter manually** [decided]. The design's help (?) icon is not used here, because it has no action on this screen [inferred].

### 3.2 States

| Phase | Pill / overlay | Tag |
|---|---|---|
| Instruct | "Stick a QR tag on the item, then center it" | [observed] |
| Tag detected | The tag is **not** read by itself (R-T.1, changed 2026-11-04). The readiness pill changes to "Ready — tap to capture" while a tag is in view, and the user takes the picture. | [decided] |
| Reading | "Reading tag…" overlay | [observed] |
| Tag in use | Error sheet over the camera (§5). Not expected in practice (R-T.18). | [observed] / [decided, delegated] |
| Assigned | Navigate to **Tag Assigned** (§7) | [observed] |

### 3.3 Interactions

| Control | Action | Conditions | Tag |
|---|---|---|---|
| Shutter | Read the tag in frame | Only in the Instruct phase. [inferred] It is the only way to read a tag with the camera; the reading itself is the tag seen in the last 1.5 s. | [observed] |
| Enter manually | Open the manual sheet (§4) | — | [observed] |
| Close (X) | New mode: open the cancel dialog (§6). Reassign mode: back to Item Detail. | — | [observed] |
| Android system back | A sheet or dialog is open: close it (its Cancel). Otherwise same as Close (X). | — | [decided, delegated] |

- **R-T.1** [decided] (changed 2026-11-04) A detected tag is **not** read straight away. The user takes the picture with the shutter; it reads the tag that was in the frame in the last 1.5 s, otherwise the snackbar "No QR tag found. Center the tag in the frame." shows. This replaces the earlier rule that detected tags were read automatically (Q-T.7). A tag that was rejected (R-T.7) is no longer ignored while it stays in view, because nothing is read by itself.
  No photo is stored for the tag step.

## 4. Enter QR-tag manually [observed]

Follows Figma node 469:34103 since 2026-11-04 [decided]:

- Dark sheet over a 50% black scrim, 50 px handle, title **Enter QR-tag manually** (Headline Medium) with a close X at the right. The sentence "Type the number printed under the QR code." is gone.
- **Tag number** field: outlined, QR icon in front, a 3 px light-blue outline while focused; digits only, at most 12. It shows the value as `QR-<digits>`; help "Digits only · QR- is added for you". The design's field still reads "Lot number" with the help "Unique product number", copied from the lot sheet, so the existing label and help are kept [inferred].
- The number keypad opens by itself (R-C.59), and the sheet fits above the keyboard (R-X.15).
- Actions, 96 px tall, 4 px apart: a square **close** button (Cancel) and a wide blue **Check** pill with a check icon (was **Assign tag**). Dragging down or the X also close the sheet.
- **R-T.2** [observed] Only digits are accepted. The `QR-` prefix is added by the app.
- **R-T.3** [observed] An empty value shows the error "Enter the tag number to continue".
- **R-T.4** [decided] A tag number is currently 6 digits (`QR-` + 6 digits). The format may change and isn't relevant yet. [inferred] Don't enforce the length, and keep the format easy to change. The design's padding to 3 digits (7 → `QR-007`) is replaced.
- **R-T.5** If another item already uses that tag ID, the tag-in-use sheet opens (§5) [observed]. Otherwise → **Tag Assigned**. [decided, delegated] This applies to scanned and typed tags, in both modes.
- **R-T.6** [decided] Reassign mode checks for conflicts too, for both scanned and typed tags (the prototype doesn't).

## 5. Tag already in use (safeguard)

- **R-T.18** [decided] Tags handed to staff have already gone through a process that detaches them from earlier products, so a scanned tag is always free. This sheet should not appear in normal use.
- **R-T.7** [decided, delegated] It is kept only as a safeguard, and it **never moves a tag** between items. The design's choice to re-assign the tag from the other item ("The old link moves to history") is removed. Moving a linked tag would bypass the detach process.
- Sheet:
  - title "QR-x is already in use";
  - body "This tag is linked to <other item>. Use a different tag, and set this one aside for your manager.";
  - one action: **Use a different tag**, which returns to Instruct.
- **R-T.8** [decided, delegated] Dragging the sheet down or pressing system back works like **Use a different tag**.

## 6. Cancel this item? (dialog) [observed]

- Body: "The 5 photos of <item> won't be saved. Other items in this batch stay as they are."
- **Keep scanning** closes the dialog.
- **Discard item**:
  - goes to **Batch Detail** of the session's batch in the design; in the prototype build, the start screen [inferred];
  - snackbar "<item> discarded. Photos weren't saved."
- **R-T.9** [observed] Discarding affects only the in-progress item. Items already saved in the batch are kept.

## 7. Tag Assigned

### 7.1 Content [observed]

- **R-T.19** [decided] No close (X) in the top bar. The design had one, which in new mode saved and finished, and in reassign mode left without saving. Since 2026-10-30 the X button in the bottom panel (left of **Add item**) is **Finish scanning** (R-T.12): the same action, so nothing new can be lost.
- **R-T.20** [decided, delegated] Android system back is ignored on this screen. The user must choose **Add item** or **Finish scanning**, so an item is never saved or lost by accident.
- Headline "QR-x assigned".
- **No status chip** (removed 2026-11-16, R-T.23): the "saved locally" chip of the earlier design is not shown. The online variant ("Synced to CafeOps", R-T.10) has no design yet [inferred].
- Item card (2026-10-30 design): the item's packaging photo (step 3), item name, tag ID and an edit pencil that works as **Re-assign tag** (R-T.13). GTIN, Lot code and Vendor are no longer shown here [decided].

### 7.2 Actions by mode

| Mode | Actions | Tag |
|---|---|---|
| New | **Add item** (primary), an **X** icon button = **Finish scanning**, and the item card's pencil = **Re-assign tag** | [decided] |
| Reassign | **Save tag** (primary) | [observed] |

### 7.3 Rules

- **R-T.10** [observed] Saving a new item (**Add item** or **Finish scanning**) commits it to the batch with:
  - status `local`;
  - scan time = now;
  - the assigned tag;
  - the reused-photos flag.

  [decided] While online, the item is uploaded to CafeOps immediately (not in the prototype build, which sends nothing). While offline, it waits for the automatic sync ([Shared rules R-X.5](04-shared-rules-and-data.md#4-storage-and-upload)).
- **R-T.11** [observed] **Add item**: commits the item, opens step 1 for a new item in the same batch, and shows snackbar "Item saved with QR-x. Scan the next item."
- **R-T.21** [decided] (2026-11-12) **Swipe a card of the several-tags list left to delete it** (Scan completed with many items, R-C.80, R-C.90). A red area with a trash icon shows behind the card. The tag is removed from the delivery (so one item fewer is saved) at once, and a snackbar "QR-… removed" with **Undo** shows for about 4 s; Undo puts the card back in its place. Deleting the **last** card opens the Assign QR tag camera for a new tag (snackbar "QR-… removed. Scan a new tag.", no Undo). The title counts the cards ("1 QR-tag assigned", "2 QR-tags assigned"). The single-item screen (R-T.10) has one card and cannot be swiped.
- **R-T.22** [decided] (2026-11-12) **Reading a tag gives feedback in the style of the prototype "Assign QR tags - flow".** When the picture button reads a tag (or one is typed), for about **750 ms** before it is added: the hint pill at the top of the camera view turns into the green pill with a check and **"QR-104981 detected"** (it pops in, 260 ms with a little overshoot, replacing "Ready — tap to capture"); the **corner brackets turn green** (they keep their size, nothing scales); and the **camera preview goes dark for a second** (black at 72% fading in over 150 ms, held, fading out over the last 150 ms; the hint pill stays bright above it) (changed 2026-11-12, it was a white flash and the brackets pulled in to 94%). The full-screen "Reading tag…" loader of before is gone. Then the tag is added: with many items the **count** in the bottom panel (R-C.90) **bumps** (grows to 135% and back, 380 ms) and the new count shows; with one item the success screen follows. A tag already linked to an item still opens the "already in use" sheet after the 750 ms, without the green pill staying.
- **R-T.23** [decided] (2026-11-16) **Scan completed: no "saved locally" chip, and the primary button is "Add item" with a plus icon.** This holds for both variants of the screen (one tag, and the list of several tags of R-C.90): the chip is removed (the space under the headline stays as it was for the list and closes up for one tag), and the button that used to read "Add next item" (camera icon for one tag, plus for several) reads **Add item** with a **plus** icon in both. What it does is unchanged (R-T.11).
- **R-T.24** [decided] (2026-11-20) **Every session starts with its QR tag numbers forgotten.** When a new receiving starts (Start receiving on New receiving, R-S.1), **every item saved before is erased from the prototype together with its photos**, so the tag numbers used in earlier sessions are free again and "tag already in use" (R-T.7, R-T.16) is only raised for tags assigned **in the current receiving**. The seeded CafeOps history (sample items) is not erased, so its tags still count as in use. Batches and an unfinished item (the resume prompt, R-C.27) are kept; resuming does not start a session. Within one receiving, tags stay unique and the simulated camera's numbering (R-C.82) skips the ones already used. [decided: the reset each session; inferred: that a session is a receiving, so that it also covers each app start, and that the saved items are erased with it.]
- **R-T.25** [decided] (2026-11-20) **The blue button on Scan completed reads "Scan next item" with a camera icon** (it read "Add item" with a plus). It does what it did: saves the item and opens step 1 for the next one (R-T.11). Where this spec says Add item for that button, it means this one.
- **R-T.12** [observed] **Finish scanning**: commits the item, goes to **Intake Logs** › Not synced (prototype build: the start screen) with the back stack cleared, and shows the snackbar "<Vendor> batch saved. N item(s) synced." when online, or "… saved to local cache." when offline. N counts the items saved in this camera session.
- **R-T.13** [observed] **Re-assign tag** (new mode):
  - releases the tag just assigned;
  - snackbar "QR-x unassigned. Scan a new tag.";
  - back to Instruct.
- **R-T.14** [observed] **Save tag** (reassign mode):
  - replaces the item's tag;
  - goes to **Item Detail**;
  - snackbar "<item> now uses QR-x."
- **R-T.15** [inferred] In reassign mode the item's previous tag is released and kept in history.
- **R-T.16** [decided] QR tags are unique: a tag ID identifies exactly one item across the whole system, not just on this device.
- **R-T.17** [inferred] Following from R-T.16, the "already in use" check covers CafeOps while online. While offline it can only check this device's items. With R-T.18 it is a safeguard only.

## 8. Data

| Field | Type | Required | Source |
|---|---|---|---|
| Tag ID | string `QR-` + 6 digits for now [decided] | yes, one per item | scan or manual entry |
| Item ↔ tag link | ref | — | system; one active item per tag [observed] |
| Linked item (safeguard) | ref / name | — | lookup of the tag ID, used only for the §5 message |
| Items saved this session | int | — | session counter |

## 9. Edge cases

- The scanned tag belongs to another item: not expected, because tags are detached before staff get them (R-T.18). If it happens, the safeguard sheet asks for a different tag (R-T.7).
- A tag is scanned in reassign mode and is already in use: the same safeguard sheet appears (R-T.5, R-T.6). [decided]
- Offline: tags are assigned locally. Because tags handed out are always free (R-T.18), a conflict found later on upload isn't expected. [decided]

## 10. Open questions

- **Q-T.1** ✅ *Resolved:* each item uploads as soon as it's tagged while online, so "Synced to CafeOps" is correct (R-T.10).
- **Q-T.2** ✅ *Resolved:* the close (X) on Tag Assigned is removed (R-T.19).
- **Q-T.3** ✅ *Resolved:* yes, reassign mode checks for conflicts (R-T.6).
- **Q-T.4** ✅ *Resolved:* tags given to staff are already detached from earlier products, so tags aren't moved between items during scanning (R-T.18).
- **Q-T.5** ✅ *Resolved:* QR tags are unique across the whole system (R-T.16).
- **Q-T.6** ✅ *Resolved:* 6 digits for now; may change, not enforced yet (R-T.4).
- **Q-T.7** ✅ *Resolved, then reversed 2026-11-04:* detected tags were read automatically; now the user takes the picture (R-T.1).
- **Q-T.8** ✅ *Resolved:* available tags are always free, so a conflict found on upload isn't expected (R-T.18).
- **Q-T.9** ✅ *Resolved (delegated):* keep it as a safeguard that only asks for a different tag; it never moves a tag (§5).
