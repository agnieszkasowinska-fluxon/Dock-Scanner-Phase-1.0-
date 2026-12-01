# CafeOps Scanner (Dock Scanner prototype)

This is how to work on the Dock Scanner prototype. You shape the app on your computer, where all scanning is faked. Then you put it on your phone and test it at a real dock, and bring what you learn back to the computer.

The app itself is in [`app/`](app/). What the app does is written down in the spec, [`docs/spec/`](docs/spec/00-overview.md), and the spec is kept in step with every change (see [Keeping the spec up to date](#keeping-the-spec-up-to-date)).

## The loop

```
  1. Iterate on localhost  ──►  2. Ship to production  ──►  3. Test in real life
            ▲                                                        │
            └─────────────  4. Bring the feedback back  ◄────────────┘
```

| Step | Where | What you do | What makes it safe |
|---|---|---|---|
| 1. Iterate | Your computer, emulator in the browser | Design the flow, the logic and the interactions | Scanning is faked, so every case can be tried on demand |
| 2. Ship | Terminal, or ask Claude to "ship it" | One command: checks, build, deploy | Nothing goes live unless every check passes |
| 3. Test | Your phone, the installed app | Receive real deliveries with the real camera | The screen shows which build you're on |
| 4. Improve | Back on your computer | Turn what you saw into changes | The spec records what changed and why |

## 1. Iterate on localhost

Start the local environment from `app/`:

```bash
tool/dev.sh
```

Then open **http://127.0.0.1:5180/emulator.html**.

You'll see the app in a phone frame, with a control panel beside it. The camera is always simulated here, so you decide what it "sees":

- **Step 1 · Barcode**: pick a product, or type any GTIN, including one that isn't in the product list.
- **Step 2 · Lot and best by**: what the label reader finds.
- **Tag Assignment · QR tag**: the next tag the camera reads. Leave it empty for a random free tag.
- **Edge cases**: barcode not found, a blurry photo, low light, lot and date unreadable, tag already in use.
- **Device**: Pixel 8, iPhone 15, a small Android or a large iPhone.
- **Reset app data**: start over as if the app were freshly installed.

Your panel settings survive reloads, so you can repeat the same scenario as often as you need.

**Making changes.** Describe what you want to Claude in plain words. Code changes appear in the emulator within a second or two; if they don't, press `r` in the dev.sh terminal.

- **Visual changes** (a color, a label, spacing, layout) are made straight away.
- **Changes to how the app behaves** (a step, a rule, what's required, what happens on an error) come with a few questions from Claude first. This is how Claude makes sure it understands your intent, and how the spec stays correct. See [below](#keeping-the-spec-up-to-date).

## 2. Ship to production

When the local version does what you want, ask Claude to **"commit and ship"**, or run this from `app/`:

```bash
tool/ship.sh
```

Commit first, so the build on your phone is labelled with a commit you can find again. A build with uncommitted work is labelled `+changes`.

`ship.sh` runs five steps and stops at the first failure. Nothing is deployed unless steps 1–3 pass.

1. **Code checks and automated tests**: every flow rule that has a test.
2. **Release build**: labelled with the commit and the time, for example `fbe1ca5 Oct 28 10:32`.
3. **QA on the build, the way a phone uses it.** A headless browser with a fake camera films a printed barcode and checks that:
   - the app starts;
   - it starts offline;
   - step 1 reads the barcode with both the Android reader and the iPhone fallback reader;
   - a QR tag is read.
4. **Deploy to production**: https://dock-scanner.vercel.app.
5. **The same checks again on the live site**: it serves this build, every offline file downloads, and camera permission is allowed.

It takes about two minutes. Screenshots from the checks are saved in `app/build/qa/`.

- To check a build without deploying it, run `tool/ship.sh --no-deploy`.
- If a step fails, the message says which check failed. Production keeps the previous build.

## 3. Test in real life

1. **Open Dock Scanner from your phone's home screen.**
   - The first time, open https://dock-scanner.vercel.app and use **Add to Home Screen**.
   - On an iPhone, use Safari.
2. **Check the build label.** New receiving no longer shows it (removed 2026-10-30); use the ship output.
   - If it shows an older build, tap **Reload** on the "A new version is ready" notice.
   - If there's no notice, close the app completely and open it again.
3. **Receive real deliveries:**
   - real invoices;
   - real barcodes, lot stamps and QR tags;
   - real light, glare, gloves, and moving between pallets.

   Also try the paths the emulator fakes: a damaged barcode, an unreadable date, a tag that's already in use.
4. **Write down what happened.** For each finding, note:
   - **Build**: the label printed by ship.
   - **Where**: the screen and step, for example "Capture, step 2".
   - **What happened**, and a screenshot if you can.
   - **What you expected instead**, or what the dock worker needed.

   Whether something is a bug ("the date wasn't read") or a change of intent ("we should skip step 4 for produce") matters. Say which one you think it is.

Everything you record on the phone stays on the phone. Nothing is sent anywhere.

## 4. Bring the feedback back to localhost

1. Start `tool/dev.sh` again and open the emulator.
2. Give Claude your findings, one at a time or as a list, with the build label.
3. **Reproduce first.** Use the emulator panel to recreate what the phone showed, for example the same GTIN, the lot and date unreadable, or a tag in use. Seeing it locally confirms the problem and the fix.
   - If it only happens with a real camera (a barcode that won't read, glare), ask Claude to add the photo as a test fixture. From then on, every ship checks it.
4. Change, check in the emulator, and repeat until it's right.
5. **Ship again.** That closes the loop.

## Keeping the spec up to date

The spec in [`docs/spec/`](docs/spec/00-overview.md) is the written truth of what the app does. The prototype and the spec change together. Every change to how the app behaves updates the spec in the same commit, so the spec never falls behind the app.

### What changes the spec

| Kind of change | Example | Spec updated? |
|---|---|---|
| Visual only | Button color, spacing, layout, icon, animation | No. The spec describes behavior, not styling. |
| Wording | Renaming "Next step" to "Continue" | Yes, where the spec quotes that text |
| Behavior or logic | A new step, a different validation rule, an optional field made required, new back-button behavior, a new edge case | Yes, always, after Claude's questions |
| Something carries meaning | Red now means "blocked" rather than "warning" | Yes |

### How a logic change reaches the spec

1. **You describe the change.**
2. **Claude asks follow-up questions** until you both understand it the same way, for example:
   - What problem does this solve on the dock?
   - Which screens and steps does it apply to?
   - What happens when it fails, or the user goes back?
   - Does it conflict with an existing rule? Claude names the rule, for example R-C.21.
3. **Claude restates the change in a sentence or two** and you confirm it.
4. **Claude builds it and updates the spec in the same commit:**
   - The affected flow file gets its rules, states, sub-flows and edge cases updated:
     - [01 Session setup](docs/spec/01-session-setup.md)
     - [02 Capture](docs/spec/02-item-capture.md)
     - [03 Tagging](docs/spec/03-qr-tagging.md)
     - [04 Shared rules and data](docs/spec/04-shared-rules-and-data.md)
   - Your answers become **[decided]** rules. They are also logged with the date in the **Decisions** table in [00-overview](docs/spec/00-overview.md#decisions).
   - Small gaps Claude had to fill on its own are tagged **[inferred]** and listed in [04 §9](docs/spec/04-shared-rules-and-data.md#9-decisions-made-while-building-inferred). Review them at any time; each one is easy to change.
   - Anything still undecided goes under **Open questions** instead of being guessed.

### How to read the spec tags

- **[observed]**: taken from the original design.
- **[decided]**: confirmed by you. It wins over the design.
- **[decided, delegated]**: you asked Claude to decide. It counts as decided, but it's the easiest kind to revisit.
- **[inferred]**: Claude's assumption. Confirm or change it.
- **R-x.n** is a rule and **Q-x.n** an open question. The letter names the file: S setup, C capture, T tagging, X shared.

Because the app and the spec move together, you can open any commit and see both what the prototype did and why.

## Quick reference

Run these from `cafeops-scanner/app/`.

| I want to… | Command |
|---|---|
| Work locally with mocked scanning | `tool/dev.sh`, then http://127.0.0.1:5180/emulator.html |
| Reload after a change that didn't show up | Press `r` in the dev.sh terminal, or run `tool/reload.sh` (`--restart` to reset) |
| Check a build without deploying | `tool/ship.sh --no-deploy` |
| Ship to my phone | `tool/ship.sh` |
| Run only the automated tests | `flutter test` |

What you need once on this computer: Flutter, Node.js, ffmpeg and Google Chrome (all used by `ship.sh`), plus a Vercel login (`npx vercel login`).
