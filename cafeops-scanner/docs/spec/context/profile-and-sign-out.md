# Profile and sign out

Covers **Profile** and the **Log out** dialog (both variants). Change password is specified in [Auth §8](authentication.md#8-change-password-from-profile-observed).

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building.

## 1. Purpose and user goal

Lets staff confirm who is signed in on this shared device and where it is assigned, change their password, and sign out safely without losing unsynced work.

## 2. Entry points and navigation

| From | Trigger | Lands on | Tag |
|---|---|---|---|
| **Navigation drawer** | profile card | **Profile** | [observed] |
| **Navigation drawer** | Log out | **Log out** dialog, over the current screen | [observed] |

| From Profile | Goes to | Tag |
|---|---|---|
| Close (X) | previous screen, falling back to **Dashboard** | [observed] |
| Change password | **Change password** ([Auth](authentication.md)) | [observed] |
| Log out | **Log out** dialog | [observed] |

## 3. Profile content [observed]

- Header: avatar, full name, "<device name> · <role>" (e.g. "Dock Scanner #1 · Receiving").
- **Account**: Name, Email, Role, Device.
- **Location**: Campus, Building, Dock.
- **Security**: **Change password**, showing the date the password was last changed.
- Note: "Account and location are managed by your organization. Ask your manager to change them."
- **Log out** button (destructive style).

- **R-09.1** [observed] Every account and location field is read-only on the device.

## 4. Log out dialog [observed]

| Condition | Icon | Title | Body | Buttons |
|---|---|---|---|---|
| At least 1 Saved-locally batch | cloud_off (warning) | "Log out with unsynced data?" | "N batch(es) are not synced yet. Connect to the internet and sync first, then log out." | **Stay logged in**, **Log out** |
| Everything synced | logout | "Log out?" | "Everything is synced. You can log out safely." | **Cancel**, **Log out** |

## 5. Rules

- **R-09.2** [observed] Logging out is allowed even with unsynced batches. The warning is advisory.
- **R-09.3** [observed] Logging out:
  - closes the drawer and any open sheets;
  - returns to **Sign in** with the back stack cleared;
  - shows snackbar "Signed out.", plus " Unsynced batches stay on this device under your name." when unsynced batches exist.
- **R-09.4** [observed] Unsynced batches are kept on the device after logout and stay attributed to the user who captured them.
- **R-09.5** [inferred] Unsynced data from a signed-out user is still synced later (by the next sync on the device, or when that user signs in again). See Q-09.1.

## 6. Data

| Field | Type | Source |
|---|---|---|
| Full name, email, role | string | account (CafeOps) |
| Avatar | image | account [inferred] |
| Device name | string | device registration [inferred] |
| Campus, building, dock | string | device / account assignment [inferred] |
| Password last changed | date | account |
| Unsynced batch count | int | local |

## 7. Edge cases

- Logging out while offline with unsynced data: allowed. The data stays on the device. [observed]
- Logging out in the middle of a sync: not designed (Q-09.3).

## 8. Open questions

- **Q-09.1** After user A logs out with unsynced batches, who syncs them? Can user B on the same device see, sync or discard them?
- **Q-09.2** Are location (campus, building, dock) tied to the device or to the user?
- **Q-09.3** What happens if the user logs out while a sync is running?
- **Q-09.4** Should logging out with unsynced data need a stronger confirmation, or be blocked, given the risk of losing data?
