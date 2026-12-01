# Authentication

Covers **Splash**, **Sign in** and the auth sub-views: **Reset password**, **Check your email**, **Create a new password**, **Create your password** and **Change password**.

Tags: **[observed]** = visible in the design. **[inferred]** = assumption; confirm before building.

## 1. Purpose and user goal

Dock staff sign in to a shared receiving phone with an account their manager created. Staff can recover a forgotten password themselves. They must replace a temporary password on first sign-in.

## 2. Entry points and navigation

| From | Trigger | Lands on |
|---|---|---|
| App launch | — | **Splash**, then **Sign in** [observed] |
| **Profile** | Log out (confirmed) | **Sign in** [observed] |
| **Profile** › Security | Change password | **Change password** [observed] |
| Reset email | Link in the email | **Create a new password** [observed]. Deep link vs. web page: Q-01.5. |

| From | Action | Goes to |
|---|---|---|
| **Sign in** | Sign in succeeds | **Dashboard**. Back history cleared. [observed] |
| **Sign in** | Sign in with a temporary password | **Create your password** [observed] |
| **Sign in** | Forgot password? | **Reset password** [observed] |
| **Reset password** | Send reset link | **Check your email** [observed] |
| **Check your email** | Back | **Reset password** [observed] |
| **Create a new password** | Save password | **Sign in** [observed] |
| **Create your password** | Save and continue | **Dashboard** [observed] |
| **Create your password** | Back | **Sign in** with the password cleared [observed] |
| **Change password** | Change password / Back | the previous screen, falling back to **Profile** [observed] |
| Any sub-view not listed | Back | **Sign in** [observed] |

## 3. Splash

- **R-01.1** [observed] On launch the app shows the CafeOps logo, which then hands over to **Sign in**.
- **R-01.2** [inferred] The splash shows no loading or session-restore logic. Every launch goes to Sign in. See Q-01.9.

## 4. Sign in

### 4.1 Content [observed]

- Title "CafeOps". Subtitle "Sign in to Dock Scanner #1", which uses the device name.
- **Work email** field, with the fixed domain suffix `@rewspartners.com` shown after the input.
- **Password** field with a show/hide (eye) toggle.
- Offline notice, only while offline: "Offline. You can sign in if you've used this device before."
- **Sign in** (primary) and **Forgot password?** (text button).
- Footer: "Accounts are created by your manager. By signing in, you agree to our Terms of Service and Privacy Policy." Both links open in the external browser.

### 4.2 States

| State | Behavior | Tag |
|---|---|---|
| Default | Fields empty. Sign in enabled. | [observed] |
| Validation error | Both fields show an error with "Enter your email and password."; the email field only if it's empty. | [observed] |
| Loading | Button reads "Signing in…" and is disabled. Fields are not editable. | [observed] |
| Wrong credentials | Password field shows "Wrong email or password. N tries left." ("1 try left" when singular). | [observed] |
| Locked | After 5 failed tries: "Too many tries. Wait 5 minutes or ask your manager." Button reads "Locked · try in 5 min" and is disabled. | [observed] |
| Offline | The offline notice shows. Sign in stays enabled. | [observed] |
| Success | Go to **Dashboard**. Success snackbar "Signed in as <Full name>." | [observed] |

### 4.3 Interactions

| Control | Action | Conditions |
|---|---|---|
| Work email | Type the local part. Anything from `@` onward is dropped, whitespace is removed, and input is lowercased. | [observed] |
| Password | Type the password. Typing in either field clears the current error. | [observed] |
| Eye toggle | Shows or hides the password. Resets to hidden when switching views. | [observed] |
| Keyboard Next/Done | Email → Password → submit. | [observed] |
| Sign in | Validate, then authenticate. | Disabled while loading or locked. [observed] |
| Forgot password? | Opens **Reset password** with the email prefilled from the Work email field. | [observed] |
| Terms of Service / Privacy Policy | Open in the browser. | [observed] |

### 4.4 Rules

- **R-01.3** [observed] Both fields are required before a sign-in attempt.
- **R-01.4** [observed] Each failed attempt increments a counter. At 5 failures, sign-in is locked.
- **R-01.5** [inferred] The lock lasts 5 minutes, then the counter resets. The copy says "try in 5 min", but the prototype never unlocks. See Q-01.2.
- **R-01.6** [observed] A successful sign-in clears both fields and resets the counter.
- **R-01.7** [observed] Signing in with a temporary password goes to **Create your password** instead of the Dashboard.
- **R-01.8** [inferred] Offline sign-in is only possible for users who have signed in on this device before, checked against cached credentials. See Q-01.3.

## 5. Reset password flow

### 5.1 Reset password view [observed]

