# Batch detail

Covers **Batch Detail**, its overflow menu, the **Discard this batch?** dialog and the **Contact manager** sheet.

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building.

## 1. Purpose and user goal

Shows one delivery batch: its status and what that status means for the staff member, the items in it, and what can still be done with it (add items, sync, discard, or contact a manager).

## 2. Entry points and navigation

| From | Trigger | Tag |
|---|---|---|
| **Dashboard** › Recent activity | batch card | [observed] |
| **Intake Logs** | batch card, or attention group header | [observed] |
| **Guided Camera Scanner** | Close (X), normal mode | [observed] |
| **Cancel this item?** | Discard item | [observed] |
| **Item Detail** | Back, with an empty back stack | [observed] |

| From Batch Detail | Goes to | Tag |
|---|---|---|
| Back | previous screen, falling back to **Intake Logs** | [observed] |
| Item card | **Item Detail** | [observed] |
| Add items | **Guided Camera Scanner**, step 1 | [observed] |
| Discard data | **Intake Logs** › Not synced | [observed] |

## 3. Content

### 3.1 Header [observed]

- Back. The batch's status badge ([Sync model §3.2](sync-and-status-model.md#32-batch-display-status-observed)).
- **Contact manager** icon: shown when the display status is Needs attention, Partly approved, Rejected or Approved.
- **More actions** (⋮): shown only for Saved-locally batches. Contains **Discard batch**.
- "PO <number>" (hidden when the batch has no PO), the vendor, and "Created by <user> · <created> · N item(s)".
- **R-07.1** [observed] The header block collapses when the list scrolls down, and expands again when scrolling up or near the top.

### 3.2 Search [observed]

- "Search items", with a clear button.
- **R-07.2** [observed] Case-insensitive "contains" over an item's GTIN, lot, QR tag and name.
- No results: "No items match." [observed]

### 3.3 Status note [observed]

Shown for every batch that isn't Saved locally and isn't fully Approved.

| Display status | Title | Body |
|---|---|---|
| Syncing | "Syncing and checking." | "Locked after upload. No edits on this device." |
| In review | "N item(s) sent to a reviewer." | "The other N passed the AI check. The batch is approved once the review is done. No action needed." |
| Needs attention | "N item(s) approved · N need(s) attention." | "Fix the flagged items to finish this batch." |
| Partly approved, with items still in review | "N item(s) approved · N in review · N rejected." (parts that are 0 are left out) | "AI flagged items for a person at CafeOps to check. No action needed for now." |
| Partly approved, no items in review | same title format | "The reviewer is handling the return with the vendor." |
| Rejected | "Rejected." | "All items rejected. The reviewer is handling the return with the vendor." |

A linear progress bar shows above the list while a sync is running. [observed]

### 3.4 Item list [observed]

- **R-07.3** [observed] Items that are Needs attention, In review or Rejected sort to the top. All other items keep their capture order.
- Item card:
  - name, "<vendor> · <day>, <time>", QR tag;
  - status badge, shown only when it adds information ([Sync model §3.4](sync-and-status-model.md#34-when-item-badges-are-shown-in-lists-observed)).
- Tap → **Item Detail**.

### 3.5 Bottom actions [observed]

| Display status | Actions |
|---|---|
| Saved locally | **Force sync** (tonal) and **Add items** (primary) |
| Approved, Partly approved, Needs attention (batch synced) | **Add items** (follow-up) |
| Syncing, In review, Rejected | none |

## 4. Interactions

| Control | Action | Conditions | Tag |
|---|---|---|---|
| Force sync | Sync this batch | Online: [Sync model §7](sync-and-status-model.md#7-sync). Offline: snackbar and nothing changes. | [observed] |
| Add items (Saved locally) | Open the camera for a new item in this batch | — | [observed] |
| Add items (after upload) | Open the camera. Snackbar "Adding to PO <n>. New items go to CafeOps as a follow-up." | The batch is synced and not Rejected. | [observed] |
| ⋮ › Discard batch | Open the Discard dialog | Saved locally only. | [observed] |
| Contact manager icon | Open the Contact manager sheet | See §3.1. | [observed] |

## 5. Discard this batch? (dialog) [observed]

- Body: "This removes N item(s) from <vendor> scanned on this device. This can't be undone."
- **Keep batch** closes the dialog.
- **Discard data**:
  - deletes the batch and all its items from the device;
  - clears it as the active batch if it was;
  - removes it from the back stack;
  - goes to **Intake Logs** › Not synced;
  - snackbar "<vendor> batch discarded."
- **R-07.4** [observed] Only Saved-locally batches can be discarded.

## 6. Contact manager (sheet) [observed]

- **Call manager**: starts a call. The prototype shows "Calling Dana R.…".
- **Chat with manager**: opens a chat. The prototype shows "Chat with Dana R. opened."
- Dismissed by dragging down or tapping outside.
- **R-07.5** [inferred] This is the only route for changes after upload ("Need a change? Tap the help icon to reach your manager." exists as copy but isn't shown).

## 7. Business rules (summary)

| ID | Rule | Tag |
|---|---|---|
| R-07.6 | Only Saved-locally batches can be synced manually, discarded, or have items edited or removed. | [observed] |
| R-07.7 | Follow-up items can be added to a synced batch unless it's Rejected. | [observed] |
| R-07.8 | Uploaded batches are read-only on the device. | [observed] |

## 8. Data

| Field | Type | Source |
|---|---|---|
| Batch id | string | local |
| PO number | string, optional on display | batch |
| Vendor | string | batch |
| Created at / by | timestamp / user | batch |
| Stored status / display status | enum | batch + items ([Sync model](sync-and-status-model.md)) |
| Counts: total, approved, in review, rejected, flagged | int | derived from items |
| Items | list | local items |
| Manager contact (name, phone, chat handle) | — | org config [inferred] |

## 9. Edge cases

- A batch with no PO (sample data has bakery deliveries without one): the PO line is hidden. [observed] [inferred] Old data only, since new batches need a PO.
- A batch with 0 items, for example after removing every item: "0 items". The list is empty and shows "No items match." [observed]
- Discarding the batch the user was "continuing": the active batch is cleared. [observed]

## 10. Open questions

- **Q-07.1** Follow-up items on an uploaded batch: how does CafeOps receive them (a new sub-batch, or appended)? Should follow-ups be allowed when the batch is Needs attention?
- **Q-07.2** Contact manager: what channels are real (phone dialer, an internal chat app), and where does the manager's identity come from?
- **Q-07.3** Should an uploaded batch with a failed sync be discardable or retryable? No failure state is designed.
- **Q-07.4** Can a Rejected batch get any action other than Contact manager (for example acknowledging it)?
- **Q-07.5** "Created by <user>": can a device hold batches by several users, and can user B see or act on user A's batches?
