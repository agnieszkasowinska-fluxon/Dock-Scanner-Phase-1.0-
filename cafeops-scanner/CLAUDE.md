# CafeOps Scanner (Dock Scanner)

## Current scope

Build only the **core receiving loop**:
1. **Session setup**: `docs/spec/01-session-setup.md`
2. **Capture**: `docs/spec/02-item-capture.md`
3. **Tagging**: `docs/spec/03-qr-tagging.md`

Shared rules and the data model are in `docs/spec/04-shared-rules-and-data.md`. Where these flows touch screens that don't exist yet, follow its §2 Scope boundary.

`docs/spec/context/` describes the rest of the app (sign in, Dashboard, Intake Logs, Batch Detail, Item Detail, Profile, full status model). It is reference for later; don't build it unless asked. Fix mode and tag reassign are marked *deferred* in the core files.

## Functional spec

`docs/spec/` is the source of truth for app behavior: screens, flows, states, business rules and data. Start at `docs/spec/00-overview.md`.

- Implement behavior from the spec, not from the prototype's sample data or simulated logic. The overview lists what is excluded.
- **[decided]** rules come from the product owner and override the prototype.
- Rules tagged **[inferred]** and items under **Open questions** are not settled. Confirm them before building on them.
- When the design changes (Claude Design project `Dock Scanner.dc.html`, local copy in `design/`), update the affected spec files in the same change, including those in `context/`:
  - update the source date in `00-overview.md`;
  - keep the question tables (`00-overview.md` for the core files, `context/README.md` for context) in sync with the per-file lists.
- When a change to the prototype changes behavior, update the spec in the same commit. The procedure is in the next section.

## Changes to the prototype: confirm intent before changing logic

The person working on the prototype is the product owner. The goal is that you and they understand each requested change the same way, so the app and the spec stay correct.

**Sort each request first.**
- **Presentation only: do it with no questions.** This covers color, spacing, typography, icons, animation, layout, reordering elements on a screen, and removing an element that only displays something.
- **Changes logic: ask follow-up questions before writing code.** A request changes logic if it changes what the app *does*, for example:
  - steps, screens or the order of the flow;
  - what's required, optional, validated or blocked;
  - states and what triggers them;
  - what happens on back, cancel, error or offline;
  - what is stored, and how saved data and the resume draft are handled;
  - edge cases;
  - removing an element that starts an action (removing **Skip** removes a path, not just a button).
- **Not sure?** Ask one short question: should this change behavior, or only how it looks? A wording change is presentation, but update the spec wherever it quotes that text.

**How to ask.**
- Read the affected spec rules first. Don't ask what the spec already answers: cite the rule instead (for example "R-C.21 says…").
- Ask only the questions whose answers change what you build. Usually 1 to 4, through `AskUserQuestion`, with your recommended option first. Cover what's still unclear among:
  - **Intent:** what problem on the dock it solves. The answer often changes the right design.
  - **Scope:** which screens, steps and flows it applies to, and whether it also applies to skipped batches, resumed items, or the catalog and manual-entry paths.
  - **Paths:** what happens when it fails, when the user goes back or cancels, and with no network.
  - **Conflicts:** existing rules or **[decided]** decisions it contradicts. Name them by ID and ask which one wins.
  - **Data:** what is saved, and what happens to items and drafts already on the device.
- Ask follow-up rounds until nothing that affects behavior is ambiguous.
- Then restate the change in one or two sentences and get a yes before building.

**After the answers,** build the change and update the spec in the same commit:
- Update the affected flow file (`01`–`04`): rules, states, sub-flows, edge cases and the business-rule summary. Add new rules with the next free R-ID; never renumber.
- Tag the product owner's answers **[decided]**. Add a dated row for each to the Decisions table in `00-overview.md`.
- Tag gaps you filled on your own **[inferred]** and list them in `04` §9. Mention them in your reply so they can be confirmed.
- Put anything left unanswered under Open questions, in the file and in the overview table. Don't guess.
- If the change contradicts the design (`design/`), the spec wins. Note the difference in the rule.

The human-facing version of this workflow is in `README.md`.

## App (`app/`)

Flutter web app (Flutter 3.47, `material_ui` for Material widgets, Riverpod, IndexedDB via `idb_shim`), installable as a PWA. Material 3 Expressive tokens live in `lib/core/theme/`.

- Tests: `cd app && flutter test` (unit + widget flow tests with a fake camera).
- The simulated camera, its Demo controls (flask icon) and the emulator page are dev tools, not product behavior.

### Development loop: local → phone → local

1. **Local, all scanning mocked.** Run `app/tool/dev.sh`, then open http://127.0.0.1:5180/emulator.html.
   - The app runs in a phone frame. The camera is always simulated (`DOCK_SIM`).
   - The side panel sets what the camera "reads": barcode/GTIN, lot and best-by, the next QR tag. It also switches edge cases on and off: barcode not found, blurry capture, low light, OCR fails, tag in use.
   - The "Jump to" panel on the right opens New receiving, any of the 5 capture steps, or Tag Assignment, starting a demo batch if none is open. It highlights the screen showing.
   - Mock settings survive reloads. "Reset app data" clears IndexedDB.
   - To hot reload, press `r` in the dev.sh terminal or run `app/tool/reload.sh`. Use `--restart` for a hot restart, which is needed after changing `main()` or providers.
   - `web/emulator.html` is dev-only: `build_web.sh` deletes it from release builds.
2. **Ship to the phone.** Run `app/tool/ship.sh`. It stops at the first failure and deploys nothing unless every earlier check passed. The steps:
   1. `flutter analyze` and `flutter test`.
   2. Release build, stamped with `DOCK_BUILD` = commit, `+changes` if uncommitted, and the time.
   3. QA on the build:
      - `tool/qa/check_build.mjs` runs file, precache and size checks.
      - `tool/qa/smoke.mjs` runs headless Chrome with a fake camera filming `tool/qa/fixtures/`. It checks that the app starts, starts offline from the service worker, reads the barcode on step 1 with the built-in reader and with the iPhone fallback reader, and that the fallback reader decodes a QR tag.
   4. `vercel deploy --prod`.
   5. Live checks on https://dock-scanner.vercel.app (`tool/qa/check_live.mjs`, then the smoke test again).

   Screenshots go to `app/build/qa/`. `--no-deploy` runs steps 1–3 only.
3. **Test on the phone.** The build label under the New receiving form was removed on 2026-10-30; the stamp stays in the release build. When a newer build is live, the installed app shows "A new version is ready · Reload" as it comes back to the foreground; reopening the app also works.
4. **Back to local.** Reproduce what the phone showed with the emulator's mocks (a GTIN, OCR failing, a tag in use), fix it, and ship again. If something only shows with a real camera, add a fixture image to `tool/qa/fixtures/` and a scenario to `smoke.mjs`.

Other commands:
- Release build only: `app/tool/build_web.sh`. It runs the Flutter build and then generates the Workbox `sw.js`.
- Serve the release build locally: launch config `dock-scanner`, port 8080. Add `?sim=1` for the simulated camera. Desktop browsers use it by default; phones use the real camera.
- Deploy without checks: `app/tool/deploy.sh`, which deploys a preview; add `--prod` for production. Prefer `ship.sh`.
- `?qa=1` turns on the accessibility tree so automated QA can read the screen.
