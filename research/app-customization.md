# Customizing apps past the app boundary: browser, Electron, wrappers, native

Researched 2026-12-21. Tags: [V] verified this session from a source I opened or a search result quoting it; [M] from memory/prior knowledge, not re-checked; [U] unverified, check before relying. The search tool gave summaries, so some "verified" items rest on search snippets of official pages.

## 0. Reading of the two projects

- vibeOS goal: edit -> visible without restart, cheap undo. Priority: speed > customizability > reliability (vibeOS/CLAUDE.md).
- The adapter model: an adapter turns a surface into a typed Record plus named Actions; views and bindings only see the record and action names (research/adaptive-ui-spec.md). Adapter configs are pure data, interpreted without eval, stored as `adapters/<host>.json`. Open question in SPEC.md: how adapter files reach the running extension without a rebuild (native host file read or local HTTP). That question is exactly the "fast loop" problem below.
- INTEROP v0: surface ids `web:<host>`, `app:<id>`, `shell`; messages announce/record/invoke/result/gone as JSON lines; vibeOS transport is native host -> `$XDG_RUNTIME_DIR/vibeos/bus.sock`; "Desktop apps on vibeOS: per-app adapter process -> same socket". So every mechanism below should end as "something that speaks INTEROP to the bus", and the per-app mechanism is an implementation detail behind `surface`.
- Two separate needs, do not conflate: (A) RESTYLE (CSS/JS injected into the app, owner/agent taste), (B) ADAPT (extract record + perform actions, the adapter model). Most mechanisms serve both; A needs no schema, B needs validation.

## 1. Browser (Google Chrome on Linux)

### 1.1 MV3 extension
- Content scripts (static in manifest, or dynamic via `chrome.scripting.registerContentScripts`), CSS via `chrome.scripting.insertCSS/removeCSS` and `executeScript`. Docs: https://developer.chrome.com/docs/extensions/reference/api/scripting [M]
- MV3 bans remotely hosted code and `eval` in extension contexts, so "agent edits a JS file and page changes" needs either an extension reload or data-driven behaviour. This is why the adapter brief chose interpreted JSON configs (SPEC.md section 2): fits MV3 perfectly.
- `chrome.userScripts` (arbitrary user code, Tampermonkey style): [V] needs `"userScripts"` permission plus host permissions; worlds `USER_SCRIPT` (default, isolated, has own CSP) or `MAIN`; availability gate changed in Chrome 138: before it was the global Developer Mode toggle, from 138 a per-extension "Allow User Scripts" toggle on the extension details page, and `chrome.userScripts` is undefined until the user turns it on; probe with `chrome.userScripts.getScripts()` in try/catch. https://developer.chrome.com/docs/extensions/reference/api/userScripts . It is a one-time manual click per extension, acceptable for one owner. Scripts can be registered/updated at runtime (`register/update/unregister`) with no extension reload.
- Reload of the extension itself: `chrome.runtime.reload()` from the service worker reloads an unpacked extension; Chrome does not watch files. Common dev pattern: a file-watcher tells the extension (WebSocket, or native messaging) to call `chrome.runtime.reload()`. Reload drops the SW and page content scripts stay orphaned until the page reloads [M]. So prefer "no reload": push new data to a long-lived extension.
- Loading the extension: Google Chrome 137+ removed `--load-extension` from branded builds [M, [U] verify: search "DisableLoadExtensionCommandLineSwitch"]; Chromium keeps it. Omarchy's default browser is Chromium [U: the search result implied Chromium default but did not confirm]. If Google Chrome is the target, load the extension once via chrome://extensions "Load unpacked" (persistent in the profile), which is fine.
- Native messaging: vibeOS already has `bus/native-host` + `bus/com.vibeos.bus.json`. `chrome.runtime.connectNative` keeps the MV3 service worker alive while the port is open [M] (Chrome docs: https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging). The host is a full-trust local process: it can read files, so it can push `{type:"adapter", host, config}` or `{type:"css", host, css}` to the extension the moment a file changes. This is the fastest no-CDP loop: file save -> host inotify -> port message -> `insertCSS`/rewire adapter -> visible in tens of ms. Needs a message type in the extension, which is a rebuild once.

