# Backlog

Items discovered during builds, reviews, or revisits. Not blocking current work.
Promote to `TODO.md` when ready to tackle.

Use priority tags: `[P0]` `[P1]` `[P2]` and domain tags: `[security]` `[feature]` `[bug]` `[debt]`

Next free ID: BL-044

---

### Open

- BL-002 [P2] [feature] No handling for the Mac waking from system sleep. If a deck keeps power through sleep but resets
  without re-enumerating, its keys could show the deck's own logo until the next lock / unlock or replug. On
  `NSWorkspace.didWakeNotification`: re-run the start-up sequence, redraw, recheck the lock. Untested here — this Mac
  never system-sleeps. `Daemon.swift` (19/11/2026)
- BL-042 [P1] [bug] Both decks, on different USB ports, go out of whack around the same time, most days. The owner
  suspects the agent and / or the app: earlier failures hit one deck at a time, and under the 1.0 daemon (the N3
  alone, before the UGREEN Thunderbolt 5 dock) there were no drops; since then the dock, the N4 and DeckOut all came
  in (owner, 07/12/2026). Seen 26/11/2026 (times from the kernel log):
  - The N3 (dock port) dropped all afternoon under the signed 2.1.0 agent: "hardware connection lost" at 14:05, 14:33,
    15:05, 16:01; "Retries exhausted" then "reset API call" at 17:06, 17:14, 17:21; more at 17:22, 17:24, 18:11,
    18:18, 18:41. Each time back at 480 Mbps.
  - The N4 (LG monitor port): transaction errors on its input endpoint 0x82 at 17:53:43–47, then macOS reset the N4
    and its built-in hub chip (05e3:0610). Both came back at 12 Mbps at 17:53:49, with the 2.1.0 agent alone running
    and no tests running. At 12 Mbps every press is a babble error and a reset (~220 between 18:06 and 18:16). It
    stayed there until the owner re-plugged both decks (18:40:50 / 18:41:00, 480 Mbps).
  - 18:15–18:21: the 2.1.0 agent and a DeckOut Dev agent ran at once, both drawing both decks (a test-session slip).
  - 07/12/2026: since the 2.3.0 agent started (29/11/2026 21:18) the N3 dropped 82 times and the N4 20 (agent log).
    Each came back except the N3's last, which left it off the USB bus. At 05:17:33, the Mac locked, macOS reset the
    N4 and its hub chip ("Retries exhausted" → "USB Device Reset" → "reset API call"); both came back at 12 Mbps.
  - The two ports aren't independent: the dock's own USB 2 hub (`USB2.0 Hub@01100000`) sits above both the LG
    monitor's hub (the N4's port) and the dock's sockets (the N3's), so both decks go through it.
  A reset from DeckOut wouldn't help: a reset is what puts the N4 on 12 Mbps, only a re-plug (power cut) brings it
  back at 480, and a deck off the bus can't be reached.
  Against the agent: the code that opens and talks to the decks (`DeckManager`, `DeckConnection`, `Packets`,
  `DeckModel`) is byte-identical in v2.0.0, v2.1.0 and `knob-lists`; that code ran ~17 h with no drops on 23–24/11.
  DeckOut can't pick the link speed. For it: the agent writes to both decks constantly (a keepalive every 5 s; new
  images whenever a live strip block changes), so a firmware hang from something it sends can't be ruled out from
  logs. Isolation runs, a day or two each (owner, 07/12/2026):
  1. The N4 alone, the N3 unplugged, the N4 on the LG monitor port as before. Started 07/12/2026 11:00:56 (N4
     re-plugged, 480 Mbps; agent log line 9691). Drops stop → interplay between the two decks.
  2. If it still drops: the N4 alone, straight into a port on the Mac (no monitor hub, no dock). Drops stop → the
     dock or the monitor's hub; drops go on → the N4 itself (its hub chip) or the agent.
  3. Only if 2 still drops: the same with DeckOut stopped (Stop and Remove), to tell the N4 from the agent; drops
     show only in the kernel log then.
  Baseline: the N4 dropped about 3 times a day since 29/11/2026, so two clean days say more than one. Count
  `Deck disconnected: n4` in `~/Library/Logs/DeckOut/agent.log` after the run's start line (the log has no
  timestamps); speed: `ioreg -p IOUSB -l -r -c IOUSBHostDevice`, `USBSpeed` 3 = 480, 1 = 12 Mbps. Times from the
  kernel log, which keeps only ~14 h: `/usr/bin/log show --last 3h
  --predicate 'process == "kernel" AND (eventMessage CONTAINS "enumerated 0x" OR eventMessage CONTAINS
  "terminateDevice" OR eventMessage CONTAINS "Retries exhausted")' --style compact`; N4 = 0x6602, N3 = 0x5548.
  `DeckManager.swift`, `DeckConnection.swift`, `Daemon.swift` (`tick`, `redrawLive`) (owner, 26/11/2026)
- BL-043 [P2] [bug] A knob list item set to a script that isn't executable shows the problem but no Make Executable
  button, as a key or a strip block has: the list's problem note is built with no action (`ProblemNote(…, choice:
  .nothing)`), so the button's script check never matches. A person adding a new script to a list has to `chmod +x`
  it in Terminal. Pass the item with the problem instead. `KnobEditor.swift` (knob lists review, owner, 26/11/2026)
