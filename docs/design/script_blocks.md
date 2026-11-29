# Script Blocks — live strip blocks from a script, weather first

**✅ BUILT 29/11/2026 → `docs/reference/n4.md` (Script blocks), `docs/reference/app.md` (Editing), README (The weather,
and blocks of your own).** This design stays as the record of why.

Design, approved by the owner 29/11/2026 (BL-029). Grew from the idea noted 21/11/2026; the looks were settled on the
N4 then (20–21/11) and the weather block on 29/11. Current behaviour this changes: `docs/reference/n4.md` (Config;
Live strip blocks), `docs/reference/app.md` (Editing).

## Intent
Information you take in at a glance on the N4's strip, refreshed every few minutes: first the weather, later whatever
a person wants (a build status, a price). Each kind is a short script in a folder, not code in DeckOut, so a person can
read one and copy it for their own purpose (owner). The script prints a few lines of text; the agent runs it on a
timer and draws the block.

## Goals, non-goals, anti-goals
- Goals: a Weather choice in a strip block's Shows menu, set with a city, days or hours, and Celsius or Fahrenheit;
  several weather blocks with different cities; a tap opens the city's weather page; shipped scripts come with
  DeckOut and a person can add their own.
- Non-goals (now): `icon=` symbols, a Test button for a script's output, a picture made by a script, scripts on N3
  keys, other shipped scripts, waking from sleep (BL-002).
- Anti-goals: no LaunchAgent or cron job per script (turned down 21/11/2026); DeckOut itself never fetches from the
  web (a script does, with the person's rights, like a `shell:` key); a saved block never loses its script setting
  and goes blank without a word.

## Approaches (owner's picks, 29/11/2026)
- **Weather as a script, not built into DeckOut.** Built-in weather (like Internet latency) was considered and
  turned down: new kinds are scripts (BL-029), and the weather script is the first one and the example.
- **Settings as one plain string**, `weather:London,days,celsius`, not xbar's `<xbar.var>` tags (which xbar and
  SwiftBar both read, but fussy to write) nor a settings file beside each script (two files to keep in step).
  People will copy the script: it has to stay simple. Stored as one string, filled in through a small form (owner, at
  the deck check, 29/11/2026: a single comma-separated field was a misreading of "comma delimited").
- **Output as text lines with `| key=value` add-ons** (the style already agreed, `| color=red`), not JSON (awkward
  from a shell script).
- **A tap opens the city's BBC Weather page**, not BBC's search page (an extra click every time) nor a check of the
  page on every run (BBC would hear from the Mac every 10 minutes). BBC has no page for small towns (Paris, Texas
  gives "page not found"): there the person sets the block's own Tap.
- **No city name on the block** (mock A, `docs/assets/weather_block_mockup.png`): with a name the icons shrink and
  cloud, drizzle and rain can't be told apart. Two weather blocks look alike; accepted.

## The script
- **Where:** `blocks/` beside the config (`~/.deckout/blocks/`; DeckOut Dev: `~/.deckout-dev/blocks/`). Hidden files
  and subfolders are ignored.
- **Name and interval:** `name.<interval>.<ext>`, as xbar: `weather.10m.sh` is "weather", run every 10 minutes
  (`s`/`m`/`h`; none or invalid: every minute; nothing shorter than a minute). The config names it by "weather", so
  changing the interval in the file name doesn't break a block.
- **Running:** the file itself (executable, with a `#!` line), with the login-shell environment `shell:` actions get,
  cut off at 30 s (`ProcessRunner`). The next run is timed from the end of the last, so runs never
  overlap. It runs in the agent's own working folder, not `blocks/`: `ProcessRunner` has no working-folder option and
  changing the shared runner wasn't worth it; a script that needs its folder finds it with `${0:A:h}`.
- **Settings:** the text after the colon, as the script's one argument (`$1` = `London,days,celsius`); the script
  splits it. The script's first comment line after `#!` lists what goes in (`# City,days|hours,celsius|fahrenheit`), and
  the app builds its form from that line (see The app).