### 1.2 Chrome DevTools Protocol (CDP)
- [V] Since Chrome 136, `--remote-debugging-port` and `--remote-debugging-pipe` are NOT honoured for the default user-data-dir; you must also pass a non-default `--user-data-dir` (different cookie encryption key too). https://developer.chrome.com/blog/remote-debugging-port . Confirmed still the case on Chrome 151 per https://github.com/trycua/cua/issues/2916 (search snippet).
- [V] Sanctioned route for the real profile: Chrome 144+ `chrome://inspect/#remote-debugging` toggle, used by Chrome DevTools MCP `--autoConnect`; Chrome shows an approval dialog per session; attaches to the default profile. https://developer.chrome.com/blog/chrome-devtools-mcp-debug-your-browser-session . Manual toggle plus a prompt per session: not good for unattended agent loops.
- Security: an open CDP port lets any local process (and any website that can reach localhost, mitigated by Host/Origin checks) read cookies (`Network.getAllCookies`), execute JS in any tab, and screenshot. It is equivalent to full control of every logged-in session in that profile. Mitigations: `--remote-debugging-pipe` (fd pair, no TCP) or bind 127.0.0.1 only; use a dedicated profile with only the sites you want customized; do not use it on the profile holding banking/primary Google login. For a one-user VM this is acceptable, for the daily Mac it is not.
- Speed: CDP `Page.addScriptToEvaluateOnNewDocument`, `CSS.*`, `Runtime.evaluate` are instant and need no extension, no manual click, and work on `--app` windows (they are just page targets). Downside: needs the non-default profile (re-login once) and a persistent debugger client process (the bus can host it: "cdp-adapter").
- Hybrid worth knowing: Playwright/puppeteer `connectOverCDP` or a ~200-line Python websocket client is enough; no library needed.

### 1.3 Which is fastest for an agent
1. CDP into a dedicated profile: lowest latency, no UI clicks, can also screenshot to verify, can inject both CSS and JS, per-site. Edit -> visible ~ 10s of ms. Risk: security, profile separation.
2. Extension + native host push (data-driven): same latency once built, works in the real signed-in profile, no debug port. Limited to what the interpreted config/`userScripts` can do. This matches the adapter brief's design and is the right production path for "record + actions".
3. Plain extension reload: ~1 s and loses page state; avoid as a loop.
Recommendation: build 2 as the standing mechanism (it is already half built), and use 1 only for dev/agent iteration against a throwaway profile (agent writes a CSS/adapter against a live page, verifies via screenshot, then commits it as `adapters/<host>.json`).

### 1.4 Chrome `--app` windows and Omarchy
- Omarchy web apps: Install > Web App asks name, URL, icon; makes a `.desktop` whose handler calls `omarchy-launch-webapp URL`, which opens it in the default browser. https://learn.omacom.io/2/the-omarchy-manual/63/web-apps . The launcher resolves the default browser via mimeapps.list (https://phoronix.com/news/Omarchy-Faster-Web-Browser). Hyprland forum: the Exec is typically `chromium --app=URL` (https://forum.hypr.land/t/can-i-set-a-webapp-to-open-in-a-specific-browser/917).
- Same profile or separate? [U] No source found confirming a `--user-data-dir` per web app; the default flow appears to use the browser's normal profile. VERIFY IN THE VM: `cat $(which omarchy-launch-webapp)`; `ps aux | grep -- --app=`; check `ls ~/.config/google-chrome ~/.config/chromium`. If it is the same profile, then: extensions are installed profile-wide and content scripts run in app windows (app windows are normal tabs with a trimmed UI) [M, verify by loading a trivial content script on a `--app=https://github.com` window]; there is no toolbar in an app window, so the extension has no popup there, which does not matter for a bus-driven extension. Same profile also means CDP is subject to the Chrome 136 rule (default dir) unless Omarchy's launcher is overridden.
- Practical consequence: owning the launcher is cheap. Replace/wrap `omarchy-launch-webapp` (a shell script) so each web app runs `google-chrome --app=URL --user-data-dir=$HOME/.local/share/vibeos/webapps/<name> --remote-debugging-pipe/port=...` (if using CDP) or with the standard profile (if using the extension). Note: separate `--user-data-dir` means extensions must be loaded into each such profile (`--load-extension` is flaky in branded Chrome, [M]); and each app needs its own login. Tradeoff to decide: one shared profile + extension (no CDP) vs per-app profiles + CDP.

## 2. Electron apps

