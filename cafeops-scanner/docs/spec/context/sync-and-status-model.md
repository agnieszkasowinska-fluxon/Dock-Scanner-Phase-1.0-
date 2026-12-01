# Sync and status model

Cross-cutting rules for item and batch status, the status badges, edit locks, offline behavior and sync. Every feature file links here instead of repeating these rules.

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building. **[decided]** = confirmed by the product owner (see [Overview › Decisions](../00-overview.md#decisions)).

## 1. Purpose and user goal

Dock staff work at docks with poor connectivity. They need to:
- keep capturing without a connection, and
- see at a glance what is still only on the phone, what has reached CafeOps, and what came back from a reviewer.

## 2. Entities

### 2.1 Item status (stored)

| Value | Meaning | Source |
|---|---|---|
| `local` | Captured on this device and not uploaded yet (for example captured offline). Also used after a flagged photo is replaced, until the new photo is uploaded ("queued for re-review"). | [observed] / [decided] |
| `review` | A person at CafeOps is checking it, after the AI check flagged it for review. | [observed] |
| `synced` | Approved and added to inventory. | [observed] |
| `flagged` | Returned by a reviewer. Staff must fix a photo. Has `flag` (text) and `flagStep` (1–5). | [observed] |
| `rejected` | Rejected by a reviewer. Has `reason`. Final on this device. | [observed] |

### 2.2 Batch status (stored)

| Value | Meaning | Source |
|---|---|---|
| `unsynced` | Saved on the device only. | [observed] |
| `syncing` | Upload in progress, or uploaded and being checked ("Syncing and checking."). | [observed] |
| `review` | Uploaded. Some items are with a human reviewer. | [observed] (status and copy exist; no sample batch uses it) |
| `synced` | Upload done and review finished. | [observed] |

A batch has no stored `rejected` or `flagged` value. Both are derived (see §3.2). [observed]

Items upload one by one as soon as they're tagged, while online ([R-10.1](#4-lifecycle)). [inferred] So a batch stays `unsynced` only while at least one of its items hasn't been uploaded yet, typically items captured offline.

## 3. Display status (badges)

### 3.1 Badge vocabulary [observed]

The badge colors carry meaning. A Flutter implementation should map them to Material 3 roles or extended colors.

| Key | Label | Color meaning | Icon |
|---|---|---|---|
| `unsynced` | Saved locally | yellow (warning: not uploaded) | `cloud_off` |
| `syncing` | Syncing | blue (in progress) | `sync` |
| `review` | In review | orange (waiting on a person) | `person_search` |
| `synced` | Approved | green (done) | `check_circle` |
| `flagged` | Needs attention | red (action required) | `warning` |
| `partial` | Partly approved | cyan (mixed outcome) | `rule` |
| `rejected` | Rejected | grey (closed) | `block` |

### 3.2 Batch display status [observed]

Evaluate the rules in order. The first match wins.

1. Any item in the batch is `flagged` → **Needs attention**.
2. Batch is `synced`, it has items, and every item is `rejected` → **Rejected**.
3. Batch is `synced` and at least one item is `rejected` or `review` → **Partly approved**.
4. Otherwise → the stored batch status: Saved locally / Syncing / In review / Approved.

### 3.3 Item display status [observed]

1. Item is `flagged`, `rejected` or `review` → that status.
2. Else, the item's batch is `unsynced` or `syncing` → the batch's status (Saved locally / Syncing).
3. Else, the item is `local` and the batch is `review` → **In review**.
4. Else → **Approved**.

**Exception, replaced photos [decided]:** an item whose flagged photo was just replaced must **not** show Approved. It shows:
- **Saved locally** until the new photo is uploaded;
- then **In review** until an admin approves it in the review tool.

Only that admin approval moves it to **Approved**. The prototype's rules show Approved straight away, which is wrong (Q-10.6, resolved).

### 3.4 When item badges are shown in lists [observed]

In item lists (Batch Detail, Intake Logs › Needs attention) an item's badge appears only if:
- the item is Needs attention, In review or Rejected, **or**
- items in the same batch have different display statuses.

A batch where every item has the same status shows no per-item badges.

## 4. Lifecycle

```mermaid
stateDiagram-v2
  [*] --> SavedLocally: item committed (Tag Assigned)
  SavedLocally --> Syncing: Sync all / Force sync (online)
  Syncing --> InReview: some items need a person [inferred trigger]
  Syncing --> Approved: all items pass
  InReview --> Approved
  InReview --> PartlyApproved: some rejected / still in review
  Approved --> NeedsAttention: reviewer returns an item
  NeedsAttention --> SavedLocally: staff replaces photo
  SavedLocally --> InReview: replaced photo uploaded [decided]
  InReview --> Approved: admin approves in the review tool [decided]
  InReview --> Rejected: all items rejected
```

- **R-10.1** [observed] A new item is committed with status `local` when the user taps **Add item**, **Finish scanning** or the close icon on **Tag Assigned**.
  [decided] While online, the item is uploaded to CafeOps right away. While offline, it waits for the automatic sync (R-10.10).
- **R-10.2** [observed] A new batch is created with status `unsynced` when the user taps **Start receiving**.
- **R-10.3** [decided] Review happens in a separate review tool. Review outcomes (In review, Approved, Needs attention, Rejected) and the way they reach the device are another part of the system and **out of scope** for this app's spec. The app only displays the statuses it receives.
- **R-10.4** [observed] The prototype moves a batch from Syncing straight to Approved, and every `local` item in it to `synced`, after a sync. This is a prototype shortcut. [inferred] The real result depends on the review.

## 5. Edit locks

- **R-10.5** [observed] Batch Detail shows "Locked after upload. No edits on this device." for a batch that is syncing.
- **R-10.6** [observed] An item can be edited (Edit metadata, Remove item, Re-assign tag) only if its batch is `unsynced` **and** the item is not `synced`.
- **R-10.7** [observed] A batch can be discarded only while it is `unsynced`.
- **R-10.8** [observed] Two actions stay available after upload:
  - Fixing a flagged item's photo.
  - Adding follow-up items to an approved batch ("New items go to CafeOps as a follow-up").
- **R-10.9** [observed] For any other change after upload, staff contact a manager (the help icon on Batch Detail and Item Detail).

## 6. Offline behavior

| Area | Offline behavior | Tag |
|---|---|---|
| Top app bar | Badge reads "Offline · cached" (online: "Online"). | [observed] |
| Status bar | Wi-Fi icon shows as off. | [observed] |
| Drawer | "Offline · local cache" / "N items waiting to sync" (online: "Online · connected to CafeOps" / "Last sync HH:MM"). | [observed] |
| Sign in | Notice: "Offline. You can sign in if you've used this device before." Sign in is not disabled. | [observed] |
| Reset password | Notice: "You're offline. Connect to the internet to reset your password." **Send reset link** is disabled. | [observed] |
| Capture, invoice, tag | Work the same offline. | [observed] |
| Tag Assigned | "Saved to local cache · no internet connection" (online: "Synced to CafeOps"). | [observed] |
| Finish scanning snackbar | "... N items saved to local cache." (online: "N items synced."). | [observed] |
| Sync all / Force sync | Snackbar: "Offline. Batches stay saved on this device until connection returns." Nothing changes. | [observed] |
| Intake Logs sync bar | Adds " · syncs when online" to the storage line. | [observed] |

- **R-10.10** [decided] Unsynced data syncs automatically as soon as the device gets its connection back. No user action is needed. The design shows no indicator for an automatic sync. [inferred] Reuse the manual-sync indicators in §7 (Syncing badges, progress bar, "Sending to CafeOps…").

## 7. Sync

With per-item upload (R-10.1) and automatic sync (R-10.10), manual sync is a fallback. [inferred] Its main use is to retry right away, for example when automatic sync hasn't run yet.

- **R-10.11** [observed] Manual sync entry points:
  - **Sync all** on Intake Logs › Not synced, which syncs every `unsynced` batch.
  - **Force sync** on Batch Detail, which syncs one batch.
- **R-10.12** [observed] While syncing:
  - the target batches show **Syncing**;
  - a linear progress bar shows on Intake Logs and Batch Detail;
  - the Intake Logs sync bar reads "Sending to CafeOps…";
  - **Sync all** is disabled.
- **R-10.13** [observed] On completion:
  - snackbar "N batch(es) synced and approved.";
  - the drawer's "Last sync" time updates;
  - a synced batch stops being the "active" batch for **Continue last receiving**.
- **R-10.14** [observed] Sync with nothing to sync does nothing.

## 8. Device storage

- **R-10.15** [observed] Intake Logs shows on-device usage, for example "1.2 GB used · 94 GB free", next to the unsynced counts.
- **R-10.16** [inferred] The figure is the space taken by unsynced photos. The prototype uses a fixed 14 MB per item. See Q-06.5.

## 9. Edge cases

- A batch with zero items:
  - display status falls through to the stored status, because rule 2 in §3.2 needs items;
  - "Created by … · 0 items".
- The device goes offline in the middle of a sync. Not designed. See Q-10.3.
- Logging out with unsynced batches is allowed; the data stays on the device "under your name". See [09-profile-and-sign-out.md](profile-and-sign-out.md).

## 10. Open questions

- **Q-10.1** ✅ *Resolved:* sync starts automatically when the connection returns (R-10.10). Still open: can it run in the background with the app closed?
- **Q-10.2** ✅ *Resolved:* out of scope. Review results come from another part of the system (R-10.3).
- **Q-10.3** Sync failure: no error state, retry or partial-failure UI is designed (for example, 2 of 3 items uploaded).
- **Q-10.4** What is stored status `review` for a batch, and who sets it? No sample batch uses it.
- **Q-10.5** How long do synced batches and photos stay on the device? Is there a cleanup rule?
- **Q-10.6** ✅ *Resolved:* after a photo is replaced, the item shows Saved locally, then In review, and becomes Approved only when an admin approves it in the review tool (§3.3).
- **Q-10.7** ✅ *Resolved:* items upload one by one as soon as they're tagged while online (R-10.1).