- **Output, text:** the first two non-empty lines, ANSI codes removed, spaces trimmed. Line 1 large (bold rounded
  system font, 38 pt, 34 pt with a line 2, shrunk to fit 160 px down to 16 pt, then cut with "…"); line 2 optional
  (semibold 16 pt down to 11 pt, grey `0x8E8E93`); a label at the bottom from the name ("WEATHER"; semibold 12 pt,
  grey, at the height of PING and VOL). `| color=red`, `amber` or `green` colours a line (`0xFF453A`, `0xFFB340`,
  `0x30D158`; default `0xF5F5F7`). Emoji are text and draw in colour. As agreed on the deck 20–21/11/2026
  (`docs/assets/script_blocks_mockup.png`).
- **Output, columns:** when a line carries `label=`, every line is a column (up to 4). A column's text is its big
  figure; `top=` is drawn above it (an emoji, icon-sized), `label=` below it. Columns draw as rounded blue cards, as
  mock A: 2 px margin and gaps, 7 px corners, one gradient across the cards (`0x22ACD8` → `0x1B8ED2` → `0x1E82D0`), a
  soft white gloss fading down from the top (12 % → 0), white text; `top=` 26 pt at 76 % of the height, the figure
  25 pt bold at 44 %, `label=` 12 pt heavy at 15 %. No label from the name in this layout.
- **Link:** the first `href=<url>` on any line is the block's link. A tap opens it, unless the block has its own Tap
  (a tap that can't run, like a keyboard shortcut never recorded, counts as none).
- **Unknown add-ons** are ignored (a typo gives plain text, not a failure).
- **A run fails** when the script exits non-zero, prints nothing, is cut off, or can't be started.

## The agent
- **Readings per block**, not per kind of block. Today one image per kind (`Daemon.onLiveImages`, `Agent.liveImages`,
  the app's preview) is why every internet block shows the same ping; script blocks need their own. Two blocks with
  the same script and settings share one run.
- **When scripts run:** only for blocks on the live preset of a connected N4; the first run at once; paused while the
  Mac is locked, overdue runs at unlock; a swipe to a preset runs its blocks that have no reading yet or are overdue.
  A reload keeps the reading of a block whose script and settings didn't change, and runs the changed ones at once.
- **Failure:** after a good run, the last good image in black and white (no colour) until the next good run; with no
  good run since the agent started or the block's script or settings changed, the TV test card with the label (seven
  bars `0xF0F0F0`, `0xFFFF00`, `0x00FFFF`, `0x00FF00`, `0xFF00FF`, `0xED1C24`, `0x0000FF` from the top down to y 40;
  the reversed row at y 30–40; a black band below with the label in white). A failing script is tried again after
  a minute.
- **Folder checks,** as the config has (`ConfigFile.securityProblem`): `blocks/` and each script owned by the person,
  not writable by group or others, not a symlink; otherwise the test card, and the log says why.
- **Shipped scripts:** the app bundle carries them (`Contents/Resources/blocks/`). At each start the agent copies one
  into `blocks/` when no script of that name is there, and replaces it when the shipped one's `# version: N` line is
  higher. Settings live in the config, so a replaced script keeps every block's city. A shipped script never stops
  accepting a settings string it accepted before. Editing a shipped script: copy it under a new name, or the next
  version overwrites the edit. A deleted shipped script comes back at the next start (harmless: it runs only when a
  block uses it).

## The app
- The Shows menu lists the scripts in `blocks/` under the built-in kinds ("Weather" from `weather.10m.sh`), read
  when the block's editor draws.
- A script block shows a small form built from the script's hint line: a part with `|` becomes radio buttons (the
  first is the default), any other part a text field; the values are stored as one comma-separated string. A script
  without the line gets one text field. Also the deck's image of the block, the script's problem (the agent's
  refusal, or not executable), and Make Executable when the script passes the checks but isn't executable.
- Config: a strip block `"type": "script", "script": "weather:London,days,celsius"`, plus the usual tap `action` and
  `step`. The app's model carries `script`, so a save never drops it (a test holds it down).

## The weather script (`weather.10m.sh`, about 80 lines: every value is checked before use)
- zsh, `curl` and macOS's own `plutil` (macOS 12 and later), nothing to install. Credit in the script and the README:
  "Weather data by Open-Meteo.com" (CC BY 4.0; free for non-commercial use, under 10,000 calls a day; two calls a run).
