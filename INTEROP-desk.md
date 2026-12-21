# Interop contract: vibeOS <-> desk (activity log)

Version 0 (draft), 2026-12-21. Canonical copy: this file, `vibeOS/INTEROP-desk.md`. `desk` (`~/github/desk`, the macOS keyboard/desktop setup) points here from its `AGENTS.md`.

Separate from `INTEROP.md` (the bus contract with adaptive-ui). This one is a file format, not a message protocol.

**Rule for agents:** neither project changes the format alone. A change means bumping the version, adding a changelog line at the bottom, and updating both sides in the same piece of work. Additive changes (a new event, a new trailing column) do not need a version bump as long as the reader rules below are kept.

## What it is

desk keeps a local log of which application and window was in front, and when. It is one append-only text file. Nothing is sent anywhere.

The point of the contract: a vibeOS writer that produces the same lines lets one report cover both machines, and anything on vibeOS that wants "what was I doing" (a bar widget, the agent) can read the same format on either OS.

| | macOS (desk) | vibeOS |
|---|---|---|
| Writer | `hammerspoon/activity.lua`, exists | `shell/system/Activity.qml` (the Quickshell shell), exists |
| File | `~/Library/Application Support/desk/activity.tsv` | `$XDG_STATE_HOME/desk/activity.tsv` (default `~/.local/state/desk/activity.tsv`) |
| Report | `yarn activity [days]` (`activity.ts`), exists | `vibe activity [hours]` (`bin/vibe`); desk's report also reads it, `ACTIVITY_LOG=<path>` |

## Format

UTF-8, one event per line, `\n` line endings, six tab-separated columns (vibeOS adds a seventh, below), no header, no quoting.

```
time <TAB> event <TAB> app_id <TAB> app <TAB> mode <TAB> title [<TAB> surface]
```

