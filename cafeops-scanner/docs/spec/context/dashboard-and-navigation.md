# Dashboard and navigation

Covers **Dashboard**, **Navigation drawer**, the shared top app bar, back navigation and the snackbar.

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building. **[decided]** = confirmed by the product owner (see [Overview › Decisions](../00-overview.md#decisions)).

## 1. Purpose and user goal

The Dashboard is the home base after sign-in. From here staff can:
- start a new delivery or continue the current one;
- see whether anything needs fixing;
- check connectivity and recent batches.

## 2. Entry points and navigation

| From | Trigger | Lands on |
|---|---|---|
| **Sign in** / **Create your password** | Success | **Dashboard**, back history cleared [observed] |
| Drawer | Dashboard | **Dashboard**, history cleared [observed] |
| Any screen with the top app bar | Tap the "CafeOps" title | **Dashboard**, history cleared; does nothing if already there [observed] |

| From the Dashboard | Goes to |
|---|---|
| Needs attention banner | **Intake Logs**, Needs attention tab [observed] |
| New delivery card | **Session Entry Modal** ([Session setup](../01-session-setup.md)) [observed] |
| Continue last receiving card | **Guided Camera Scanner** ([Capture](../02-item-capture.md)) [observed] |
| Recent activity card | **Batch Detail** ([Batch detail](batch-detail.md)) [observed] |
| View all logs | **Intake Logs** [observed] |
| Menu icon | **Navigation drawer** [observed] |

## 3. Shared top app bar

Appears on Dashboard, Intake Logs, Batch Detail and Item Detail. [observed]

- Menu icon: opens the drawer.
- "CafeOps" title: goes to the Dashboard (see §2).
- Connectivity badge: "Online" (green) or "Offline · cached" (yellow). See [Sync model §6](sync-and-status-model.md#6-offline-behavior).

## 4. Dashboard

### 4.1 Content and states

| Block | Behavior | Tag |
|---|---|---|
| Back button | Shown only when there is back history; this screen is normally the root. | [observed] |
| **Needs attention banner** | Shown when at least one item is flagged. Title "N item(s) need(s) attention". Body "<first flagged item name> · <flag text>". Tap → Intake Logs › Needs attention. Hidden when nothing is flagged. | [observed] |
| **Received today** | "N batches": batches created today. | [observed] |
| **Scanned today** | "N items": items in today's batches. | [observed]; scope see Q-02.1 |
| **New delivery** card | "Start new receiving". Tapping the card or its + button opens the **Session Entry Modal**. | [observed] |
| **Continue last receiving** card, with an active batch | Shows "PO <number>" for the active batch. Tap → camera for that batch (see §4.2). | [observed] |
| **Continue last receiving** card, no active batch | "No receiving yet". Button disabled. | [observed] |
| **Recent activity** | Up to 5 batch cards: vendor, "Created by <user> · <created>", item count, status badge. Tap → **Batch Detail**. | [observed] |
| **View all logs** | Opens **Intake Logs**. If the previous screen was Intake Logs, it goes back there instead of adding another entry to the back stack. | [observed] |

### 4.2 Rules

- **R-02.1** [observed] The **active batch** is the batch the user last scanned into, as long as it is still `unsynced`.
- **R-02.2** [observed] If there's no such batch, the prototype falls back to the first batch that isn't Syncing and isn't Rejected. [inferred] This fallback may be a prototype convenience. See Q-02.3.
- **R-02.3** [observed] Continuing an active batch that is no longer `unsynced` (already uploaded) opens the camera and shows the snackbar "Adding to PO <number>. New items go to CafeOps as a follow-up."
- **R-02.4** [observed] In the prototype, continuing always starts a **new item** at step 1.
  [decided] After an interrupted capture, the next app launch asks whether to continue the last session (back to the step the user left) or start a new one ([Capture §7.5](../02-item-capture.md#75-resume-an-interrupted-item-decided)). Whether this card should also resume mid-item is open (Q-C.15).
- **R-02.5** [observed] Syncing a batch clears it as the active batch.
- **R-02.6** [observed] Recent activity picks at most one batch per display status, in the priority order Saved locally, Syncing, Needs attention, Partly approved, Approved, Rejected. It then sorts them newest first. See Q-02.2.
- **R-02.7** [observed] The Needs attention banner and the badge counts use the display-status rules in [Sync model §3](sync-and-status-model.md#3-display-status-badges).

## 5. Navigation drawer

### 5.1 Content [observed]

- Header with the CafeOps logo.
- **Sync status card**:
  - online: "Online · connected to CafeOps" / "Last sync <time>";
  - offline: "Offline · local cache" / "N items waiting to sync".
- **Dashboard** item. Highlighted while on the Dashboard.
- **Intake logs** item, with a count of unsynced batches (hidden when 0). Highlighted on every screen except the Dashboard.
- **Start new receiving** (primary button): opens the **Session Entry Modal**.
- **Profile card** (avatar, name, device name): opens **Profile**.
- **Log out**: opens the Log out dialog ([Profile](profile-and-sign-out.md)).

### 5.2 Interactions

| Control | Result | Tag |
|---|---|---|
| Dashboard / Intake logs | Navigate there and clear back history. | [observed] |
| Tap the scrim outside the drawer | Close the drawer. | [observed] |
| Any navigation | The drawer closes. | [observed] |

## 6. Back navigation

- **R-02.8** [observed] The app keeps its own back stack of screens. Each entry records the screen, the selected tab, the batch and the item.
- **R-02.9** [observed] The **Guided Camera Scanner** and **Tag Assignment** are never pushed onto the back stack. Going back from a screen opened after them skips over them.
- **R-02.10** [observed] Back skips entries identical to the current screen.
- **R-02.11** [observed] Fallbacks when the back stack is empty:

  | Screen | Back goes to |
  |---|---|
  | Dashboard / Profile | Dashboard |
  | Batch Detail | Intake Logs |
  | Item Detail | that item's Batch Detail |

- **R-02.12** [observed] Top-level navigation clears the back stack: drawer items, the title tap, sign-in, and Finish scanning.

## 7. Snackbar

- **R-02.13** [observed] One snackbar at a time. A new message replaces the current one.
- **R-02.14** [observed] It auto-dismisses after about 4 seconds and has a close (X) button.
- **R-02.15** [observed] A "success" variant exists, used for the sign-in confirmation.

## 8. Data

| Field | Type | Source |
|---|---|---|
| Connectivity | online / offline | device |
| Flagged item count, first flagged item (name, flag text) | derived | local items |
| Batches received today | int | local batches |
| Items scanned today | int | local items (scope Q-02.1) |
| Active batch (id, PO) | ref | local state |
| Recent batches | list of batches | local batches |
| Unsynced batch count | int | local batches |
| Unsynced item count | int | local items |
| Last sync time | time | sync service |
| User name, device name | string | account / device config |

## 9. Edge cases

- First use on a device: no batches, so "No receiving yet", 0/0 stats and an empty Recent activity list. [inferred] The empty state for Recent activity isn't designed (Q-02.4).
- The active batch is discarded: the active batch is cleared. [observed]

## 10. Open questions

- **Q-02.1** What do "Received today" and "Scanned today" count: this user, this device, or the whole dock/site? The prototype adds a fixed offset to items.
- **Q-02.2** Recent activity's selection rule (one batch per status) looks like a prototype convenience. Should it be "the 5 most recent batches"?
- **Q-02.3** How is the active batch defined? Should it expire (for example, at end of shift or day)? Can the user continue a batch that has already synced? The prototype allows that as a follow-up.
- **Q-02.4** The empty state for Recent activity isn't designed.
- **Q-02.5** How should the Android system back button and back gesture behave, especially in the camera and tag flows, and on the Dashboard (exit the app)?
- **Q-02.6** Should the drawer count include batches that are Syncing or In review, or only Saved locally?
