# Desktop shell UX: what makes it good day to day

Dark mode only. Target: macOS-like polish on Quickshell/Hyprland.

**Provenance.** [S] means verified in a fetched source this session. [C] means convention or recollection of macOS behaviour; verify before treating it as fact. Apple HIG pages (developer.apple.com/design/human-interface-guidelines/*) are JS-rendered and returned no body text to the fetcher, so all HIG numbers below are [C]. Check them by eye against a real Mac. Sizes are logical px.

Sources actually read:
- NN/g response times: https://www.nngroup.com/articles/response-times-3-important-limits/
- GNOME HIG notifications: https://developer.gnome.org/hig/patterns/feedback/notifications.html
- Apple tiling help: https://support.apple.com/guide/mac-help/mchl9674d0b0/mac
- WCAG 2.2 pause/stop/hide: https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html
- Caelestia shell README: https://github.com/caelestia-dots/shell
- end-4 dots-hyprland: https://github.com/end-4/dots-hyprland
- Tiling shortcut round-ups: https://www.macrumors.com/2024/06/12/macos-sequoia-window-tiling/ , https://tidbits.com/2024/11/08/how-to-tame-sequoias-window-tiling/

## 0. Governing principle: latency budget [S]

NN/g: 0.1 s feels instant and the result alone is enough feedback. 1 s keeps the user's flow of thought. Past 1 s they need a visible "working" cue. Past 10 s they need progress and cancel.
- Every hover, press and key response should land in under 100 ms. Animations may continue after that, but state must change on the first frame.
- Launcher open to first painted frame: under 100 ms. Keep the window created and hidden, and toggle visibility. Do not construct it on each open.
- Anything over 1 s (Wi-Fi connect, app launch) gets a spinner or bouncing icon. Dock apps bounce while launching.
- Run animations on wall-clock time (Qt `Animation` does), not per-frame increments. NN/g says the same.

## 1. Prioritized features

### P0: the desktop feels broken without these

**P0.1 Notifications: banners and notification center**
- Why: GNOME HIG says to use them for events that matter while the user is in another app, to limit high-volume apps, to give a way to reduce them, to remove stale ones, and to allow at most 3 action buttons [S]. Caelestia ships timeouts, grouping, click actions and a DND toggle [S].
- Implement the freedesktop `org.freedesktop.Notifications` server. Quickshell has `NotificationServer`. The `urgency` hint and `expire_timeout` must be honoured. Never run two notification daemons (see mistakes).
- Banner:
  - Top-right, 16 px below the menu bar bottom and 12 px from the right edge. Width 344, min height 64, radius 16.
  - Content: 36 px app icon (radius 8), 13/600 title, 13/400 body capped at 2 lines with ellipsis, 11/400 secondary time and app name.
  - Padding 12. Stack gap 8.
  - Max 3 visible. Older ones collapse behind the top banner, offset 6 px and scaled 0.96.
  - Material: blur plus about 78% black tint (see section 2).
- Timeout [C]: 5 s for normal, 0 (sticky until acted on) for critical, 3 s for low. Respect an app's `expire_timeout` when it is greater than 0, clamped to 3 to 15 s for non-critical.
- Hover pauses the timer, and the timer resets on mouse-out with 2 s remaining. Keyboard focus pauses it too. WCAG: content that starts automatically needs a pause mechanism [S].
- Interactions:
  - Click the body: run the default action (focus the app), then dismiss.
  - Hover reveals a small close "x" at top-left (20 px circle). A right-click or two-finger swipe right dismisses (translate plus fade, 180 ms).
  - Action buttons in a row at the bottom, 28 px tall, max 3. Do not duplicate the default action as a button [S].
- Grouping: by app in the notification center. A group shows the latest item plus a "N more" count and expands on click (240 ms). A per-group "clear" x button, plus a global "Clear All".
- Notification center: right-edge panel 360 wide, full height minus the menu bar. Opens on a menu-bar clock click or Super+N, with a 280 ms slide. Sections are Notifications on top and widgets below (calendar, now playing). Group header 13/600.
- DND: suppresses banners but still stores them in the center. The menu bar shows a crescent icon when on. Critical may be allowed through via a setting. Auto-off options: 1 h, until tomorrow.
- Drop on fullscreen or when DND is on. Do not drop silently: store them.
- Persist notification history in a file so a shell reload (which the vibeOS dev loop does constantly) does not lose it. The notification server itself must survive reload, or apps will see errors. Keep the `NotificationServer` in a singleton that is not recreated on each reload if possible.

**P0.2 Volume and brightness OSD**
- Why: immediate feedback for a hardware-key action is the 0.1 s rule [S]. Caelestia ships an OSD with a hide delay [S].
- Spec [C]: 200x200 rounded square (radius 18), centered horizontally, 120 px up from the bottom of the screen. Icon 64 px (speaker waves change with level, muted slash), below it a 6 px-high pill bar, 140 px wide, filled white on a 25% white track. A 16-step quantised feel is optional.
- Show on change, hold 1500 ms after the last change, fade out 250 ms. Repeating keys extend the timer and never restack. Fade in 120 ms.
- Keys: XF86AudioRaiseVolume/Lower step 5% (Shift 1%), Mute toggles, XF86MonBrightnessUp/Down step 5%, plus the keyboard backlight. Bind with `bindel` (repeat plus locked) in Hyprland.
- Show the OSD for caps lock, mic mute and output device changes too.
- OSD must not take focus (`WlrLayershell.keyboardFocus: None`) and should be click-through (empty input mask).

**P0.3 App switcher (Super+Tab)**
- Why: this is the most-used keyboard flow on a desktop. macOS semantics are well known [C].
- Hold-Super cycling semantics:
  1. Super+Tab opens a centered HUD and selects the previous (second most recent) app, not the current one.
  2. While Super stays held, each Tab advances, Shift+Tab goes back, and arrow keys, mouse hover and click also select.
  3. Releasing Super commits the selection and raises that app's most recent window.
  4. Esc cancels. `Q` quits the selected app and `H` hides it.
  5. A quick tap (under 250 ms, no second Tab) switches to the previous app instantly without showing the HUD. This is the Alt-Tab flip. Show the HUD only after 150 ms of hold so quick flips do not flicker.
  6. Super+` cycles windows of the current app.
- Order by MRU (most recently used), not by workspace position. MRU is the heart of why it feels right.
- Visuals: a horizontal strip of 96 px icons in 128x128 cells (gap 8), radius 22 for the selection ring (white 25% fill), HUD radius 28 with blur, app name 13/500 below the strip. If more than about 10 apps, scroll or wrap at screen width minus 128.
- Hyprland implementation: a submap. Super+Tab enters the `vibeos-switcher` submap, whose Tab binds send IPC and whose Super release (`bindr`) commits and resets the submap. This is the same pattern as the existing `vibeos-wheel` submap. Verify with real key events, not synthetic.
- Window order data: Hyprland `focusHistoryID` from `hyprctl clients -j` is MRU. Quickshell's `Hyprland.toplevels` plus `lastIpcObject` can read it.

**P0.4 Window snapping and tiling**
- Why: Sequoia's tiling is the reference, and these are the actual shortcuts [S, Apple help]:
  - Drag to a screen edge gives a half. Drag to a corner gives a quarter. Hold Option while dragging to tile, per [macrumors](https://www.macrumors.com/2024/06/12/macos-sequoia-window-tiling/).
  - Keyboard: Fn-Control-F fill, -C center, -R return to the previous size, -Left/Right/Up/Down halves. Corners and quarters have no default shortcut, which is a known complaint ([tidbits](https://tidbits.com/2024/11/08/how-to-tame-sequoias-window-tiling/)).
- vibeOS spec:
  - Super+Ctrl+Left/Right/Up/Down gives halves. Super+Ctrl+U/I/J/K gives quarters. Super+Ctrl+Return gives fill (maximize, not fullscreen). Super+Ctrl+C centers (about 60% of the usable area). Super+Ctrl+Z restores the previous geometry (store it before each snap).
  - Pressing the same half again could cycle 1/2, 2/3, 1/3 (Rectangle behaviour, optional, P2).
  - Drag: hover within 8 px of an edge (24 px at corners) for 150 ms and show a translucent preview rectangle (white 12% fill, 1.5 px white 35% border, radius 10) animating from the window rect to the target in 180 ms. Release to commit.
  - Gap: 8 px between tiles and 8 px to the screen and dock edges. Reserve the menu bar via layer-shell exclusive zone so snapped windows never go under it.
  - Respect the dock: floating dock overlaps, so keep the work area free of it unless the dock auto-hides.
- Hyprland: floating windows plus `hl.dsp.window.move` and `resize` dispatchers with computed rects (check names in `research/hyprland-0.57.2-lua-api.md`). Drag detection needs a cursor poll or `hyprctl cursorpos`, or use Hyprland's own drag and compute the preview from `cursorpos` in a Quickshell timer (16 ms) while `mouse:272` is held.

### P1: makes it feel like a complete OS

**P1.1 Control Center**
- Why: one place for the common toggles. Caelestia ships quick toggles (Wi-Fi, Bluetooth, mic, DND, game mode, VPN) [S].
- Opens from a menu-bar icon (top right). Panel 336 wide, radius 20, 12 px padding, 12 px gap, anchored 6 px under the menu bar and 8 px from the right edge. Open with 180 ms fade plus 8 px slide, and close on outside click or Esc.
- Layout [C] (macOS):
  - Top-left connectivity block (2 rows): Wi-Fi tile and Bluetooth tile, plus AirDrop-equivalent or VPN. Each tile is a circular 32 px icon in a 70 px-high cell. On is accent filled, off is 18% white fill. Tapping the icon toggles. Tapping the label or chevron expands a detail list (SSID or device list, 220 ms height animation).
  - Do Not Disturb tile, with a crescent icon and "Focus" label, beside it.
  - Sliders: Display (brightness) and Sound (volume), each full width, 28 px tall, radius 14, with the icon embedded at the left. The fill is white-ish, and the thumb is the fill edge. The Sound slider has a device-picker chevron.
  - Now Playing tile at the bottom: 56 px artwork, title 13/600, artist 12/400 secondary, then prev, play/pause and next. Hide it if there is no MPRIS player. Update live via Quickshell `Mpris`.
- Slider interaction: click anywhere to jump, drag to scrub, scroll wheel 2% per notch, arrow keys 5%, and double-click to reset is not needed. Update the underlying value while dragging (throttle `wpctl` or `brightnessctl` calls to 30 ms), not on release.
- Every tile must have a keyboard focus ring and be reachable by Tab.
- Network backend: `nmcli` or NetworkManager D-Bus, Bluetooth via `Quickshell.Bluetooth`, audio via `Quickshell.Services.Pipewire`. Do not shell out for audio in a polling loop.

**P1.2 Spotlight-style launcher**
- Why: Raycast and Alfred set expectations: instant open, results ranked by frecency (frequency plus recency), a keyboard-only flow and calculator or unit inline results. Caelestia does fuzzy app search plus action commands (calculator, lock, sleep, wallpaper) [S]. The vibeOS launcher exists. Improve it:
  - Rank by frecency and cache it to disk. Typing "ff" to get Firefox should work (fuzzy plus acronym).
  - Window 680 wide, placed about 22% from the top, radius 18. Input row 56 px high at 22/400. Result row 44 px, radius 10, selection white 12%. Max 8 rows visible. Show the shortcut hint (Return, then Cmd+Return = reveal) at the right.
  - Return runs, Esc closes, Up/Down move, Ctrl+N/P also move, Tab completes. Shift+Return secondary action.
  - Inline: math (`2+2`), unit and currency, clipboard history, emoji (the Caelestia fork list shows emoji picker and clipboard history are valued [S]).
  - Section headers (Applications, Actions, Windows) 11/600 uppercase secondary. No results shows a "Search the web" fallback.

**P1.3 Mission Control (overview)**
- Why: end-4 lists an Overview with live previews of open apps as a headline feature [S].
- Trigger: Super+Up or a 3-finger swipe up (Hyprland gestures) or F3. Open 250 ms ease-out, with windows animating from real positions to a grid (scale to fit, 24 px gutters, titles under each at 12/500).
- Top strip of workspaces ("Spaces") 160 px high, thumbnail radius 10, selected has a 2 px white 70% ring, "+" to add. Drag a window thumbnail onto a space to move it.
- Click selects and exits. Esc exits. Hover highlights with a 2 px ring and a window close button at top-left.
- Use `ScreencopyView` (Quickshell) for live thumbnails, throttled to 10 fps when the overview is open and off otherwise.

**P1.4 System menu (Apple menu equivalent)**
- Left-most menu bar item. Items in order [C]: About This Computer, divider, System Settings…, divider, Sleep, Restart…, Shut Down…, divider, Lock Screen (Super+Ctrl+Q), Log Out <user>… (Super+Shift+Q).
- Destructive actions (Restart, Shut Down, Log Out) confirm in a dialog with a 60 s countdown, default button is the safe one, and show the "Cancel" first. Sleep and Lock do not confirm.
- Per CLAUDE.md, keep the lock screen out of the live-edit loop. Use hyprlock (a separate process), not Quickshell's session lock.
- Caelestia exposes these as session controls (logout, shutdown, hibernate, reboot) [S].

**P1.5 Menu bar polish**
- Height 28 px (Notch-less macOS is 24 pt, but 28 is easier to hit on Linux scale 1). Bar background 55% black blur, text 13/500. Item hit area is the full 28 px height with 8 px side padding, never just the glyph.
- Right side status items in this order: tray, DND (only when on), Wi-Fi, Bluetooth (when connected), battery with percent, volume, Control Center, clock. 12 px gap between status icons. Clock "Sun Dec 20  4:07 PM" at 13/500, click opens the notification center.
- Click a menu-bar popover item, then hover another: the open popover switches with no extra click (macOS menu tracking).
- Caelestia bar status items include network, Bluetooth, battery, audio, mic and keyboard layout [S]. Add a privacy dot (orange mic, green camera) when PipeWire reports capture streams.

**P1.6 Reliability of shell state across reloads**
- Persist: launcher frecency, notification history, DND state, dock pins, last volume. Write atomic JSON to `~/.local/state/vibeos/`. A reload that forgets state makes the live-edit loop feel hostile.

### P2: nice to have

- Lock screen with hyprlock plus Touch ID-style fingerprint (Caelestia supports fingerprint and Howdy face auth [S]). Keep outside the live loop.
- Idle management: dim at 5 min, lock at 10, display off at 15, with inhibitors for audio, fullscreen video and charging (Caelestia has these [S]).
- Battery alerts at 20% (banner) and 10% (critical, sticky).
- Game mode: disable animations, blur and shadows with one toggle (Caelestia ships it [S]). Cheap in Hyprland via `animations.enabled` and `decoration.blur.enabled`.
- Screenshot UI (Super+Shift+4 region, 3 full, 5 window and recording), a floating thumbnail at the bottom-right for 5 s.
- Hot corners, clipboard history panel, emoji picker, keybind cheat sheet (end-4: Super+/ [S]).
- Wallpaper-driven accent colour (end-4 does material theming from wallpaper [S]). Optional because the accent should stay predictable.
- Desktop widgets, per-monitor config, dock auto-hide.
- Cheatsheet on first run so features are discoverable.

## 2. Visual polish rules (dark, macOS-like)

All values are [C] unless marked. Define each as a token in `shell/Theme.qml`.

**Radii.** Window 12 (macOS 26 uses about 16 to 26, pick one and hold it). Menu bar popovers and menus 10. Panels (Control Center, notification center) 20. Banners 16. Launcher 18. Buttons and rows 8 to 10. Dock 22 (outer) with icons at 14 to 16% of icon size squircle. Slider 14 (half height). Concentric rule: inner radius = outer radius minus padding.

**Spacing scale.** 2, 4, 6, 8, 12, 16, 20, 24, 32. Use only these. Control Center cells 12 gap. Row padding 8 x 12. Panel padding 12 to 16.

**Typography.** Use Inter or SF Pro if licensed (Inter is the practical choice on Linux), with `font.kerning` on. macOS text styles [C]: body 13/400 (line 16), headline 13/600, callout 12, subheadline 11, footnote 10, title3 15, title2 17, title1 22, large title 26. Menu bar 13/500. Clock 13/500 with tabular figures (`font.features`/`font.tabularNumbers`). Secondary text is 11 to 12. Do not go under 10. Secondary label colour = white at 55%, tertiary = white at 30%.

**Colour (dark).**
- Window base #1E1E1E to #232323. Elevated panels #2A2A2C. Primary text white 92%, secondary 60%, tertiary 35% (white-on-dark at 92% reads softer than 100% and cuts halation).
- Separators: white 10%.
- Accent: pick one (e.g. #0A84FF, the macOS dark blue) and use it only for selection, focus rings, on-state toggles.
- Hover fill white 8%, pressed 14%, selected row white 14% (or accent at 90% for menus).
- Destructive red #FF453A. Success #32D74B. Warning #FF9F0A.

**Translucency and blur.**
- Menu bar: tint rgba(20,20,22,0.55) over blur 30 px, saturation boost 1.4.
- Popovers, Control Center, banners: tint rgba(30,30,32,0.72), blur 40 px.
- Dock: tint rgba(40,40,44,0.35), blur 30 px, 1 px inside stroke white 12%.
- Launcher: tint rgba(28,28,30,0.78), blur 50 px.
- Each surface gets a 1 px inner highlight stroke (white 10 to 15%) to separate it from the wallpaper, as it does on macOS.
- Hyprland: use `layerrule = blur` on the Quickshell namespaces plus `ignorealpha` (check 0.57 Lua form in the reference) so only the translucent part is blurred. Without `ignorealpha`, a transparent window edge gets a blurred rectangle.
- Reduce Transparency setting: swap to opaque #242426. Make it a `Config` switch. Apple's guidance says to test with Increase Contrast and Reduce Transparency [C].
- Legibility rule: text on a material must reach 4.5:1 against the worst-case wallpaper behind it. Test with a white wallpaper.

**Shadows.**
- Focused window: 0 20px 50px rgba(0,0,0,0.5) plus a 1 px outer stroke black 40%. Unfocused: 0 8px 24px rgba(0,0,0,0.3). Hyprland `decoration.shadow` range 40, power 3, offset 0 14 (verify in the Lua reference).
- Popovers: 0 10px 30px rgba(0,0,0,0.45). Banners: 0 6px 20px rgba(0,0,0,0.4). Do not stack large shadows on the menu bar.
- Qt: use `MultiEffect` with a blurred rect shadow, not `DropShadow` (slow). Cache it with `layer.enabled` only on static surfaces.

**Motion.**
- NN/g's limit: state change by 100 ms, and animations 100 to 400 ms [S for the 0.1 s, C for the rest].
- Durations: hover 100 ms, press 80 ms, toggle 150 ms, popover open 180 ms (close 120), banner in 280 ms (out 200), panel slide 280 ms, overview 250 ms, window open 200 ms, workspace switch 220 ms, dock magnification 120 ms follow. Exits are about 30% faster than entrances.
- Easing: standard `cubic-bezier(0.2, 0, 0, 1)` (Qt `Easing.BezierSpline` `[0.2,0,0,1,1,1]`) for most. Spring-like overshoot `cubic-bezier(0.34,1.56,0.64,1)` only for the dock bounce and the launcher scale-in (0.96 to 1). Never linear, never `OutBounce`.
- Animate only transform and opacity where possible. Animating width, height or blur radius on a live-blurred surface is the main source of stutter.
- Reduced motion (Apple says to swap large sweeping motion for fades [C], WCAG 2.2.2 requires a pause for auto-updating or moving content [S]): provide a `Config.reduceMotion` that sets all durations to 0 except opacity at 100 ms, and disables dock bounce, parallax, and the overview zoom. Read GNOME's `gtk-enable-animations` via gsettings as the default.

**Hover, focus, active states.**
- Every interactive element has hover, pressed, focus and disabled states. Hover 100 ms.
- Keyboard focus ring: 2 px accent at 70% opacity with 2 px offset, shown only for keyboard navigation (like `:focus-visible`), never on mouse click.
- Cursor: pointing hand is not used on macOS for buttons, only links. Use the default arrow.
- Pressed state scales to 0.97 on tiles and buttons (80 ms).
- Menu items highlight on hover with accent fill and white text, with no delay. Submenus open after 200 ms of hover.

**Dock (existing).** Icon 52 base, magnification to 80 over a Gaussian falloff of about 3 neighbours, with 8 px gaps. Running indicator is a 4 px dot 4 px under the icon. Launch bounce is 3 bounces of 16 px. Tooltips appear 400 ms after hover on a label pill.

**Accessibility.**
- Contrast: body text 4.5:1 minimum, large text and icons 3:1 (WCAG 1.4.3 and 1.4.11). Secondary white 60% on #1E1E1E gives about 6:1, fine. Tertiary 35% fails for body text, so use it only for disabled or decorative text.
- Everything reachable by keyboard: Tab or arrows in every panel, Esc closes the topmost layer, Return activates, and focus returns to where it was on close.
- Never rely on colour alone (DND on, mute) so pair it with an icon shape change.
- Text scaling: derive all sizes from one `Theme.scale` multiplier so Hyprland scale 1.25 or 1.5 does not break layouts.
- Touch or HiDPI: minimum hit target 28 px (44 for touch).
- Screen readers on Wayland are weak. Expose accessible names where Qt allows (`Accessible.name`).
- Auto-timeouts must be pausable (banners, OSD) [S, WCAG].

## 3. Common mistakes custom Linux shells make

1. **Two notification daemons or a missing one.** Omarchy autostarts mako and its own Quickshell. Only one can own `org.freedesktop.Notifications`. Kill the others in the autostart (CLAUDE.md already flags the duplicate Omarchy shell).
2. **Notifications that vanish on shell reload**, or get dropped because the server restarted. Persist history.
3. **No keyboard path** for panels. Mouse-only Control Center and popovers force a reach for the mouse.
4. **Popovers that do not close** on outside click, Esc or focus loss, or that steal focus from the app and never give it back. Fix with a full-screen transparent click-catcher layer (or `HyprlandFocusGrab`) and by restoring focus.
5. **Layer surfaces that block input** (an invisible full-width panel eating clicks, OSD that takes focus). Always set input regions and `keyboardFocus: None` for passive surfaces.
6. **Blur that tints wrongly**: missing `ignorealpha`, so every layer gets a blurred rectangle, or blur on huge windows costing 20% GPU. Use blur on small surfaces only and disable it in game mode.
7. **Animations that block interaction**: launcher or switcher that ignores keystrokes until the animation ends. Accept input on frame 1, and queue keys typed during open.
8. **Switcher ordered by position, not MRU**, and selecting the current window first. Both make Alt-Tab feel wrong.
9. **Tiny or inconsistent hit targets**: bar icons with 16 px hit areas. Use full-height targets.
10. **Inconsistent radius, spacing, blur and fonts between modules**. This is the biggest "uncanny" tell. All values come from Theme tokens, with no literals in modules.
11. **Poll-based status** (`sleep 1` shell loops for volume, battery). Use event APIs (PipeWire, UPower, NetworkManager D-Bus, MPRIS). Polling causes lag and CPU burn.
12. **No state feedback** for slow operations (Wi-Fi connecting, app launching): the user clicks twice. Show spinners after 1 s [S, NN/g].
13. **Low contrast "aesthetic" text** over blur and bright wallpapers. Test with a white wallpaper.
14. **Exit paths missing**: no visible way to restart the shell, kill a crashed bar or recover from a bad AI edit. Keep a TTY-safe keybind (`Super+Ctrl+Shift+R` to restart the shell, and a git or snapshot revert) outside the QML that the agent edits. This matches CLAUDE.md's reliability principle.
15. **Everything on at once**: configuration explosion. Ship good defaults. Caelestia and end-4 are praised mostly for cohesive defaults plus theming, not option counts (inferred from their README feature lists [S], no direct user-praise source was found).
16. **Lock screen inside the live-reloading shell** (per CLAUDE.md: Quickshell session-lock crashes). Use hyprlock.

## 4. Suggested build order

1. Notification daemon and banners, then OSD (shared infrastructure: a layer-shell popup with timers and a pause-on-hover helper).
2. App switcher (submap plus MRU), then snapping (keyboard first, drag preview second).
3. Control Center, then notification center and DND, then the system menu.
4. Mission Control.
5. Token and motion audit across all modules: radii, spacing, durations from `Theme.qml`, plus `reduceMotion` and `reduceTransparency` switches in `Config.qml`.

## 5. Gaps in this research

- Apple HIG values (menu bar height, text style sizes, material blur radii) were not retrievable. Everything marked [C] should be compared against a real macOS screenshot.
- No direct user-review source for Caelestia or end-4 was found, only their feature lists. Not verified: which features users praise most.
- Not researched this session: Raycast and Alfred design articles, KDE HIG, the freedesktop notification spec's exact timeout semantics (https://specifications.freedesktop.org/notification-spec/latest/), HyprPanel, DankMaterialShell, Ax-Shell.
