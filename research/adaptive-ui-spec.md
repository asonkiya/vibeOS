# The adaptive-ui design brief (history)

This was the plan for a sibling project, `adaptive-ui`: per-site adapters that turn a web page into a typed record plus named actions, with views and key bindings written against the record type. It was never built as a separate project: everything in it became part of vibeOS (mods and adapters in `mods/` and `bus/mod-runtime.js`, the bus in `INTEROP.md`, the wheel and the reader as views). The one idea not built is the agent repairing an adapter by itself when a site changes. Kept as written on 2026-12-18; folded in here 2026-12-22.

## Adaptive UI: site adapters + keyboard-driven views

Status: design brief for an implementing agent. Written 2026-12-18.
Nothing here is built yet; "exists today" sections describe the two repos as read on that date.

## Goal

Endless on-the-fly customizability of web pages, without regenerating apps.

- An agent writes a deterministic **adapter** for a site once. The adapter turns the page into a typed record and a set of named actions.
- **Views and key bindings** are written against the record type, never against a site. Changing a view cannot break extraction.
- The LLM is never in the hot path. It authors adapters and repairs them when validation fails.

N sites x M interfaces becomes N adapters + M views.

## Source repos

- `asonkiya/novel-chrome-extension` (adapter half)
- `asonkiya/karabiner-config` (view and control half; local clone at `~/github/karabiner-config`)

## What exists today

### novel-chrome-extension
- `extension/content.js`: `extractWithConfig(config)` interprets a config with no eval.
  Config shape: `{ mode: "selector" | "shadowSelector", selector | shadowSelector, prop: "innerText" | "textContent" }`.
  Returns one text blob: `{ ok, text }` or `{ ok: false, error }`.
- `extension/background.js`: per-host lookup in `chrome.storage.local` key `customExtractors` (host with `www.` stripped).
  Hotkey flow: extract -> POST chapter to backend -> trigger translation. Chapter number is a manual counter with auto-increment.
- `backend/`: FastAPI + Postgres. Novel, Chapter (raw + translated, prev/next pointers), ReadingProgress, Bookmark.
- `frontend/novel-reader/`: Angular reader.

### karabiner-config
- Bindings are declarative TypeScript tables in `profiles/`; `karabiner.json`, `CHEATSHEET.md` and the HUD data (`hammerspoon/sublayers.json`) are generated from them at build time.
- Modes (Programming / Reading / Trivia) are Karabiner variable flips.
- Native Swift HUD (`hud/`) draws the wheel; Karabiner reaches it over the `send_user_command` socket. App-specific bindings only show inside their app.
- `trivia/games.json` + `games.py` is an existing example of data-file-driven bindings that need no code edits.
- `profiles/reading.ts` drives a webnovel workflow with fixed screen coordinates (`click(974, 681)` for next chapter, cliclick drags). This is the piece the adapter layer should replace.

## Design

### 1. Page kinds and records
One schema per page kind, not per site. Start with two.

```ts
type Chapter = {
  kind: "chapter";
  title: string;
  body: string;            // plain text, paragraphs separated by \n\n
  chapterNo?: number;
  prev?: string;           // absolute URL
  next?: string;           // absolute URL
  toc?: string;            // absolute URL
};

type Video = {
  kind: "video";
  title: string;
  player: "element";       // handle to the page's own <video>; the stream is never extracted
  duration?: number;
  chapters?: { t: number; label: string }[];
  next?: string;
};
```

DRM sites (Netflix etc.): the adapter keeps the page's `<video>` element and replaces the chrome around it. No stream extraction.

### 2. Adapter config
Extend the current config from one selector to fields + actions. Still pure data, still interpreted without eval.

```jsonc
{
  "host": "example-novel-site.com",
  "match": "/novel/*/chapter-*",       // path glob; one host can have several adapters
  "kind": "chapter",
  "fields": {
    "title":     { "selector": "h1.chapter-title", "prop": "textContent" },
    "body":      { "selector": "#chapter-content", "prop": "innerText" },
    "chapterNo": { "selector": "h1.chapter-title", "prop": "textContent", "regex": "(\\d+)", "as": "number" },
    "next":      { "selector": "a.next", "attr": "href", "as": "url" }
  },
  "actions": {
    "next": { "navigate": "next" },                     // uses the extracted field
    "prev": { "click": "a.prev" }                       // or drives the page's own control
  },
  "version": 1
}
```

Field sources to support: `selector`, `shadowSelector` (keep existing behaviour), `attr`, `regex`, `as` (string | number | url).
Action primitives to support: `navigate` (to an extracted URL field), `click` (selector), `key` (dispatch a key to the page), `video` (play | pause | seek | rate on the player handle).

### 3. Where configs live
Move from `chrome.storage.local` to JSON files in a repo directory (`adapters/<host>.json`), loaded by the extension at build or via a local sync. Reasons: an agent can write them, they are versioned, they are diffable. Keep `chrome.storage.local` as a cache/override only.

### 4. Agent authoring and repair
- Input: a DOM snapshot of a page (trimmed HTML + URL) and the target kind's schema.
- Output: an adapter config.
- Validation (deterministic, runs on every extraction):
  - required fields non-empty
  - `body` length above a floor
  - URL fields parse and are same-site unless declared otherwise
  - `chapterNo`, if present, is monotonic relative to the previous chapter
- On validation failure: mark the adapter stale, fall back to the site's own UI, queue a re-derive with a fresh snapshot.
- Replaces the manual popup config step and the manual chapter counter.

### 5. Extension <-> HUD
- The content script reports `{ kind, host, actions: string[] }` for the active tab.
- A native messaging host forwards that to the HUD over the socket the HUD already listens on.
- The HUD shows the wheel for that page kind, the same way app-specific bindings appear today.
- Karabiner bindings for a page kind are declared in `profiles/` as a table keyed by action name (`next`, `prev`, `play`, ...), gated on a variable the extension sets (e.g. `page_kind = chapter`). A key press sends the action name back to the extension, which executes it through the adapter.
- `profiles/reading.ts` then becomes a table of action names with no coordinates.

### 6. Views
A view is a renderer over a record type. First target: render `Chapter` in the existing Angular reader, or as an in-page overlay injected by the content script. Views must not read the site DOM directly.

## Suggested build order
1. Multi-field extraction in `content.js` behind the existing message type; keep the old single-selector config working.
2. `adapters/` directory + loader; port existing `customExtractors` entries.
3. Validation + the `Chapter` record flowing into the existing backend POST (drop the manual counter when `chapterNo` is extracted).
4. Actions (`navigate`, `click`) and a message type to invoke them.
5. Native messaging host + HUD message; one Karabiner table for `chapter`.
6. Agent authoring loop (snapshot -> config -> validate).
7. `Video` kind.

## Open questions
- Does the extension set a Karabiner variable directly (`karabiner_cli --set-variables`) through the native host, or does the HUD own that?
- In-page overlay vs. separate reader tab as the default view.
- How adapter files get from the repo into the running extension without a rebuild (native host file read, or a local HTTP endpoint on the existing backend).
- Whether actions that mutate remote state (like, comment, add to queue) are in scope. They need the page's own controls or private APIs and break more often.
