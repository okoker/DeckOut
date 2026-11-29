# 17 — DeckOut 2.0.0 release (21/11/2026)

Moved from PROGRESS.md on 29/11/2026.

### 21/11/2026 — DeckOut 2.0.0 is out: one signed, notarised download, and the owner's decks run on it
- **Reference:** `docs/reference/app.md` (Signing and release; Debug builds), `README.md`; plan
  `docs/superpowers/plans/2026-11-21-deckout-phase-7-release.md`; T-193; BL-039; KI-015–KI-017.
- **For a person:** a friend downloads `DeckOut-2.0.0.dmg` from GitHub Releases, drags DeckOut to Applications and
  opens it with only macOS's usual "downloaded from the internet" question. The README explains installing,
  permissions (Accessibility, not Input Monitoring as 1.0 said), coming from 1.0, updating and removing. Keys that
  drive other apps through `osascript` still work under the signed build: macOS asks once per app.
- **Decision (owner, 21/11/2026):** a disk image, not a zip; candidates as public pre-releases; test on macOS 15 and
  26, then release ("dont overcomplicate a pet project"), publishing before the 26 install; DeckOut Dev removed
  everywhere, back only for a dev session; the signed update test waits for the first release that changes the
  agent (BL-039: builds of the same code give an identical agent); rollback copies kept a week.
- **Checked:** run line above. A fresh opus review of the signing targets: two important fixes made test-first
  (`uninstall-dev` with the agent still registered; T-193 passing any team's signature), two minors fixed at the
  owner's word, the rest in the ledger. Seen on the decks: after Stop and Remove the N3 keeps its last pictures
  (KI-015); the downloaded agent plist carries the quarantine flag (KI-016, macOS 27).

## Run lines
21/11/2026 — Phase 7 release on `main`: `make signed VARIANT=release` at ad0cc56 (build 261121.185529), T-193 passing on the real Developer ID build; `make notarize` Accepted in under a minute (HTTP 403 before, until the company team's new agreement was accepted), stapled, `source=Notarized Developer ID`; v2.0.0-rc.1, then v2.0.0 published (sha256 fba1b450…, downloaded back and matched). Owner session moving the decks: Stop and Remove of DeckOut Dev, `make uninstall-dev`, config + 10 icons into `~/.config/vsd` (0 `vsd-dev` mentions, all 20 image paths present), a browser download opened inside the disk image asked to be moved, installed it ran first time (launchd runs = 1, no Constraint lines), 14/14 and 6/6 screens drawn, one Login Items entry, Accessibility via Allow…, the iTerm2 / Chrome-profile / Desktop `osascript` keys asked once per app and then worked, lock photo and swipe fine; an ad hoc XPC client got no reply. Not run: macOS 26 and 27, the bin-while-registered removal.
21/11/2026 — Phase 7, two review minors on `main`: `make -n signed` showed the last disk image deleted only after signing, and a padded `SIGN_ID` reaching `codesign` with its spaces; both checks now pass (image deleted before the build, `SIGN_ID` and `NOTARY_PROFILE` trimmed), and a blank `SIGN_ID` is refused as unset (run only with uncommitted changes, so it stopped before `codesign`); the other refusals unchanged. Nothing built or signed.
21/11/2026 — Phase 7 Task 1 on `main` (signing targets, nothing signed with a certificate): `make app VARIANT=release` failed first at the new Apple Events usage-text check, passes after; T-193 `check-bundle.sh --signed` on the ad hoc release build fails with "not signed with a Developer ID (ad hoc)" while the plain check passes; its parsing read against a scratch ad hoc copy signed with the runtime and the entitlements (the runtime pattern fixed to take `(adhoc,runtime)`); refusals run for real (dev variant, no `SIGN_ID`, uncommitted tree, no `NOTARY_PROFILE`); `make -n signed` signs inside out; a probe disk image built the same way (3.2 MB) mounted with DeckOut.app beside an Applications link, the app inside passing T-107; `make app` (dev) OK; `swift test` 241/241, watched. `make uninstall-dev` only dry-run (`make -n`): DeckOut Dev runs the decks until Task 5. Review fixes: in a scratch harness (fake home, stand-in `launchctl`/`tccutil`), `uninstall-dev` deleted the app while the agent stayed registered, and now refuses and keeps it; with a stand-in `codesign`, T-193 passed a signature lacking the Developer ID marks, and now fails it (the requirement parses in real `codesign`); `swift test` 241/241 again. Two release builds of the same code give the same agent CDHash.
