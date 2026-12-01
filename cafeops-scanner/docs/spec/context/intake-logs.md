# Intake logs

Covers **Intake Logs**: the tabs, the day filter, search, the sync bar and **Sync all**.

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building.

## 1. Purpose and user goal

One place to see every batch on the device by state:
- what needs fixing;
- what hasn't reached CafeOps yet;
- what has synced.

Staff can also push everything unsynced to CafeOps from here.

## 2. Entry points and navigation

| From | Trigger | Tab | Tag |
|---|---|---|---|
| **Navigation drawer** | Intake logs | last selected (default Needs attention) | [observed] |
| **Dashboard** | View all logs | last selected | [observed] |
| **Dashboard** | Needs attention banner | Needs attention | [observed] |
| **Tag Assigned** | Finish scanning | Not synced. Search cleared, back stack cleared. | [observed] |
| **Batch Detail** | Discard data | Not synced | [observed] |
| **Batch Detail** | Back, with an empty back stack | last selected | [observed] |

| From Intake Logs | Goes to |
|---|---|
| Batch card / attention group header | **Batch Detail** [observed] |
| Item card (Needs attention) | **Item Detail** [observed] |

## 3. Content

- Top app bar ([Dashboard §3](dashboard-and-navigation.md#3-shared-top-app-bar)). Back is shown when there is back history. Title "Intake logs".
- **Day filter**: a dropdown showing the current choice: "All dates", "Today", "Yesterday" or "This week". [observed]
- **Search** field: "Search vendor, PO or item", with a clear (X) button. [observed]
- **Tabs**, each with a count: "Needs attention (N)", "Not synced (N)", "Synced (N)". [observed]

## 4. Tabs

### 4.1 Needs attention

- **R-06.1** [observed] Shows **flagged items**, grouped by batch.
- **R-06.2** [observed] Only batches that have flagged items and fall inside the day filter are included.
- **R-06.3** [observed] Group header:
  - vendor;
  - "Created by <user> · <created> · N item(s) to fix";
  - tap → Batch Detail.
- **R-06.4** [observed] Item card: name, "<vendor> · <day>, <time>", QR tag and status badge (see [Sync model §3.4](sync-and-status-model.md#34-when-item-badges-are-shown-in-lists-observed)). Tap → Item Detail.
- **R-06.5** [observed] The count is the number of flagged items shown.
- Empty state: "No items need your attention." [observed]

### 4.2 Not synced

- **R-06.6** [observed] Shows batches that are **not yet synced and have no flagged items**. That means stored status Saved locally, Syncing or In review (see Q-06.3).
- **R-06.7** [observed] **Sync bar**, shown on this tab when there are Saved-locally batches or a sync is running:
  - storage icon;
  - line: "N batch(es) · N item(s) not synced", or "Sending to CafeOps…" while syncing;
  - sub-line: "<used> used · <free> free", plus " · syncs when online" when offline;
  - a linear progress bar while syncing;
  - **Sync all** button.
- **R-06.8** [observed] **Sync all** is disabled when there are no Saved-locally batches or a sync is already running. Behavior: [Sync model §7](sync-and-status-model.md#7-sync).
- Batch card: vendor, "Created by <user> · <created>", "N item(s)", status badge. Tap → Batch Detail. [observed]
- Empty state: "Everything on this device is synced." [observed]

### 4.3 Synced

- **R-06.9** [observed] Shows batches with stored status `synced`. Their display badge can be Approved, Partly approved, Rejected or Needs attention ([Sync model §3.2](sync-and-status-model.md#32-batch-display-status-observed)).
- Same batch card as Not synced.
- [inferred] Empty state not designed (Q-06.6).

## 5. Day filter

| Option | Includes batches created… | Tag |
|---|---|---|
| All dates | any time | [observed] |
| Today | today | [observed] |
| Yesterday | yesterday | [observed] |
| This week | in the last 7 days, including today | [observed] |

- **R-06.10** [observed] The default is **Today**. The filter applies to all three tabs.
- **R-06.11** [observed] The dropdown shows a check next to the active option. Tapping outside closes it.

## 6. Search

- **R-06.12** [observed] Case-insensitive "contains", combined with the day filter.
- **R-06.13** [observed] On the Not synced and Synced tabs, a batch matches if the query is in its batch ID, vendor or PO number, or in the name of any of its items.
- **R-06.14** [observed] On Needs attention, an item matches on its name, its batch's vendor or its QR tag.
- **R-06.15** [observed] The tab counts reflect the filtered results.
- **R-06.16** [observed] Search is cleared after Finish scanning.

## 7. States summary

| State | Behavior | Tag |
|---|---|---|
| Default | Today filter; the last tab used | [observed] |
| Loading | Not designed (local data) | — |
| Empty (per tab) | Needs attention / Not synced texts above; Synced not designed | [observed] / Q-06.6 |
| No search results | Same empty texts | [observed] |
| Syncing | Progress bar, "Sending to CafeOps…", Sync all disabled, target batches badged Syncing | [observed] |
| Offline | Sync all shows the offline snackbar; " · syncs when online" on the storage line | [observed] |

## 8. Data

| Field | Type | Source |
|---|---|---|
| Batch id, vendor, PO, created at/by, item count, display status | — | local batches |
| Flagged items: name, vendor, day/time, QR tag, status | — | local items |
| Unsynced batch count / item count | int | derived |
| Storage used / free | bytes | device |
| Sync in progress | bool | sync service |

## 9. Edge cases

- A flagged batch never appears in Not synced, even if it also has unsynced items. [observed]
- A batch created yesterday with "Today" selected: hidden on every tab, including Needs attention. [observed] [inferred] Flagged items might deserve to show regardless of date (Q-06.2).
- The search matches a batch on the Synced tab while the user is on Not synced: only the tab counts show it. [observed]

## 10. Open questions

- **Q-06.1** The README promises a history "filter by day / date picker". The design only offers 4 presets. Is a date picker or custom range needed?
- **Q-06.2** Should Needs attention ignore the day filter, so old flagged items are never hidden?
- **Q-06.3** "Not synced" also lists batches that are Syncing or In review, which have reached CafeOps. Should those move to another tab, or the tab be renamed?
- **Q-06.4** How far back does history go on the device? Is there paging or a limit?
- **Q-06.5** What exactly do the storage figures measure (unsynced photos only, or all app data)? Is there a low-storage warning?
- **Q-06.6** Empty state for the Synced tab is not designed.
- **Q-06.7** Default tab: Needs attention even when it's empty, or the first non-empty tab?
- **Q-06.8** Does the list show batches created by other users on the same device?