- Settings: the words `days`, `hours`, `celsius`, `fahrenheit` (any case, anywhere); the rest, joined back with
  commas, is the city, so "Paris, US" keeps its comma. Defaults: days, Celsius. No city: the run fails.
- City: Open-Meteo geocoding (`name`, `count=1`); no match fails the run. Its `id` is the GeoNames ID, which BBC
  Weather uses: the link is `https://www.bbc.co.uk/weather/<id>`.
- Days: `daily=temperature_2m_max,weather_code`, `forecast_days=3`, `timezone=auto`: today and the next two, each its
  high, labelled SUN MON TUE. Hours: `current=` and `hourly=temperature_2m,weather_code,is_day`, `forecast_hours=3`:
  NOW from `current`, then hourly 1 and 2 (the next two whole hours; at 16:30: NOW 17:00 18:00). Fahrenheit:
  `temperature_unit=fahrenheit`. The figure is rounded to a whole degree with "°" and no letter.
- Emoji by weather code: 0 ☀️, 1 🌤️, 2 ⛅, 3 ☁️, 45/48 🌫️, 51–57 🌦️, 61–67 and 80–82 🌧️, 71–77 and 85–86 🌨️,
  95–99 ⛈️; at night (`is_day` 0) codes 0–1 show 🌙.
- Prints three column lines, the first carrying `href=`: `23° | top=🌧️ label=SUN href=https://www.bbc.co.uk/weather/2643743`.

## Left to the builder
How readings are keyed and passed to the app; the exact `|` parsing (quotes, spaces); `plutil` details (it prints
floats with six decimals; a missing key exits 1; round so -0 shows 0); which tests, kept to the risks above: the app
keeps `script` on save, two cities give two readings, no overlapping runs and the 30 s cut-off, black and white vs
the test card, the shipped-script copy rules, the folder checks.

## Prior art (read at source)
xbar at `d624239` (https://github.com/matryer/xbar/blob/d624239058997c80118eaebe2e7f8331b3c765e0/) and SwiftBar at
`97f4f87` (https://github.com/swiftbar/SwiftBar/blob/97f4f87dc90e668c7829f1ee4a6fb7988c47bc73/), 21/11 and 29/11/2026.

| | xbar | SwiftBar |
|---|---|---|
| Interval | last dot-segment before the extension; default 1 min (`pkg/plugins/refresh_interval.go` L113–145) | smallest of all segments; default never (`SwiftBar/Plugin/ExecutablePlugin.swift` L72–74) |
| Running | `./<file>` in the plugin folder; 2 min timeout (`pkg/plugins/plugin.go` L163–167, L293–300) | `zsh -l -c` by default (`SwiftBar/Utility/RunScript.swift` L133–145) |
| Overlap | the next run waits for the last (`plugin.go` L218–235) | timer re-armed when a run ends |
| Settings | `<xbar.var>` tags, types string/number/boolean/select (`pkg/metadata/plugin_metadata.go` L369–447); values per file in `<file>.vars.json`, passed as environment variables (`pkg/plugins/variables.go` L60–95) | reads the same tags (`SwiftBar/Plugin/PluginMetadata.swift` L166); values per file, only declared names passed (L438–446) |
| Several instances | one file copy per instance, each with its own values (`pkg/plugins/install.go` L82–101) | none |
| Old values | never cleaned up | kept in the file, ignored when undeclared |
| `href=` | `open <url>` on click (`pkg/plugins/action.go` L96–99) | `NSWorkspace.open` (`MenuBarItem.swift` L2093–2103) |
| Sleep | not handled | stops on sleep, starts on wake (`SwiftBar/AppDelegate.swift` L232–255) |
| Screen lock | not handled | not handled |

## Other findings
- CPU temperature needs a helper: macOS has no command that reads it without root; `macmon` (Homebrew) does.
- A picture block fits its image inside a 4 px margin (×0.929): a mock shown as a picture block must be cut to the
  middle 168×104 to show 1:1 (done for mock A on 29/11/2026).
