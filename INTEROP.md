# The bus contract: surfaces, records and actions

Version 0 (draft), 2026-12-18. It began as a contract with a planned sibling project, adaptive-ui (per-site web adapters); that work became part of vibeOS (`mods/`, `bus/mod-runtime.js`), so both sides of it now live in this repo. The original brief is `research/adaptive-ui-spec.md`.

**Rule for agents:** a change to these shapes means bumping the version, adding a changelog line at the bottom, and updating every sender and reader (the bus, the extension, the app daemons, the shell) in the same piece of work.

## Why one contract

Both projects are the same idea at different layers: something with a fixed UI (a web page, a desktop app, the shell itself) is turned into **typed records plus named actions**, and **views and key bindings** are written against those types. If both sides use the same shapes, an adapter written for the browser works with a view written for the desktop, and the other way round.

```
 web page  --adapter-->  Record + Actions  --\
 desktop app --adapter-> Record + Actions  ---+--> views (reader, wheel HUD, bar widgets)
 shell state ----------> Record + Actions  --/     key bindings (action names, no coordinates)
```

## Vocabulary

- **Surface**: where content comes from. `web:<host>`, `app:<app id>`, `shell`.
- **Kind**: the record type. Kinds are per content type, never per site or per app. Starting set: `chapter`, `video` (first defined in `research/adaptive-ui-spec.md`). Desktop additions expected later: `window`, `workspace`, `media` (from MPRIS).
- **Record**: the typed data for one kind.
- **Action**: a named operation a surface can perform (`next`, `prev`, `play`, `seek`, ...). Bindings and views refer to action names only.
- **View**: a renderer over a record kind. Views never read the source UI directly.

## Messages

JSON objects, one per line, UTF-8. Every message carries `v` (contract version) and `type`.

**Announce**: a surface says what it currently is and what it can do.

```json
{"v":0,"type":"announce","surface":"web:example-novel-site.com","kind":"chapter",
 "id":"tab-381","actions":["next","prev","toc"],"focused":true}
```

**Record**: the extracted data, sent on request or on change.

```json
{"v":0,"type":"record","id":"tab-381","kind":"chapter",
 "record":{"title":"...","body":"...","chapterNo":12,"next":"https://..."}}
```

**Invoke**: a view or key binding asks a surface to do something.

```json
{"v":0,"type":"invoke","id":"tab-381","action":"next","args":{}}
```

**Result**: the surface's answer.

```json
{"v":0,"type":"result","id":"tab-381","action":"next","ok":true}
```

**Gone**: the surface closed or stopped matching an adapter.

```json
{"v":0,"type":"gone","id":"tab-381"}
```

Rules:
- `id` is chosen by the surface and is stable for its lifetime.
- Unknown fields are ignored; unknown `type` values are dropped without error. That is what lets one side move ahead of the other.
- **`focus`** `{type: "focus", id}`: make that surface the one its window shows (the browser makes the tab active; other hosts may ignore it). The compositor, not the bus, then brings the window forward (`vibe focus ID` does both).
- **The private list** (`bus/private.py`: `bus/private-hosts.txt` plus the owner's `~/.config/vibeos-private/hosts`; entries are hosts, which cover their subdomains, or `app:<id>` / `tmux:<session>`). The bus is the one place that enforces it: an `announce` from a private surface, and every `record` or result under that id, stops at the bus (and a surface that becomes private gets a `gone`); an `invoke` or `eval` whose `id` is such a surface or names one is answered to the sender with `ok: false` and never passed on; `vim` messages from a private host are dropped. The bus sends `{type: "private", hosts: [...]}` to every client on connect and when the list changes, so a host can keep out of those pages altogether (the browser extension registers no script there and refuses `invoke`/`eval` by the tab's current address). A `private` message from any other client is dropped.
- `actions` in an announce is the complete current list. A surface re-announces when it changes.
- Records for a kind must validate against that kind's schema before being sent. A failed validation means no record and a re-announce without the affected actions.

