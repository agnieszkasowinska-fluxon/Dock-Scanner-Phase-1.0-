# Context: rest of the app (for later)

These files specify the parts of Dock Scanner that are **outside the current focus**. Keep them as reference for later development. The core flows (session setup, capture and tagging) are in the [main spec](../00-overview.md).

- They follow the same tags and rules as the core spec. Their IDs keep the original file numbers (for example `Q-10.3`).
- The core files use their own prefixes (S, C, T, X).
- If a later design change touches these screens, update the file here as well.

| File | Covers | Original # |
|---|---|---|
| [authentication.md](authentication.md) | Splash, Sign in, Reset password, Check your email, Create a new password, Create your password, Change password | 01 |
| [dashboard-and-navigation.md](dashboard-and-navigation.md) | Dashboard, Navigation drawer, top app bar, back stack, snackbar | 02 |
| [intake-logs.md](intake-logs.md) | Intake Logs tabs, day filter, search, Sync all | 06 |
| [batch-detail.md](batch-detail.md) | Batch Detail, Discard dialog, Contact manager | 07 |
| [item-detail.md](item-detail.md) | Item Detail, Reviewer notes, Lightbox, edit, remove, re-assign tag | 08 |
| [profile-and-sign-out.md](profile-and-sign-out.md) | Profile, Log out dialog | 09 |
| [sync-and-status-model.md](sync-and-status-model.md) | All statuses and badges, edit locks, offline behavior, sync | 10 |

## Full-app flow map

```mermaid
flowchart TD
  Splash --> SignIn[Sign in]
  SignIn -->|forgot| Reset[Reset password] --> Sent[Check your email] --> NewPw[Create a new password] --> SignIn
  SignIn -->|temporary password| SetPw[Create your password] --> Dash
  SignIn -->|success| Dash[Dashboard]
  SignIn -->|interrupted item| Resume{Continue last session?}
  Resume -->|Continue| Cam
  Resume -->|Start new| Dash

  Dash -->|menu| Drawer[Navigation drawer]
  Drawer --> Dash
  Drawer --> Logs
  Drawer --> Profile
  Drawer -->|Start new receiving| Entry

  Dash -->|New delivery| Entry[Session Entry Modal]
  Entry <--> InvCam[Invoice camera]
  Entry <--> DatePick[Date picker]
  Entry -->|Start receiving| Cam

  Dash -->|Continue last receiving| Cam[Guided Camera Scanner 1-5]
  Dash -->|Needs attention banner| Logs
  Dash -->|View all logs| Logs[Intake Logs]
  Dash -->|recent batch| Batch

  Cam -->|step 2 match| Match{Matches a recent scan}
  Match -->|Skip to QR tag| Tag
  Match -->|Keep scanning| Cam
  Cam -->|step 5 Review photos, then Assign tag| Tag[Tag Assignment]
  Cam -->|close| Batch
  Tag -->|in use| Conflict{Tag conflict}
  Conflict --> Assigned
  Tag --> Assigned[Tag Assigned]
  Tag -->|cancel item| Batch
  Assigned -->|Add item| Cam
  Assigned -->|Finish scanning| Logs

  Logs --> Batch[Batch Detail]
  Logs --> Item
  Batch --> Item[Item Detail]
  Batch -->|Add items| Cam
  Batch -->|Discard| Logs
  Item -->|Fix now| FixCam[Camera, fix mode] --> Item
  Item -->|Re-assign| TagRe[Tag Assignment, reassign] --> Item

  Profile -->|Change password| ChangePw[Change password] --> Profile
  Profile -->|Log out| SignIn
```