### 2.1 The Electron facts [V unless marked]
- Fuses are build-time flags flipped in the Electron binary with `@electron/fuses`. https://www.electronjs.org/docs/latest/tutorial/fuses , https://github.com/electron/fuses
  - `EnableNodeCliInspectArguments`: when disabled, `--inspect`, `--inspect-brk`... are ignored, and SIGUSR1 no longer starts the main-process inspector. Default: enabled.
  - `RunAsNode`: controls `ELECTRON_RUN_AS_NODE`. Default enabled.
  - `OnlyLoadAppFromAsar`, `EnableEmbeddedAsarIntegrityValidation`: when both on, asar patching is blocked (integrity is verified on macOS and Windows; per the docs Linux validation is not offered [U: the search summary said "macOS and Windows"]). Defaults: disabled.
  - Electron's own advisory says all released versions default to runAsNode and inspect enabled, and recommends apps flip them off: https://www.electronjs.org/blog/statement-run-as-node-cves
- Important subtlety: `--remote-debugging-port` is a Chromium switch handled by Chromium/content, not the Node-inspect fuse. So disabling EnableNodeCliInspectArguments does NOT by itself stop `--remote-debugging-port` (renderer CDP). Apps can still block it by filtering the command line in main (`app.commandLine`) or by `app.commandLine`-based allow-lists [M], and some apps do. Net: renderer CDP often works where main-process `--inspect` does not. [U per app]
- Per-app state (I could not verify any of these from search; the search returned only the generic fuse docs). Method to verify in the VM for each installed app, no guesswork:
  ```
  npx @electron/fuses read --app /path/to/app-binary-or-resources   # prints every fuse
  APP --remote-debugging-port=9222 & sleep 5; curl -s 127.0.0.1:9222/json/version
  ```
  My priors [U]: VS Code uses `ELECTRON_RUN_AS_NODE` internally for its CLI and extension host so RunAsNode must stay on, and `code --remote-debugging-port=9222` is widely used (Playwright/extension tests) [M]; Discord and Slack: community mod tools exist (Vencord, BetterDiscord), Discord historically patches via `app.asar` / `modules` directory [M]; Slack and Claude desktop: unknown; Claude desktop has no official Linux build (community repacks exist) [U]. Do not trust this paragraph; run the commands.

### 2.2 Mechanisms ranked by robustness and loop speed
| Mechanism | Loop | Robustness | Notes |
|---|---|---|---|
| App-native extension points (VS Code settings/themes/extensions, Obsidian CSS snippets/plugins) | live, ~instant | highest, supported, survives updates | Use first wherever they exist |
| Renderer CDP via `--remote-debugging-port` (own launcher/.desktop override) | instant, no restart after first launch | medium; breaks if app filters the flag; needs launching via our wrapper | Same adapter code as Chrome CDP (Electron is Chromium). Needs a `.desktop` Exec override in `~/.local/share/applications` |
| Main-process `--inspect` | instant | low; often fuse-disabled | Only for deep hooks, not needed for restyle |
| asar patch / mod loaders (Vencord, BetterDiscord, vscode-custom-css) | reload app window (Ctrl+R) | low-medium; every app update overwrites; integrity fuses block it | Needs a re-patch hook on update (a systemd path unit) |
| ELECTRON_RUN_AS_NODE | n/a | it runs the binary as plain Node, it does NOT inject into the GUI app | Useful only to run scripts with the app's Node, e.g. to unpack asar; not a customization path by itself |
| Repack the app yourself (build from source, e.g. Vesktop) | rebuild | owner-controlled | Only for open-source apps |

### 2.3 Specific apps
- VS Code: `settings.json` and `workbench.colorCustomizations` / `editor.tokenColorCustomizations` apply live on save; themes and extensions (Extension Development Host, `Developer: Reload Window`). Custom CSS/JS injectors (e.g. vscode-custom-css) edit `workbench.html`/core files; VS Code warns "installation appears to be corrupt" (checksum), and updates revert [M]. Official docs: https://code.visualstudio.com/docs/getstarted/themes . Prefer a tiny extension whose own file watcher re-reads a JSON the agent edits.
- Obsidian: CSS snippets in `<vault>/.obsidian/snippets/*.css`, enabled in Settings > Appearance, and Obsidian reloads them on file change [M]; community plugins are JS with full Obsidian API. https://help.obsidian.md/Extending+Obsidian/CSS+snippets
- Discord: Vencord/BetterDiscord/Vesktop inject JS/CSS with hot-reloadable themes (theme file watch) [M]. ToS: Discord prohibits client modification (ToS "may not ... modify"); account-ban risk is low in practice but nonzero [M]; do not ship, own-use only.
- Slack: no supported client CSS since the removal of custom themes beyond the sidebar colours; mod via CDP/asar is ToS-grey [M]. Better: the Slack web app in a Chrome `--app` window (Omarchy already does this), which brings it into section 1.
- Claude desktop: no Linux client from Anthropic [U]; use https://claude.ai as an `--app` window.
- Legal/ToS/breakage summary: modding a first-party client generally violates vendor ToS (Discord explicit); asar/loader hacks break on each update and trip integrity checks; CDP-with-a-flag is the least invasive since it modifies nothing on disk. Restyling a web page you are logged into via your own extension is generally uncontroversial for personal use. Not legal advice.