| Column | Content |
|---|---|
| `time` | Local time with offset, `YYYY-MM-DDTHH:MM:SS+hhmm` (strftime `%Y-%m-%dT%H:%M:%S%z`; note no colon in the offset). One-second resolution. |
| `event` | `focus`, `idle`, `start` or `stop` (below). |
| `app_id` | Stable application identifier. macOS: bundle id (`com.googlecode.iterm2`). vibeOS: the desktop id / Wayland app id (Hyprland `class`), the same id used in `app:<desktop id>` surfaces in `INTEROP.md`. Empty on non-`focus` lines. |
| `app` | Human name of the application (`iTerm2`). Empty on non-`focus` lines. |
| `mode` | desk's keyboard mode when the line was written: `normal`, `reading` or `trivia`. Lines before 2026-12-20 may say `programming`. vibeOS writes `normal` unless it grows modes of its own. Present on every line. |
| `title` | Title of the focused window, as the app reports it. Empty when there is no window, and on non-`focus` lines. vibeOS drops a trailing ` - <app>` (Chrome's "… - YouTube - Google Chrome" becomes "… - YouTube"), as macOS titles don't carry it and desk's title rules expect that. |
| `surface` | Optional, vibeOS only: the `INTEROP.md` bus surface in front (`web:www.youtube.com`, `app:com.microsoft.VSCode`), empty when the window isn't one. Lets a report group by site without title rules. |

Tabs, carriage returns and newlines inside `app` and `title` are replaced with a single space before writing, so a line always has exactly five tabs (six with `surface`).

Example (invented):

```
2026-12-21T09:00:02+0530	start			normal	
2026-12-21T09:00:04+0530	focus	com.googlecode.iterm2	iTerm2	normal	tmux
2026-12-21T09:14:40+0530	focus	app.zen-browser.zen	Zen	normal	Some page - YouTube
2026-12-21T09:15:10+0530	focus	com.googlecode.iterm2	iTerm2	normal	tmux
2026-12-21T09:31:55+0530	idle			normal	
2026-12-21T09:40:12+0530	focus	com.googlecode.iterm2	iTerm2	normal	tmux
2026-12-21T12:02:30+0530	stop			normal	
```

## Events

| Event | Meaning |
|---|---|
| `focus` | This app and title are now in front. Written only when the pair (`app_id`, `title`) changes, so a tab change in a browser is a new line. |
| `idle` | The user stopped. Either no input for `IDLE` seconds (desk: 180) while nothing is holding the display awake, or the screen locked, the display slept or the machine slept. For the no-input case the time is **when the input stopped**, not when it was noticed. |
| `stop` | The writer is shutting down cleanly. |
| `desktop` | vibeOS only: no window is in front (an empty workspace). Opens nothing, like `idle`. |
| `start` | The writer came up. |

Writer rules:

- Watching a video is not idle: while something holds the display awake (macOS: a `PreventUserIdleDisplaySleep` assertion; vibeOS: an idle inhibitor), no `idle` line is written for lack of input.
- After `idle`, the next `focus` line is written when input resumes, even if the app and title are unchanged.
- While locked or asleep, write nothing.
- **Private windows are never logged** (added 2026-12-21). When the window in front is a browser's private window (its title carries the marker: `Private Browsing` in Firefox and Zen, `(Incognito)` in Chrome and its relatives, `InPrivate` in Edge), or its title contains a phrase from the owner's local exclusion list (macOS: `~/Library/Application Support/desk/private.txt`; vibeOS: `$XDG_CONFIG_HOME/desk/private.txt`; one phrase per line, any case, never in a repo), the writer emits one `idle` line and nothing else until some other window is in front. No title, no app id, and nothing that says it was a private window. Readers need no change: `idle` already stops the clock.
- The lock screen itself is not an app worth logging. desk's reader drops `com.apple.loginwindow`; a vibeOS writer should simply not emit focus lines for its locker.
- desk polls every 2 seconds, because a title change is not an event any macOS watcher reports. A vibeOS writer can be event-driven (Hyprland's `activewindow` socket events) as long as it produces the same lines.
- Append only, one `write` per line. Never rewrite earlier lines.

How the vibeOS writer meets these: window changes from the compositor (Quickshell's `ToplevelManager`, settled 1.2 s so the bus knows the page); idle from `ext-idle-notify` with inhibitors respected (a playing video holds it off); locking through `compositor/lock.sh`, which tells the writer; sleep as a gap in a 5 s timer. A shell reload writes nothing. One limit: after the shell (re)starts it can't know input from before, so an `idle` line is stamped no earlier than the start.

## Reading it: lines to spans

A span is one stretch with one app and title in front.

1. A `focus` line opens a span at its time.
2. The span ends at the time of the **next line of any kind**, with one exception:
3. If the next line is `start`, the writer died without a `stop` and the span's real end is unknown. Drop the span; do not stretch it over the outage.
4. `idle`, `stop` and `start` open nothing: the time until the next `focus` is not active time.
5. Times are **not strictly increasing**. An `idle` line is stamped back to the last input, which can be earlier than a `focus` line already written (a window that took focus on its own while the user was away). A span whose end would not be after its start is dropped.
6. A last `focus` line with nothing after it is still open: it runs to now.

Reader rules, which are what let one side move ahead of the other:

- Unknown `event` values are skipped (they still end the open span, rule 2).
- Extra columns after `title` are ignored.
- A line that does not parse is skipped.

## What each project owns

| | desk | vibeOS |
|---|---|---|
| Writer | macOS (`hammerspoon/activity.lua`) | Linux (`shell/system/Activity.qml`) |
| Report | `activity.ts`: time per app, distractions, focus stretches and breaks | Any view of its own (bar, agent) |
| Classification | The `WORK` and `DISTRACTIONS` lists in `activity.ts` (by `app_id` and by `title` regex) | May reuse them; `app_id` values differ per OS, so lists keyed on `app_id` need an entry per platform. Title rules carry over as they are. |

## Privacy

Titles are logged verbatim: page titles, document names, chat names. The file is personal data. It stays on the machine that wrote it, is never committed to either repo, and is not put on the bus or sent to a model without the owner asking for that.

## Not covered

desk also keeps `usage.tsv` in the same folder (which key bindings were pressed). It is tied to desk's own binding tables and is not part of this contract.

## Open questions

- One merged timeline or one file per machine? Nothing identifies the machine in a line today; a seventh `host` column would be additive.
- ~~Should vibeOS log the surface?~~ It logs the surface (`web:<host>`, `app:<id>`), not the per-tab id, which means nothing once the tab is gone.
- Does vibeOS want live access (a `focus` message on the bus) rather than tailing a file? That would belong in `INTEROP.md`, not here.

## Changelog

- v0, 2026-12-21: first draft, written from desk's existing writer and reader. vibeOS implements nothing yet.
- v0, 2026-12-21: private windows are never logged (writer rule). desk's writer implements it; older lines were scrubbed from both logs the same way (each run replaced by one `idle` line). The vibeOS writer implements it too (`shell/system/Activity.qml`); Chrome on Wayland doesn't mark incognito windows in the title, so there a Chrome window whose page isn't a known bus surface counts as private (chrome:// pages too, and all of Chrome while the bus is down).
- v0, 2026-12-21 (additive): vibeOS writer (`shell/system/Activity.qml`), the seventh `surface` column, the `desktop` event, titles without the trailing app name. desk needs no change (unknown events and extra columns are already skipped).