Main flows and where each is specified:
1. **Sign in**: [authentication.md](authentication.md)
2. **Start a delivery**: [../01-session-setup.md](../01-session-setup.md)
3. **Capture each item**: [../02-item-capture.md](../02-item-capture.md), then **tag it**: [../03-qr-tagging.md](../03-qr-tagging.md); repeat, then Finish
4. **Sync and track**: [intake-logs.md](intake-logs.md), [batch-detail.md](batch-detail.md), [sync-and-status-model.md](sync-and-status-model.md)
5. **Fix returned items**: [item-detail.md](item-detail.md) → [capture §7.4](../02-item-capture.md#74-fix-mode-replace-a-flagged-photo-observed)

## Open questions (context)

| ID | Topic | Question (short) |
|---|---|---|
| Q-01.1 | Auth | Username (README) or work email with a fixed domain (design)? Same domain for everyone? |
| Q-01.2 | Auth | Lockout: server or device? When does it reset or unlock? |
| Q-01.3 | Auth | How does offline sign-in work, and for whom? |
| Q-01.4 | Auth | Is the manager 6-digit reset-code flow (logic only, no screen) in scope? |
| Q-01.5 | Auth | Reset link: deep link into the app or a web page? Expired-link behavior? |
| Q-01.6 | Auth | Change password: wrong current password? New = current allowed? |
| Q-01.7 | Auth | Session timeout / auto-lock on a shared device? |
| Q-01.8 | Auth | Any password rules beyond 8 characters and 1 number? |
| Q-01.9 | Auth | Stay signed in between launches, or sign in every time? |
| Q-02.1 | Dashboard | What do the "today" stats count: user, device or site? |
| Q-02.2 | Dashboard | Recent activity rule: one per status, or the 5 most recent? |
| Q-02.3 | Dashboard | Active batch definition and expiry; continue an uploaded batch? |
| Q-02.4 | Dashboard | Empty Recent activity state. |
| Q-02.5 | Navigation | Android system back behavior, especially camera, tag and Dashboard. |
| Q-02.6 | Navigation | Drawer count: Saved locally only, or also Syncing / In review? |
| Q-06.1 | Logs | Date picker / custom range for history? |
| Q-06.2 | Logs | Should Needs attention ignore the day filter? |
| Q-06.3 | Logs | Syncing and In review batches listed under "Not synced". |
| Q-06.4 | Logs | History retention and paging. |
| Q-06.5 | Logs | Meaning of the storage figures; low-storage warning. |
| Q-06.6 | Logs | Empty state for the Synced tab. |
| Q-06.7 | Logs | Default tab choice. |
| Q-06.8 | Logs | Show other users' batches? |
| Q-07.1 | Batch | How follow-up items reach CafeOps; allowed on Needs attention? |
| Q-07.2 | Batch | Real Contact manager channels and manager identity. |
| Q-07.3 | Batch | Failed-sync state: discard or retry? |
| Q-07.4 | Batch | Any action on a Rejected batch? |
| Q-07.5 | Batch | Multiple users' batches on one device. |
| Q-08.1 | Item | Confirmation for Remove item? |
| Q-08.2 | Item | Validate metadata edits; flag manual edits to the reviewer? |
| Q-08.3 | Item | Re-assign tag after upload (README says "later")? |
| Q-08.4 | Item | ✅ Resolved: Saved locally → In review → Approved by admin. |
| Q-08.5 | Item | Dispute a rejection? |
| Q-08.6 | Item | Photo tile 1 when there is no barcode photo. |
| Q-08.7 | Item | Lightbox: swipe between photos, retake? |
| Q-09.1 | Profile | Who syncs or sees unsynced data after logout? |
| Q-09.2 | Profile | Location tied to the device or the user? |
| Q-09.3 | Profile | Log out during a sync. |
| Q-09.4 | Profile | Block or harden logout with unsynced data? |
| Q-10.1 | Sync | ✅ Resolved: auto-sync on reconnect. Background sync with the app closed still open. |
| Q-10.2 | Sync | ✅ Resolved: out of scope (other part of the system). |
| Q-10.3 | Sync | Sync failure, retry and partial-failure UI. |
| Q-10.4 | Sync | Meaning and owner of the batch `review` status. |
| Q-10.5 | Sync | On-device retention of synced data and photos. |
| Q-10.6 | Sync | ✅ Resolved: In review until an admin approves. |
| Q-10.7 | Sync | ✅ Resolved: per-item upload. |