## 3. Network wrappers

- Chrome `--app`/PWAs: are Chromium; section 1 applies directly. PWAs installed via Chrome have their own app id and window but live in the same profile [M].
- Electron wrappers (Nativefier-style, Franz/Ferdium, Slack/Discord): section 2. Wrappers you build yourself ship no fuses unless you add them, so CDP works.
- Tauri on Linux = WebKitGTK (wry). Inspector: env `WEBKIT_INSPECTOR_SERVER=127.0.0.1:PORT` makes WebKitGTK expose the remote inspector (open with the `inspector://` scheme from Epiphany/MiniBrowser) [M, [U] check the variable's current name; newer WebKitGTK also has `WEBKIT_INSPECTOR_HTTP_SERVER`]. Tauri devtools are only compiled into debug builds or with the `devtools` feature [M]. User stylesheets are set in app code via `WebKitUserContentManager` (add_style_sheet), not from a user file; so no external CSS drop-in [M]. WebKit's protocol is not CDP, so tooling differs (WebKit Inspector Protocol). Conclusion: poor target; the injection surface is the app's own code.
- Is replacing wrappers with Chrome `--app` windows the pragmatic unifier? Yes, for anything that is just a website (Slack web, M365, Claude, GitHub, WhatsApp, Notion, Discord web): one browser mechanism covers all, wrappers add nothing but an unhackable shell. Cost: loses some native features (system tray, deep links, offline, push) and Discord/Slack web lack some desktop-only features such as screen-share audio on Linux [M]. Keep Electron only where the desktop client matters (VS Code, Obsidian, local-file apps), and treat those through their own extension points.

## 4. Non-web native apps (GTK/Qt)

- GTK CSS: GTK reads `$XDG_CONFIG_HOME/gtk-4.0/gtk.css` (and `gtk-3.0/gtk.css`) at init [V, docs.gtk.org CssProvider]; this is what `compositor/gtk.css` already uses for the traffic-light buttons. Does it reload live? The [V] part: GtkCssProvider reloads automatically on changes to `prefers-color-scheme`, `prefers-contrast`, `prefers-reduced-motion`; not on file change. A running app does NOT watch the file [M, I found no counter-evidence]. Practical hack [U, test in the VM]: toggling `gsettings set org.gnome.desktop.interface color-scheme prefer-dark` -> `default` -> `prefer-dark` (or any of the three settings above) triggers a reload of every GTK4 app's stylesheets, giving a "live" apply; the shell can call this after saving gtk.css. GTK3 apps: `gtk-3.0/gtk.css` picked up at start; theme-name change via gsettings re-reads [M].
- GTK Inspector: `GTK_DEBUG=interactive app` (or Ctrl+Shift+I / Ctrl+Shift+D when `gtk-enable-inspector` allowed) has a CSS tab where edits apply immediately per app run. Doc: https://docs.gtk.org/gtk4/running.html [M, not opened this session]. Good for the agent to iterate a rule, then copy it to gtk.css.
- libadwaita apps (e.g. GNOME apps on Omarchy) honour `@define-color` overrides in gtk.css for accent/window colours but ignore much theming; they are not freely restylable [M].
- Qt: `QT_QPA_PLATFORMTHEME=qt6ct` (or kvantum) and `QT_STYLE_OVERRIDE=kvantum`; palette/style apply at app start, not live (qt6ct reloads colours for running apps on config save [U, I recall it does]). Per-app QSS only via `app.setStyleSheet` inside the app, so out of reach except by `LD_PRELOAD`-style hacks. Kvantum themes are text files, good enough for colour-level restyle on relaunch, consistent with CLAUDE.md "colour level, on relaunch".
- AT-SPI (accessibility bus): read the widget tree and invoke actions (`do_action`, `set_text`) in GTK3/4, Qt (with `QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1`), Chromium/Electron (needs accessibility enabled, e.g. `--force-renderer-accessibility`), Firefox [M]. Tools: `at-spi2-core`, python `pyatspi`/`gi.repository.Atspi`, Accerciser to browse. Fits the model exactly: each toolkit window is a surface `app:<id>`, the adapter maps a role/name query to a Record (e.g. kind `window`/`media`/`list`) and exposes actions (`click`, `focus`, `type`). Caveats: GTK4 accessibility is weaker than GTK3 until GTK 4.14+ added AccessKit-like AT-SPI work [U]; labels are not stable across versions; Wayland gives no global input injection, so actions must go through AT-SPI `do_action` or the compositor, not synthetic keys. Reading is robust; writing is patchy.
- Realistic for native apps: colour/CSS on relaunch (or the gsettings toggle), and AT-SPI adapter for a short list of apps. Do not go deeper.

## 5. Recommended layered architecture

Principle: three mechanisms in total, one bus.

```
                      views / bindings (wheel HUD, launcher, bar)   <- vibeOS shell, action names only
                                     |  INTEROP v0 JSON lines
                         bus.sock  (bus/vibeos-bus)
        ______________________|________________________________________
        |                         |                         |
 L1 web adapter host        L2 app-native adapters     L3 AT-SPI adapter
 (extension + native host   (VS Code ext, Obsidian     (GTK/Qt apps; read
  [+ optional CDP agent])    plugin/snippets)           record, do_action)
        |
 Chrome windows, incl. every `--app` web app (Slack, M365, Claude, GitHub) and
 PWAs; Electron/Tauri website-wrappers are replaced by these.
```

Mapping to the adapter model (research/adaptive-ui-spec.md):
- Surface ids: `web:<host>` (L1; each tab announces itself), `app:vscode` / `app:obsidian` (L2), `app:<desktop-id>` (L3), `shell` (existing).
- Adapter = JSON in `adapters/<host>.json` (SPEC.md section 2) for web; a small extension/plugin per native app that speaks the same envelope; a Python script per AT-SPI app. Records validate against kind schemas (`chapter`, `video`, plus new vibeOS kinds e.g. `thread`, `message_list`, `window`). Actions are names only.
- RESTYLE is a second adapter section, not a record: `{host, css, js?}` in the same JSON file so a single file per site covers both extract and style. (This is an addition to the adapter config shape; it must go through the INTEROP/SPEC change rule: bump version, changelog, both sides.)
- Live loop: bus daemon (or native host) watches `adapters/` with inotify; on change sends `{"v":0,"type":"adapter","host":...,"config":...}` (new message type; unknown types are dropped by old receivers, per INTEROP rules, so safe) to the extension; the extension re-applies without reload. Undo = git revert; the watcher pushes the reverted file. This also answers SPEC.md's open question "how adapter files reach the extension without a rebuild".
- CDP as a dev-time accelerator behind the same bus: a `cdp-agent` process (Python, websocket) attached to a throwaway-profile Chrome or to an Electron app started with `--remote-debugging-port`, used by the vibe agent to try CSS/JS and screenshot via `Page.captureScreenshot`; result is committed as an adapter file. Not in the standing path, so the security cost stays small.

Order of attack (smallest set first):
1. Browser L1, restyle only (days not weeks). Skip record extraction at first; prove the loop.
2. Move Omarchy web apps onto L1 by checking they share the extension's profile (section 1.4).
3. L2 for VS Code and Obsidian via their native live mechanisms (no new infra).
4. L3 only on demand.

### First concrete step (build this)
"Live site CSS through the existing bus":
1. In the VM, check how web apps launch: `cat $(which omarchy-launch-webapp)`, `ps -ef | grep -- '--app='`, `ls ~/.config/google-chrome*`. Record the answers (profile, browser binary, flags). Decide shared-profile vs per-app profile.
2. Add `adapters/github.com.json` containing `{"host":"github.com","style":{"css":"body{background:#101010}"}}` plus the extension code path: on `adapter` bus message -> `chrome.scripting.insertCSS` (and `removeCSS` of the previous revision) to every matching tab, and on tab load ask the host for the current config. Keep `userScripts` out of step 1.
3. Bus: add file watching for `adapters/` and a `adapter` message type (INTEROP v0.1 changelog line; update every reader in the same change). Extend `bus/test_bus.py` with a case for it.
4. Load the unpacked extension in the VM's Chrome (one manual step by the owner: chrome://extensions > Load unpacked; also approve native messaging host JSON in `~/.config/google-chrome/NativeMessagingHosts/`). [U: confirm the host manifest path and that `com.vibeos.bus.json` already lists the extension id.]
5. Verify in the VM, in this order:
   a. `vm/vm sh 'google-chrome --app=https://github.com &'`, then `vm/vm look base`; confirm default look.
   b. Edit `adapters/github.com.json` (change the colour) via `vm/vm sh`/push; `vm/vm look after`; confirm the colour changed in the `--app` window and not only in a normal tab. This answers "do extensions apply in --app windows".
   c. Measure edit-to-visible: log timestamps in the host (file mtime) and in the content script (insertCSS resolved); target < 150 ms. Add to `dev/vibe measure` style script.
   d. Undo: `git revert` the file, `look` again; style disappears with no reload.
   e. Negative check: open a second Chrome profile window and confirm it is unaffected (isolation of the mechanism).
6. Only after this works, the CDP dev agent: launch `google-chrome --user-data-dir=/tmp/vibe-cdp --remote-debugging-port=9222 --app=URL`, `curl 127.0.0.1:9222/json/version` (also re-confirms the Chrome 136 rule: omit `--user-data-dir` and observe the port not opening), run `Page.captureScreenshot`.

## 6. Open items for the owner or a follow-up
- Confirm Omarchy 4.6.1's actual web-app launch command and browser (Chromium vs Google Chrome; the ARM image may ship Chromium only, since Google Chrome has no official Linux ARM build [M]. That would also make `--load-extension` available).
- Per-app Electron fuse and `--remote-debugging-port` results (commands in 2.1).
- GTK stylesheet reload trick via gsettings (4).
- Whether native messaging works from `--app` windows (it should, same extension).

## Sources index
- https://developer.chrome.com/blog/remote-debugging-port
- https://github.com/trycua/cua/issues/2916
- https://developer.chrome.com/blog/chrome-devtools-mcp-debug-your-browser-session
- https://developer.chrome.com/docs/extensions/reference/api/userScripts
- https://developer.chrome.com/docs/extensions/reference/api/scripting
- https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging
- https://www.electronjs.org/docs/latest/tutorial/fuses ; https://github.com/electron/fuses ; https://www.electronjs.org/blog/statement-run-as-node-cves
- https://learn.omacom.io/2/the-omarchy-manual/63/web-apps ; https://phoronix.com/news/Omarchy-Faster-Web-Browser ; https://github.com/basecamp/omarchy/discussions/2468 ; https://forum.hypr.land/t/can-i-set-a-webapp-to-open-in-a-specific-browser/917
- https://docs.gtk.org/gtk4/class.CssProvider.html ; https://docs.gtk.org/gtk4/running.html
- https://help.obsidian.md/Extending+Obsidian/CSS+snippets ; https://code.visualstudio.com/docs/getstarted/themes

## Checked in the VM (2026-12-21, after this report)

- The browser is Google Chrome 159.0.8154.58 (`google-chrome` package, `/usr/bin/google-chrome-stable`), not Chromium: the claim above that Chrome has no ARM Linux build is wrong for this image.
- `omarchy-launch-webapp URL` runs the default browser's Exec with `--app=URL` and no `--user-data-dir` (via `omarchy-cmd-browser-handoff`, else `uwsm-app`). So web apps (Slack, Claude, Microsoft 365, ...) share the owner's default Chrome profile: an extension installed there covers the browser and every web app window. Still to check by experiment: content scripts in `--app` windows (expected to run).
- Branded Chrome 159 ignores `--load-extension` (confirmed). `Extensions.loadUnpacked` over CDP works in a non-default profile with `--enable-unsafe-extension-debugging` (`browser/dev-chrome`).
- Site CSS via the extension: tab and `--app` window, applied live in ~60 ms save-to-visible (including up to ~45 ms of screenshot polling), removed live when the file is deleted.
- Electron probes (launched through Hyprland so the session env is set; from bare SSH they start with no window): VS Code (`code`) and Obsidian open a CDP port with `--remote-debugging-port`; injecting a `<style>` with `Runtime.evaluate` restyled VS Code live. Claude desktop refuses to start: "refusing to start — a debugging or network-override switch is present on the command line".
