# Item detail

Covers **Item Detail**: the reviewer banners, the **Reviewer notes** sheet, captured photos with the **Lightbox**, extracted metadata with edit mode, physical tracking (re-assign tag) and remove item.

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building. **[decided]** = confirmed by the product owner (see [Overview › Decisions](../00-overview.md#decisions)).

## 1. Purpose and user goal

Shows everything captured for one item, and why a reviewer returned or rejected it. Staff can fix a returned item with one tap. While the batch is still on the device, they can also correct the item's data, swap its tag or remove it.

## 2. Entry points and navigation

| From | Trigger | Tag |
|---|---|---|
| **Batch Detail** | item card | [observed] |
| **Intake Logs** › Needs attention | item card | [observed] |
| **Guided Camera Scanner** (fix mode) | Replace photo / Close | [observed] |
| **Tag Assigned** (reassign) | Save tag / Close | [observed] |
| **Tag Assignment** (reassign) | Close | [observed] |

| From Item Detail | Goes to | Tag |
|---|---|---|
| Back | previous screen, falling back to the item's **Batch Detail** | [observed] |
| Fix now | **Guided Camera Scanner**, fix mode, at the flagged step | [observed] |
| Re-assign | **Tag Assignment**, reassign mode | [observed] |
| Remove item | back (same fallback) | [observed] |

## 3. Content

### 3.1 Header [observed]

- Back. The item's status badge ([Sync model §3.3](sync-and-status-model.md#33-item-display-status-observed)).
- **Contact manager** icon: shown when the item is Needs attention, In review or Rejected. It opens the sheet in [Batch detail §6](batch-detail.md#6-contact-manager-sheet-observed).
- **More actions** (⋮): shown only when the item is editable (R-08.1) and not in edit mode. Contains **Edit metadata** and **Remove item**.
- Vendor, item name, and "Scanned by <user> · <day>, <time>".

### 3.2 Reviewer banners [observed]

| Item status | Banner |
|---|---|
| Rejected | "Rejected by reviewer" + the reason (for example "Arrived above 41°F. Vendor asked to refund.", "Torn packaging. Vendor asked to replace or refund."). |
| Needs attention | "Returned by reviewer" + the flag text (for example "Nutrition label is blurry or cut off."). Actions: **Learn more** and **Fix now**. |

### 3.3 Captured photos [observed]

- 5 tiles labelled "1 · Barcode", "2 · Lot & exp.", "3 · Packaging", "4 · Ingredients", "5 · Nutrition".
- When photos were reused from a duplicate match, tiles 3–5 add " · reused", and a note reads "Photos 3–5 are from a previous scan of lot <lot>."
- For a flagged item, the flagged step's tile is marked in the error style and blurred.
- Tapping a tile opens the **Lightbox**: title "Step N: <step title>", the full photo, a close button and the hint "Pinch to zoom". A flagged photo stays blurred there.

### 3.4 Extracted metadata [observed]

| Label | Value |
|---|---|
| PO number | batch PO or "—" |
| GTIN / UPC | GTIN or "—" |
| Lot number | "#<lot>" |
| Expiration date | date or "—" |
| Vendor / brand | batch vendor |
| Scanned by | "<Full name> (<device name>)" |
| Scan timestamp | "<date> at <time>" |

### 3.5 Physical tracking [observed]

- "Assigned QR tag" and the tag ID ("—" if none).
- **Re-assign**: shown only when the item is editable (R-08.1). Opens Tag Assignment in reassign mode ([Tagging](../03-qr-tagging.md)).
- The section is hidden in edit mode.

## 4. States

| State | Behavior | Tag |
|---|---|---|
| Default, read-only | Metadata list. No ⋮ and no Re-assign (batch uploaded, or item approved). | [observed] |
| Default, editable | ⋮ menu and Re-assign shown. | [observed] |
| Editing | An "Editing" badge on the metadata section. Fields **Product GTIN / UPC**, **Lot number** and **Expiration date** (calendar icon). Bottom actions **Cancel** and **Save**. ⋮ and Physical tracking hidden. | [observed] |
| Needs attention | Returned banner. The flagged photo is marked. | [observed] |
| Rejected | Rejected banner. | [observed] |
| Lightbox open | Full-screen photo. | [observed] |
| Reviewer notes open | Bottom sheet (§5.2). | [observed] |

## 5. Interactions

### 5.1 Controls

| Control | Action | Conditions | Tag |
|---|---|---|---|
| Fix now (banner or notes) | Open the camera in fix mode at the flagged step ([Capture §7.4](../02-item-capture.md#74-fix-mode-replace-a-flagged-photo-observed)). | Needs attention only. | [observed] |
| Learn more | Open **Reviewer notes**. | Needs attention only. | [observed] |
| Photo tile | Open the Lightbox. | — | [observed] |
| ⋮ › Edit metadata | Enter edit mode with the current values. | Editable. | [observed] |
| Save (edit) | Save GTIN, lot and expiry. Snackbar "Metadata updated." | No validation (Q-08.2). | [observed] |
| Cancel (edit) | Leave edit mode without saving. | — | [observed] |
| ⋮ › Remove item | Delete the item from the batch, go back, snackbar "<item> removed from batch." | Editable. **No confirmation** (Q-08.1). | [observed] |
| Re-assign | Reassign-mode tag flow. | Editable. | [observed] |

### 5.2 Reviewer notes (sheet) [observed]

| Row | Content |
|---|---|
| Issue | the flag text |
| Photo to retake | "Step N · <step title>" |
| Note | the reviewer's note. Default copy: "Retake in good light, flat and fully in frame. The text must be readable." |
| Reviewed by | "<reviewer>, CafeOps · <time>" |

Actions: **Close**, **Fix now**. The sheet is dismissed by dragging down or tapping outside.

## 6. Business rules

- **R-08.1** [observed] An item is **editable** only if its batch is Saved locally (`unsynced`) and the item isn't Approved. Edit metadata, Remove item and Re-assign all depend on this ([Sync model §5](sync-and-status-model.md#5-edit-locks)).
- **R-08.2** [observed] **Fix now** is available on flagged items even though their batch is uploaded and otherwise read-only.
- **R-08.3** [observed] After a fix, the item goes back to `local` with its flag cleared ("queued for re-review").
- **R-08.4** [decided] The replaced photo is uploaded (right away when online, otherwise by automatic sync) and goes back to the review tool. The item shows Saved locally, then In review. It becomes **Approved** only when an admin approves it ([Sync model §3.3](sync-and-status-model.md#33-item-display-status-observed)).
- **R-08.5** [observed] A rejected item offers no action other than Contact manager.

## 7. Data

| Field | Type | Required | Source | Editable here |
|---|---|---|---|---|
| Name | string | yes | capture | no |
| GTIN / UPC | digits or "—" | yes | capture | yes (editable items) |
| Lot number | string | yes | capture | yes (editable items) |
| Expiration date | date or "—" | no | capture | yes (editable items) |
| QR tag | `QR-NNN` or "—" | yes | tag flow | via Re-assign |
| PO number, vendor | — | — | batch | no |
| Scanned by (user, device), scan time | — | — | system | no |
| Photos 1–5, reused flag | images | — | capture | via Fix now (flagged step only) |
| Status | enum | — | system / CafeOps | no |
| Flag text, flagged step, reviewer note, reviewer, reviewed at | — | — | CafeOps | no |
| Rejection reason | string | — | CafeOps | no |

## 8. Edge cases

- An item whose tag was moved to another item: "Assigned QR tag —". [observed] [inferred] It may need a prompt to tag it again (Q-T.4).
- The last item is removed from a batch: the batch remains with 0 items. [observed]
- A flagged item whose batch is still local can't happen in normal flow, because flags come after upload. [inferred]
- An item created via the catalog (no barcode): GTIN "—", and the step-1 photo is missing. [inferred] The design doesn't define what tile 1 shows then (Q-08.6).

## 9. Open questions

- **Q-08.1** Remove item has no confirmation, unlike Discard batch. Is that intended?
- **Q-08.2** Should metadata edits be validated (GTIN digits and length, expiry date format)? Should edits be marked as manual for the reviewer?
- **Q-08.3** The README says "Tags can be reassigned later from Item detail", but the design only allows it before upload. Should tags be re-assignable after upload, for example when a tag falls off?
- **Q-08.4** ✅ *Resolved:* after a fix the item shows Saved locally, then In review, then Approved once an admin approves it (R-08.4).
- **Q-08.5** Can staff respond to or dispute a rejection, or is Contact manager the only path?
- **Q-08.6** What should photo tile 1 show when the barcode was entered manually or picked from the catalog (no photo)?
- **Q-08.7** Does the Lightbox need anything beyond pinch-to-zoom (swipe between photos, retake)?
