# Dock Scanner

Mobile app for receiving staff at the loading dock. They use it to log inbound food and supply deliveries into **CafeOps**. Each item gets photographed, its data is read automatically, and a QR tag links the physical item to its digital record so reviewers can approve it.

## Purpose

- Replace paper or manual receiving logs with a guided capture flow on the phone.
- Collect consistent, review-ready evidence for every item: barcode, lot/expiry, packaging, ingredients, nutrition.
- Link each delivery to its invoice and PO so CafeOps can match invoices.
- Keep working at docks with poor connectivity. Data is cached locally and syncs when the device is back online.

## Users

Dock and receiving staff on Android phones, usually working one-handed, fast, and in mixed lighting.

## Main functionality

### 1. Sign in
- Username and password, with show/hide password and error handling.
- Reset password with a work email.
- Shows a notice when the device is offline.

### 2. Dashboard
- Online / "Offline · cached" status.
- Continue the active batch, or start a new one.
- "Needs attention" card showing flagged items that need a photo replaced or other fixes.
- Navigation drawer: Dashboard, Intake logs, Profile.

### 3. New delivery session (batch)
- Photograph the delivery invoice or ticket, including multi-page paperwork.
- Vendor, PO number, and delivery date are filled in from the invoice photo. Staff can edit them and get a prompt if the vendor doesn't match.
- Vendor and PO are required before scanning starts.

### 4. Guided camera scanner (5 steps per item)
1. GTIN / barcode
2. Lot & expiration
3. Packaging condition
4. Ingredients panel
5. Nutrition label

Each step includes:
- On-screen framing hints and live quality checks (sharpness, barcode detection, OCR readability, package edges).
- A review step after each capture, with retake.
- Flash and grid controls.
- Duplicate detection: if the product matches a previous scan, photos 3–5 can be reused.

### 5. QR tag assignment
- Stick a QR tag on the item and scan it to link it to the record.
- Handles conflicts when a tag is already assigned to another item.
- Confirmation screen, then scan the next item or finish the batch.
- Tags can be reassigned later from Item detail.

### 6. Intake logs
- Tabs: Unsynced, Needs attention, and history (filter by day / date picker).
- Search across batches and items.
- Force-sync all unsynced batches.

### 7. Batch detail
- Status badge: Saved locally, Syncing, In review, Approved, Partly approved, Needs attention, Rejected.
- Item list with per-item status.
- Discard an unsynced batch, or contact a manager about flagged or rejected batches.

### 8. Item detail
- Captured photos with a fullscreen lightbox.
- Extracted metadata (GTIN, lot, expiry, QR tag) that staff can edit.
- Reviewer flags (e.g. "Barcode is out of focus") with a one-tap replace-photo flow that sends the item back for re-review.
- Rejection reason (e.g. temperature or packaging issues).
- Remove item, reassign tag.

### 9. Profile
- User and account details, plus sign out.

## Item and batch lifecycle

Captured → **Saved locally** → **Syncing** → **In review** → **Approved** / **Needs attention** (fix & resubmit) / **Rejected**

## Prototype controls

Tweaks: dark mode, offline mode, and the action-required state. A screen-jump menu opens any screen directly (Sign in, Reset password, Dashboard, Drawer, Scanner, Tag assignment, and others).