**Style** (v0, added 2026-12-21): restyle a surface. `css` replaces whatever this surface was styled with before; `""` removes it. Sent by vibeOS (`bus/vibeos-styles`, from `styles/<host>.css` and `styles/app/<desktop id>.css`); a `web:<host>` style covers that host and its subdomains, an `app:<desktop id>` style one Electron app (applied by `apps/vibeos-electron`).

```json
{"v":0,"type":"style","surface":"web:github.com","css":"body { background: #1e1e2e !important; }"}
```

**Script** (v0, added 2026-12-21): run code in a surface, now and on every load while `persist` is true. `web:*` / `app:*` mean every page / every app window (vibeOS sends its mod runtime, `bus/mod-runtime.js`, this way). vibeOS wraps each mod so a new version undoes the old one; with `persist` false the code runs once (vibeOS uses it to undo a deleted mod).

```json
{"v":0,"type":"script","surface":"web:youtube.com","js":"...","persist":true}
```

**Eval** / **eval-result** (v0, added 2026-12-21): run an expression in one surface (`id`, or a surface name meaning its focused instance) and get the value back; `req` pairs them. Optional `world: "MAIN"` for a web page's own JS world. Used by `bin/vibe eval`.

```json
{"v":0,"type":"eval","id":"tab-381","code":"document.title","req":"a1b2"}
{"v":0,"type":"eval-result","id":"tab-381","req":"a1b2","ok":true,"value":"Example Domain"}
```

`invoke` and `result` may also carry `req` (and `invoke` `args`, `result` `value`/`error`), so a caller can wait for its own answer.

Every web page and Electron window on vibeOS announces itself (ids `tab-<n>`, `app-<target>`): kind `page` (record `{title, url}`) unless a mod declares an adapter with its own kind, actions and record. Kinds vibeOS uses so far: `page`, `editor` (VS Code), `video` (YouTube), `demo`.

**Style-sync**: a surface host (the extension, on connect) asks for every current style and script; the source answers with one `style` or `script` per surface.

```json
{"v":0,"type":"style-sync"}
```

## Transports

The messages are the contract; the pipe is per platform.

| Where | Path |
|---|---|
| macOS today | extension -> native messaging host -> the socket the karabiner-config Swift HUD already listens on |
| vibeOS | extension -> native messaging host -> Unix socket at `$XDG_RUNTIME_DIR/vibeos/bus.sock` -> Quickshell |
| Desktop apps on vibeOS | per-app adapter process -> same socket |

Quickshell note: its IPC handler functions accept only scalar argument types, so pass each message to the shell as **one JSON string argument**, or have the shell read the socket directly.

## What each project owns

| | Web side (`mods/`, the extension) | Desktop side (shell, app daemons) |
|---|---|---|
| Adapters | Per-site web adapters, authoring and repair loop | Per-app desktop adapters |
| Kinds | Defines `chapter`, `video` | Defines `window`, `workspace`, `media` |
| Views | In-page overlay, reader | Wheel HUD, bar and launcher widgets |
| Bindings | Karabiner tables on macOS | Compositor key bindings on Linux |

Kind schemas live with the project that defines them and are listed here once stable.

## Open questions

- One bus daemon, or does the shell own the socket?
- Does `focused` belong in announce, or is focus a separate message from the compositor?
- How a view asks for a record it has not been sent (a `get` message, or always push).
- Auth: any local process can connect to a Unix socket in the user's runtime dir. Fine for one user; revisit before anything is shared.

## Changelog

- v0, 2026-12-18: first draft. Nothing implements it yet.
- v0, 2026-12-21: added `script`, `eval`/`eval-result`, `req` on invoke/result, and every page/window announcing itself (kind `page`). Additive.
- v0, 2026-12-21: added `style` and `style-sync` (additive: older readers drop unknown types). Implemented by vibeOS's `browser/extension`, `apps/vibeos-electron` and `bus/vibeos-styles`; adaptive-ui has no code yet.
