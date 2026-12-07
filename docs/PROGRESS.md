# Progress

## Session Handover — 29/11/2026: DeckOut 2.3.0 released and on this Mac

### What was done
- `script-blocks` fast-forwarded into `main` and pushed (e4e1584..99770d7); v2.3.0 (script blocks, the weather,
  m1ddc 1.3.3, block 4 volume in a new N4 preset) published from bee285c and installed on this Mac (run line below).

### Gotchas
- A slow N4 looks like a broken build: at 12 Mbps every press is a babble error and a reset. Before any deck test
  check both decks' `USBSpeed` is 3 (`ioreg -p IOUSB -l -r -c IOUSBHostDevice`); fix: re-plug.
- Quitting DeckOut Dev leaves its agent running, and both agents draw both decks. Stop it with
  `"~/Applications/DeckOut Dev.app/Contents/MacOS/DeckOut" --unregister`.

### Environment state
- The signed DeckOut 2.3.0 runs the decks (run line below). DeckOut Dev removed (`make uninstall-dev`). Deleted
  29/11/2026 (owner's go): 2.2.0 and `~/.deckout-dev` from the Bin, the retired 1.0 plist and program
  (`~/Library/Application Support/StreamDeckController`), `~/.config/vsd.bak-2026-11-21`, `~/.config/vsd-dev`, the
  2.1.0 and 2.2.0 images in `build/`.
- Developer ID certificate expires 01/02/2027.
- From 07/12/2026 11:00 the N3 is unplugged on purpose, and the N4 runs alone on the LG monitor port (BL-042
  isolation run 1).

### Still open, recorded only here
- Plan 1 review minors: M1 `script:`/`shortcut:` killed at 30 s (owner's call); M6 `--show-lock-photo` ignores
  reloads; M10/M11 unverified (Mach service name not owned; `.zshrc` touching guarded folders).
- Volume tile "0%" on outputs without volume control; ordinary knobs skip the lock recheck (≤5 s); a deck
  reconnecting at the lock screen shows its layout ≤5 s; an unplug mid-redraw logs up to 15 warnings.

### What's next
1. BL-042 isolation runs: the N4 alone (from 07/12/2026), then the N4 straight into the Mac. Second Mac
   (macOS 26), macOS 27 call.

## Current Status
DeckOut 2.3.0 (Developer ID signed, notarised, released 29/11/2026; 2.2.0 and 2.1.0 on 26/11/2026, 2.0.0 on
21/11/2026) drives the TreasLin N3 and the MiraBox N4 from `/Applications` through its own agent, with its settings in
`~/.deckout`; DeckOut Dev and the 1.0 hand install are removed. Tested on macOS 15
on this Mac; the owner's second Mac (macOS 26) is next.
29/11/2026 — Release 2.3.0 from bee285c (`script-blocks` fast-forwarded into `main`): `swift test` 294/294, watched; `make app` and `make app VARIANT=release` OK; `make signed VARIANT=release` (build 261129.211640), T-193 OK on the Developer ID build, `spctl` "Unnotarized Developer ID" before notarising; `make notarize` Accepted, stapled, `source=Notarized Developer ID`, sha256 d82086f2…; v2.3.0 published (no candidate), downloaded back with `gh`: same sha256, accepted with a quarantine flag set by hand; GitHub's README shows 2.3.0. This Mac: 2.2.0 (agent stopped) to the Bin, the downloaded image's app copied in (hand-set flag removed first), opened: the app registered the agent itself, which came up at 21:18:19 from `/Applications` (build 261129.211640, runs 1), copied `weather.10m.sh` into `~/.deckout/blocks/` and drew 14 of 14 on the N4. Owner, after: the N3 drawn on 2.3.0, a keyboard-shortcut key works (Accessibility kept), New Preset on the N4 gives the baseline, a weather block in their own setup.
29/11/2026 — Script blocks on `script-blocks` (b275688..0026e31, not merged, not released): `swift test` 294/294, watched twice (292, 293 before the last fixes); deck check with the owner on DeckOut Dev: the weather script copied in at start, London days (three cards like mock A), London °F, Istanbul hours, no city → test card, Hello (text), Flaky grey after its flag then the test card after a restart, a tap opening BBC Weather, the settings form; `weather.10m.sh "Paris, US"` live → Paris, Texas (4717560). DeckOut Dev removed afterwards (its window crashed once on the deleted bundle: the quit missed it).
26/11/2026 — m1ddc 1.3.3 (BL-040) on `main` (not released): `make app` (build 261126.231411) built it with `-Werror`, T-107 OK; `swift test` 268/268, watched; LG pair at 85 %, back-to-back brightness reads: 1.3.3 599 of 600 right, none wrong, 1 failed with "Could not find a suitable external display." (exit 1; that lookup is 1.3.1's code, unchanged), the installed patched 1.3.1 400 of 400 right; `get input-alt` "no valid reply" (exit 1). Not checked: the About tab on screen.
26/11/2026 — N4 baseline gains block 4 volume, on `main` (not built, not released): `swift test` 268/268, watched; T-211 and T-220 failed first (block 4 empty), T-220's first edit moved to block 3 (block 4 is now the baseline's).
26/11/2026 — 2.2.0 on this Mac (owner, from the download): Finder's Replace refused while the 2.1.0 agent ran ("DeckOut.app is in use"; a kill would be undone by `KeepAlive`); Stop and Remove, Replace, open, Start Again: the agent came up at 20:40:25 from `/Applications` (runs 1) and drew 14 of 14 and 6 of 6; the first save (a swipe) kept `config.json.before-2.2` (10,130 bytes, the 18:46 file), and the new file equals it with the deck-level knobs moved into every preset (checked by a script); swipes switch Default ↔ Server. On the way, Spotlight opened DeckOut Dev and its sample read as "configs gone"; DeckOut Dev then removed. Not checked: New Preset in the real app; Accessibility after the re-register.
26/11/2026 — Release 2.2.0 from 7052845 (`knob-lists` fast-forwarded into `main`): `swift test` 268/268, watched; `make app` and `make app VARIANT=release` OK; `make signed VARIANT=release` (build 261126.203128), T-193 OK on the Developer ID build, `spctl` "Unnotarized Developer ID" before notarising; `make notarize` Accepted, stapled, `source=Notarized Developer ID`, sha256 88bc431a…; v2.2.0 published (no candidate), downloaded back with `gh`: same sha256, accepted with a quarantine flag set by hand. Not run: the install on this Mac (owner), the update across builds (BL-039), New Preset in the real app.
26/11/2026 — New-preset baseline on `knob-lists`: `swift test` 268/268 (new T-220; T-211 rewritten), watched; both failed first (knob 1's volume and ZR7 came over into a new preset; a fresh N4's Default was blank). T-128 and T-157 assumed a blank block 2 in a fresh N4: their setup moved (block 3; an N4 already in the file), their checks unchanged. Not run: New Preset in the real app.
26/11/2026 — Knob lists on `knob-lists` (c766780..533491a): `swift test` 265/265 (242 + new T-195–T-217), watched; each new behaviour test failed first (T-201 on the missing copy, T-215 on the missing block image, T-217 on no push after a reload, the rest on the missing API); `make app` (build 261126.174339) passed T-107. Review fixes (2540305): `swift test` 267/267 (new T-218, T-219, both failed first: the deck jumped back to item 3, the item editor kept its identity). Not run: DeckOut Dev on the decks (Task 9).
26/11/2026 — Release 2.1.0 from da7f66b: `swift test` 242/242, watched; `make app` and `make app VARIANT=release` OK; `make signed VARIANT=release` (build 261126.124509), T-193 OK on the Developer ID build, `spctl` "Unnotarized Developer ID" before notarising; `make notarize` Accepted, stapled, `source=Notarized Developer ID`, sha256 cc4c07ac…; v2.1.0 published (no candidate), downloaded back: same sha256, accepted with the quarantine flag set. This Mac: dry run first (13 paths under `/.config/vsd/`, 22 image paths, none missing), then `~/.config/vsd` → `~/.deckout`, paths rewritten (0 `vsd` left, all 22 present, 0600), `/Applications/DeckOut.app` replaced from the image while the 2.0.0 agent ran (same designated requirement), app opened: the agent restarted on 2.1.0 about a second later (launchd runs 1 → 2, last exit 0, the same pid 2 minutes on), read `~/.deckout` and drew 6 of 6 and 14 of 14 with the lock photo from the new folder; BTM showed the item "enabled, allowed". AMFI's "Constraint not matched" logged at the same second is unrelated (15 times in 3 hours, before and after). Owner, after: "all working as intended".
26/11/2026 — Settings folder `~/.deckout`, per-DeckOut reload name, 1.0 names, on `main`: `swift test` 242/242 (new T-194), watched; T-194, T-095, T-097 and T-073 failed first against stubs keeping the old names; no `~/.deckout` or `~/.deckout-dev` appeared during the run; `make app` (build 261126.070211) passed T-107, its `DeckOutAgent --post-reload` posted `io.github.okoker.deckout.dev.agent.reload` (the bare `.build` binary: `io.github.okoker.deckout.reload`), and `strings` finds no `streamdeck` or `config/vsd` in the agent; the "stopped" screen's snapshot reads "~/.deckout". Not run: DeckOut Dev installed (the decks stayed on 2.0.0).
20/11/2026 — Pushed d215e87..ffc7631 (BL-031, BL-022, BL-015, BL-007, BL-018 + BL-023); `make install-dev` (build 261120.165253) after backing up `~/.config/vsd-dev` to `~/.config/vsd-dev.bak-2026-11-20`; one `--snapshot` run: "removed 31 unused icon files", exactly the 31 a separate grep over the backup predicted (4 named by the config kept, `config.json` unchanged, nothing else touched); KI-008 on the restart, registered again; the agent drew 14 of 14 and 6 of 6 with no warnings; window "Deck controller running", the N3's six icons drawn. Not checked yet: the clicks for BL-031, BL-022, BL-015, BL-007 (owner).
20/11/2026 — BL-018 + BL-023 on `main`: `swift test` 237/237 (new T-186–T-188), watched; T-186 and T-188 failed first against do-nothing stubs; with the code in, each of six guards taken out in turn failed a test (config check, unreadable file, links, subfolders, undo history, once per run), sources restored byte for byte. Not installed; not checked: the start-up log line and the icons folder after a real launch (owner). Phase 7 must rewrite `vsd-dev` paths (Release gotchas).
20/11/2026 — BL-007 on `main`: `swift test` 234/234 (new T-185), watched; T-185 failed first (the N3's JPEG of a 2:1 icon filled 72 × 73, the square), and again with the old drawing put back after the fix. Square icons draw as before (a square fitted in a square is the same square). Not installed; not checked: a non-square icon on the real N3 (owner).
20/11/2026 — BL-015 on `main`: `swift test` 233/233 (new T-183, T-184), watched; both failed first (Undo / Redo always on, the first Allow… watch still running after a second click). Scratch probe (not in the repo): macOS posts begin-editing at a field's first keystroke, none on focus alone, end-editing on leaving. BL-019 and BL-015's slider pause → KI-012 (owner). Not installed; not checked: the greyed menu items and ⌘Z on typing in the real app (owner).
20/11/2026 — BL-022 on `main`: `swift test` 231/231 (new T-181, T-182), watched; T-181 failed first (choosing Library wrote a star tile at once), T-182 failed first (Bold picked nothing); T-181's popover check failed with the fix's `choosingSymbol` line removed (a check on the segment's selection didn't, and was replaced). Not installed; not checked: Library, Bold / Fill and closing the popover in the real window (owner).
20/11/2026 — BL-031 on `main`: `swift test` 229/229 (new T-179, T-180), watched; T-179 failed first (⌘Z in a sheet undid the deck change behind it, ⇧⌘Z redid it), T-180 failed first with the window's state moved to the model but still hung on the editor (no window while no editor showed). BL-008 → KI-011 (owner). Not installed; not checked: ⌘Z in the real command window and a preset sheet, New Preset… still opening (owner).
20/11/2026 — BL-016 and BL-025 on `main`: `swift test` 227/227 (new T-178), watched; T-178 failed first (2 loads of an unreadable preview photo per draw, after moving the choice into `LockPhoto.slicesToDraw` unchanged); BL-025 changes no behaviour (same search, one copy). Not installed.
20/11/2026 — BL-017 on `main`: `swift test` 226/226 (new T-177; T-136 unchanged), watched; T-177 failed first (a replaced photo was decoded 1 time of 3). Not installed; not checked: a replaced photo in the real photo mode (owner).
20/11/2026 — BL-012 on `main`: `swift test` 225/225 (new T-176; T-131 follows the new answer: nil when done), watched; T-176 failed first (it didn't build: nothing said why). Installed with BL-014's list part (build 261120.135333): the agent restarted on it and drew 14 of 14 and 6 of 6; the `--snapshot` run quit early (not crashed), not rerun. Not checked: the message on screen, a new Shortcut in the picker (owner).
20/11/2026 — BL-014 (Shortcut list part) on `main`: `swift test` 224/224 (new T-175), watched; T-175 failed first (the list came back the same after DeckOut came to the front and after a second picker). Not installed yet; not checked: a Shortcut made in the Shortcuts app showing up in the real picker (owner).
20/11/2026 — BL-024 on `main`: `make app VARIANT=release` failed first at the new bundle check ("the release app carries the debug switches (--show-old-controller found)"), passes after (0 in the release binary, 1 in the dev one); `make app` (dev) OK; `swift test` 222/222, watched. Not installed: the debug build behaves as before.
20/11/2026 — UAT fixes on `main` (toolbar, About licences): `swift test` 222/222 (new T-174), watched; T-174 failed first (a licence line measured 506 pt for 464); `make install-dev` (build 261120.132255), one `--snapshot` run: "toolbar menu off, display mode 2, window 540 pt high" (540 before too), the toolbar items' middles on the window buttons' row (25.5 pt; 19.5–21 under Icon and Text), KI-008 on the restart, registered again, drew 14 of 14 and 6 of 6. Owner: licences read well; not checked: the owner's look at the Icon Only toolbar.
19/11/2026 — DeckOut plan 1 on `deckout-1-background`: `swift test` 95/95 (new T-061–T-094); device session with the owner: volume ±5, app/url/open/Shortcut keys, play/pause (QuickTime), preset switch, framed lock photo, blank start without config; log: shell environment resolved (arp-scan via /opt/homebrew/bin), 10 SIGHUPs → 1 reload (75 ms). Not met: reload under 50 ms; next/previous track unverified.
19/11/2026 — DeckOut plan 2 on `deckout-2-app-shell`: `swift test` 127/127 (new T-095–T-118), watched; `scripts/check-bundle.sh` on both variants; two test sessions on this Mac without the owner (registration, foreign client refused, update restart, both decks drawn in the real window via `--snapshot`); plug / unplug and key presses not checked (owner, at UAT).

## Active Work
- Phase 7 close-out: the second-Mac install (macOS 26), then the README's tested versions. Backlog: `docs/BACKLOG.md`.

## Completed

### 29/11/2026 — DeckOut 2.3.0: an N4 strip block can show a script's output; the weather is the first, with a form for city, days or hours, °C or °F
- **Reference:** `docs/design/script_blocks.md` (✅ BUILT), `docs/reference/n4.md` (Script blocks), `docs/reference/app.md`
  (Editing), README (The weather, and blocks of your own); plan `docs/superpowers/plans/2026-11-29-script-blocks-weather.md`
  (gitignored); T-221–T-246; BL-029 (done); release v2.3.0.
- **For a person:** in a strip block's Shows menu, Weather: City, Days/Hours, Celsius/Fahrenheit. Three blue cards like
  the mock (today and the next two days' highs, or now and the next two hours); grey when offline after a good
  reading; a TV test card when it never worked; a tap opens the city's BBC Weather page. Several blocks, several cities.
  Anyone can add a script to `~/.deckout/blocks/` (`name.10m.sh`, settings as `$1`, line 2 lists them for the form).
  DeckOut itself still only pings; the weather script asks open-meteo.com every 10 minutes. 2.2.0 can't read a config
  with a script block (README Updating says what to do before going back).
- **Decision (owner, 29/11/2026):** scripts, not weather built into the app (BL-029); weather ships as the first script
  and the example to copy, kept simple; settings stored as one comma-separated string, entered through a form (radio
  buttons for the choices); no city name on the cards (mock A); always the BBC city page (small towns: set your own
  Tap); grey for offline. (CL calls:) scripts run in the agent's working folder, not `blocks/`; shipped scripts are
  replaced only by a higher `# version:`; a tap that can't run counts as no tap.
- **Decision (owner, 29/11/2026, release):** "merge … push … the full release spiel (signing ok) … replace local
  copy": 2.3.0 (a block type 2.2.0 refuses), published without a candidate; this Mac replaced from the download.
- **Checked:** the two 29/11 run lines above: the build, then the release and this Mac. Built in 8 reviewed tasks by
  subagents; an opus whole-branch review ("with fixes": no critical) and one fix wave; a Task 3 agent's `git stash`
  popped an old stash into the tree, cleaned up at the owner's word (the stash kept).

### 26/11/2026 — DeckOut carries m1ddc 1.3.3 as released; its read fix is upstream now, so no patch of our own
- **Reference:** `Vendor/m1ddc/README.md`, `docs/REQUIREMENTS.md` (Known DDC/CI quirks; Dependency),
  `docs/reference/app.md` (Settings: m1ddc), README (License); waydabber/m1ddc#81 (DeckOut's fix, in 1.3.3), #83;
  BL-040.
- **For a person:** monitors behave as before: the 50 ms wait, the reply check and the retries DeckOut patched into
  1.3.1 are in m1ddc itself since 1.3.3. Settings → About says "m1ddc 1.3.3", not "(patched)"; the README and
  `SECURITY.md` no longer mention a patch. A hand install's Homebrew m1ddc (1.3.3 since 21/11/2026) reads as
  reliably as the app's own. Released in 2.3.0.
- **Decision (owner, 26/11/2026):** 1.3.3 now, rather than waiting for #83 (an LG 27UP85NP-W, whose every read 1.3.3
  rejects; open upstream) or carrying #83 as our own patch: the patched 1.3.1 rejects that monitor the same way, and
  no DeckOut user is known to have one, so no backlog line. Committed and pushed, no release.
- **Checked:** run line above. The tag's tarball matches Homebrew's sha256; the vendored files match the tag byte for
  byte. Scan: the new `avservice.m` (`display list all`, `serial=`; DeckOut uses neither) reads the IORegistry and
  EDIDs; output to stdout only, no network, processes or files. DeckOut's three commands run through code 1.3.3 left
  as it was, apart from the read check. One difference from the patch: "unsupported VCP code" exits 1 at once
  (0.15 s, was 0.58 s); DeckOut reads only brightness.

### 26/11/2026 — DeckOut 2.2.0: an N4 knob can pick from a list of sites or apps; every preset has its own knobs
- **Reference:** `docs/design/knob_lists.md`, `docs/REQUIREMENTS.md` (Structure; Knobs; Saving; Daemon Behaviour;
  Lock Behaviour), `docs/reference/n4.md` (Config; Knob lists), `docs/reference/app.md` (Editing: Knob lists; Presets),
  README; plan `docs/superpowers/plans/2026-11-26-deckout-knob-lists.md` (gitignored); T-195–T-220; release v2.2.0; BL-035 (fixed),
  website icons by hand (fetching them dropped 30/11/2026).
- **For a person:** in DeckOut, a knob's Turn can be "Pick from a list": websites, apps, anything a key can do, each
  with its own icon. Turning the knob steps through them and the strip block above it shows the pick; pressing the
  knob or tapping the block opens it. Nothing while the Mac is locked. Knobs now belong to each preset: an existing
  setup's knobs are copied into every preset, so nothing changes until edited; a new N4 preset (and a brand-new N4's
  first) starts the same every time: knob 2 monitor brightness, knob 4 volume, block 1 latency, block 2 CPU / memory
  (tap: Activity Monitor), the rest empty (on `main` since: block 4 volume); an existing file is never changed. Duplicate copies all. The first save keeps `config.json.before-2.2` for going back.
- **Decision (owner, 26/11/2026):** knobs per preset, each preset owning all its knobs (not a deck default with
  overrides); the list lives on the knob, the block above only shows it; icons by hand (fetching them dropped 30/11/2026);
  going back to 2.1.0 with an N4-only file loses its knobs (accepted: one other user); the deck keeps its own pick
  while a list is edited. After the deck check: New Preset on the N4 gives a fixed baseline with nothing personal
  (ZR7 and the network script stay in the owner's file), not the live preset's built-in knobs, which would carry a knob
  set for one preset (like the sample's knob 1 on volume, read as interference) into every new one; a fresh install never overwrites a config. (CL calls:) the pick lives in memory per preset, wraps both ways; a reload repeats it to
  the app (T-217).
- **Decision (owner, 26/11/2026, release):** 2.2.0, not 2.1.1: the file format changes, and the `.before-2.2` copy
  and the notes say 2.2; published without a candidate; the owner updates this Mac.
- **Checked:** run line above; the window drawn against the owner-approved mock (T-195, T-216). A fresh opus review of
  the branch: no critical or important code issues; two minors re-graded important and fixed test-first (T-218,
  T-219); the other minors are BL-043. On the deck: the handover above. Not checked: lock / unlock with a list knob,
  the N3 big knob, New Preset in the real app.

### 26/11/2026 — DeckOut 2.1.0 keeps its settings in `~/.deckout`; 1.0's names are gone where nothing needs them
- **Reference:** `docs/reference/app.md` (variants table; First run and removal), `docs/REQUIREMENTS.md`
  (Configuration; reload), README (Updating, Removing, Coming from 1.0, History); T-194 (T-073, T-095, T-097 changed);
  release v2.1.0; BL-039 narrowed to the certificate switch, KI-008 (signed update).
- **For a person:** DeckOut 2.1.0 reads and writes `~/.deckout` (DeckOut Dev: `~/.deckout-dev`), named
  after the app, and Settings and the "stopped" screen say so. It doesn't read `~/.config/vsd`: a Mac coming from 1.0
  or 2.0.0 starts with an empty setup. Updating from 2.0.0 by replacing the app and opening it once restarts the
  agent on the new build at once. `DeckOutAgent --post-reload` reloads only its own DeckOut (DeckOut Dev's used
  to reload DeckOut too). Crash reports name `deckout.*` queues; the README's photos are `deck-n3.jpg` / `deck-n4.jpg`.
- **Decision (owner, 26/11/2026):** `~/.deckout`, not `~/.config/deckout`; no migration, nothing for other installs:
  the owner's setup is moved once, by hand, when this build replaces 2.0.0. `com.streamdeck.controller` stays (how
  DeckOut finds 1.0) and so do the history mentions; where an old name stays, a comment says the app was renamed.
  (CL calls:) the folder name lives only in `AppIdentity` (the app's messages and the hand-install fallback derive
  from it); a hand install's reload name is `io.github.okoker.deckout.reload`.
- **Decision (owner, 26/11/2026, release):** "build and replace everywhere": this Mac and GitHub Releases, signed
  and notarised at the owner's word; 2.1.0, as the settings location changes.
- **Checked:** the two 26/11 run lines above: the build, then the release and this Mac's update.

## History
Older work: `old_progress/README.md`.