- Title "Reset password". Body: "Enter your work email. We'll send you a link to create a new password."
- **Work email** field, with the same domain suffix and input rules as Sign in.
- **Send reset link** (primary). While sending: "Sending…", disabled.
- Offline: the notice "You're offline. Connect to the internet to reset your password." shows and the button is disabled.

| Rule | Tag |
|---|---|
| **R-01.9** The email local part must contain only letters, digits, `.`, `_` or `-`. Otherwise show "Enter your work email." | [observed] |
| **R-01.10** On success, go to **Check your email** with snackbar "Reset link sent." The resend cooldown starts. | [observed] |

### 5.2 Check your email view [observed]

- Title "Check your email". Body: "We sent a reset link to the address below. It expires in 30 minutes."
- Shows the full address (`local@rewspartners.com`).
- **Open email app**: opens the device's email app.
- **Resend link**: disabled during a 30-second countdown, labelled "Resend link in N s". Afterwards it reads "Resend link". Tapping it restarts the countdown and shows snackbar "Reset link sent again."

### 5.3 Create a new password view (from the reset link) [observed]

- Title "Create a new password". Body: "Use it next time you sign in."
- Fields: **New password**, **Confirm password**. The eye toggle is shared by both fields.
- A live rules checklist (see §7).
- **Save password**. While saving: "Saving…".
- Success: go to **Sign in** with the email prefilled and the password empty. Snackbar "Password reset. Sign in with your new password."

## 6. First sign-in: Create your password [observed]

- Title "Create your password". Body: "You signed in with a temporary password. Set your own to continue."
- Fields: **New password**, **Confirm password**. Same rules checklist (§7).
- **Save and continue**. While saving: "Saving…".
- Success: go to **Dashboard**. Snackbar "Password set. Welcome, <First name>."
- Back: returns to **Sign in** and clears the password field.

## 7. Password rules (all password-creation views) [observed]

Rules checklist, re-evaluated as the user types. A check icon means met; an empty circle means not met.
1. At least 8 characters
2. At least 1 number
3. Passwords match (confirm is not empty and equals new)

On submit, show the first unmet rule as an error:
- "Password needs at least 8 characters."
- "Password needs at least 1 number."
- "Passwords don't match."

## 8. Change password (from Profile) [observed]

- Title "Change password". Body: "Enter your current password, then create a new one."
- Fields: **Current password**, **New password**, **Confirm password**.
- **R-01.11** [observed] Current password is required: "Enter your current password." After that, the §7 rules apply.
- **Change password** button. While saving: "Saving…".
- Success: go back (fallback **Profile**). Snackbar "Password changed."
- Profile shows the date the password was last changed (for example "Sep 28").

## 9. Data

| Field | Type | Required | Source |
|---|---|---|---|
| Work email (local part) | string, lowercase, no spaces, `[a-z0-9._-]` | yes | user input |
| Email domain | constant `rewspartners.com` | — | org config [inferred] |
| Password | string | yes | user input |
| Failed attempts | int, 0–5 | — | system |
| Lockout until | timestamp | — | system [inferred] |
| Temporary-password flag | bool | — | account (set by manager) [inferred] |
| Reset link expiry | 30 min | — | system [observed copy] |
| Resend cooldown | 30 s | — | system [observed] |
| Device name | string, e.g. "Dock Scanner #1" | — | device config [inferred] |

## 10. Edge cases

- The user types a full email (`alex.miller@rewspartners.com`): the domain part is stripped. [observed]
- The user is locked out and taps Forgot password?: allowed, since that button is never disabled. [observed]
- Going offline while on Reset password: the button disables right away. [observed]
- Resend tapped repeatedly: blocked by the cooldown. [observed]

## 11. Open questions

- **Q-01.1** The README says "username". The design uses **Work email** with a fixed `@rewspartners.com` suffix. Is the domain the same for every user and site?
- **Q-01.2** Is the 5-try lockout enforced by the server per account, or locally per device? When does it reset, and does the screen unlock by itself after 5 minutes?
- **Q-01.3** How does offline sign-in work? Which users qualify ("used this device before"), and how long does cached access last?
- **Q-01.4** The prototype's logic contains a second reset path (username plus a 6-digit code from a manager, with "Call or message your manager" steps and a "This code has expired" error), but no screen shows it. Is it in scope?
- **Q-01.5** Does the reset link open the app (deep link) or a web page? What is shown when an expired link is opened?
- **Q-01.6** Change password: behavior for a wrong current password isn't designed. Can the new password equal the current one?
- **Q-01.7** Session timeout / auto-lock on an idle shared device: the prototype has a placeholder but no design. Is it required, and after how long?
- **Q-01.8** Are there password rules beyond 8 characters and 1 number (letters, reuse history, expiry)?
- **Q-01.9** Does a returning user stay signed in between app launches, or must everyone sign in each time (shared device)?
