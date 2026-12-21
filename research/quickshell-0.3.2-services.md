# Quickshell 0.3.2 service APIs (as installed in the vibeos VM)

Source of truth: `/usr/lib/qt6/qml/Quickshell/**/*.qmltypes` on the VM (package `quickshell 0.3.2.r7.g2b4501a-15`), cross-checked with quickshell.org/docs (v0.3.0 pages) and with Omarchy's own Quickshell shell in `/usr/share/omarchy/shell` (a working reference, MIT-ish, worth reading: `plugins/notifications/Service.qml`, `plugins/lock/Service.qml`, `plugins/bar/widgets/Tray.qml`, `plugins/panels/audio/Panel.qml`).
Verified-by-reading = names copied from qmltypes. Nothing below was run in the VM (read-only session) unless stated.

Legend: `(ro)` read-only. Types are Qt types. "Model" = `UntypedObjectModel`, use as `model: Foo.items` in a `Repeater`/`ListView`, or `.values` for a JS array.

Modules present: Quickshell (core), Quickshell.Io, Quickshell.Widgets, Quickshell.Wayland, Quickshell.Hyprland, Quickshell.I3, Quickshell.WindowManager, Quickshell.X11, Quickshell.DBusMenu, Quickshell.Networking, Quickshell.Bluetooth, Quickshell.Services.{Notifications, Pipewire, Mpris, UPower, SystemTray, Polkit, Greetd, Pam}.

---------------------------------------------------------------------------

## 1. Notifications  `import Quickshell.Services.Notifications`

**NotificationServer** (owns `org.freedesktop.Notifications` on the session bus while alive)
- props: `keepOnReload: bool` (default true: re-emits notifications after reload, flagged `lastGeneration`), `bodySupported` (true), `bodyMarkupSupported`, `bodyHyperlinksSupported`, `bodyImagesSupported`, `actionsSupported`, `actionIconsSupported`, `imageSupported`, `inlineReplySupported`, `persistenceSupported` (all default false), `extraHints`, `trackedNotifications` (ro Model of Notification)
- signal: `notification(Notification notification)`

**Notification** (not creatable)
- props: `id: uint`, `tracked: bool` (rw), `lastGeneration: bool`, `expireTimeout: double` (seconds; <=0 means server decides), `appName`, `appIcon`, `summary`, `body`, `urgency` (enum `NotificationUrgency.Low|Normal|Critical`), `actions: list<NotificationAction>`, `hasActionIcons`, `resident`, `transient`, `desktopEntry`, `image`, `hasInlineReply`, `inlineReplyPlaceholder`, `hints: QVariantMap`
- signal: `closed(NotificationCloseReason reason)` (`NotificationCloseReason.Expired|Dismissed|CloseRequested`)
- methods: `expire()`, `dismiss()`, `sendInlineReply(string replyText)`

**NotificationAction**: props `identifier`, `text`; method `invoke()`.

Gotchas (docs + type info):
- Capabilities are only advertised hints; markup/links/images can still arrive. Render `Text { textFormat: Text.PlainText }` if you do not want markup.
- A notification is dropped unless `notification.tracked = true` in the handler. Once tracked it appears in `trackedNotifications` until `dismiss()`/`expire()`/closed by the app.
- `replaces_id` updates mutate the same Notification object (property change signals); `onNotification` fires only for new objects. Bind to properties rather than snapshotting.
- With `keepOnReload: true`, after a shell reload old notifications re-emit with `lastGeneration == true`; skip toasting those to avoid double popups. Omarchy sets `keepOnReload: false`.
- Expiry timers are NOT done by the server: you must call `expire()` yourself (Timer) if you want auto-hide; `expireTimeout` is just the app's requested value.
- Only one process can own the bus name; a second NotificationServer (or mako/dunst) fails to register.

```qml
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Scope {
  NotificationServer {
    id: server
    keepOnReload: false
    actionsSupported: true
    bodyMarkupSupported: true
    imageSupported: true
    persistenceSupported: true
    onNotification: n => { n.tracked = true }   // REQUIRED to keep it
  }
  // Render:  Repeater { model: server.trackedNotifications ... delegate uses modelData.summary/body/actions }
  // Buttons: modelData.actions[i].invoke(); modelData.dismiss()
}
```

---------------------------------------------------------------------------

## 2. Pipewire  `import Quickshell.Services.Pipewire`

**Pipewire** (singleton): `defaultAudioSink: PwNode (ro)`, `defaultAudioSource: PwNode (ro)`, `preferredDefaultAudioSink/Source: PwNode` (rw, sets preferred default), `nodes`, `links`, `linkGroups` (Models), `ready: bool`.

**PwNode**: `id: uint`, `name`, `description`, `nickname`, `isSink: bool`, `isStream: bool`, `type: PwNodeType.Flags`, `properties: QVariantMap` (e.g. `properties["application.name"]`, `["media.class"]`), `audio: PwNodeAudio` (null for non-audio), `ready: bool`.
**PwNodeAudio**: `volume: float` (0..1+, linear; rw), `muted: bool` (rw), `volumes: list<float>` per channel, `channels`.
**PwObjectTracker**: `objects: list<QtObject>` (may contain null). **Binds the nodes; unbound nodes do not expose `audio.volume`/`muted` (or they read stale/empty).** Always wrap the nodes you read or write.
**PwNodePeakMonitor**: `node`, `enabled`, `peak` (ro), `peaks` (ro).
**PwNodeLinkTracker**: `node`, `linkGroups` (ro).
Also `PwLink`, `PwLinkGroup`, `PwNodeType`, `PwLinkState`, `PwAudioChannel`.

No dedicated "stream volume" type: per-app streams are nodes with `isStream == true && audio != null` (filter `Pipewire.nodes.values`).

```qml
import Quickshell.Services.Pipewire
Item {
  readonly property PwNode sink: Pipewire.defaultAudioSink
  PwObjectTracker { objects: [ Pipewire.defaultAudioSink, Pipewire.defaultAudioSource ] }
  // read:  sink?.audio?.volume  sink?.audio?.muted
  // write: sink.audio.volume = 0.5 ; sink.audio.muted = !sink.audio.muted
}
```
VM check: `wpctl status` shows sink 55 "Built-in Audio Analog Stereo" vol 0.40 and a source; pipewire, wireplumber, pipewire-pulse all running. CLI fallback: `wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+`, `wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle`.

---------------------------------------------------------------------------

## 3. MPRIS  `import Quickshell.Services.Mpris`

**Mpris** (singleton): `players: Model of MprisPlayer (ro)`.
**MprisPlayer**: 
- identity: `identity`, `desktopEntry`, `dbusName`, `uniqueId: uint`
- state: `isPlaying: bool` (rw), `playbackState` (`MprisPlaybackState.Stopped|Playing|Paused`, rw), `loopState` (`MprisLoopState.None|Track|Playlist`), `shuffle`, `rate`, `volume`, `fullscreen`
- capability flags (ro): `canControl, canPlay, canPause, canTogglePlaying, canSeek, canGoNext, canGoPrevious, canQuit, canRaise, canSetFullscreen, loopSupported, shuffleSupported, volumeSupported, positionSupported, lengthSupported`
- track: `trackTitle, trackArtist, trackArtists, trackAlbum, trackAlbumArtist, trackArtUrl`, raw `metadata: QVariantMap`, `length: double` (seconds), `position: double` (seconds, rw)
- methods: `play() pause() stop() togglePlaying() next() previous() seek(double offset) raise() quit() openUri(string)`
- signal: `ready()`

Gotcha: `position` is not pushed continuously. Poll it: call `player.positionChanged()` from a Timer/`FrameAnimation { running: player.playbackState == MprisPlaybackState.Playing; onTriggered: player.positionChanged() }` (documented pattern; not exercised here). Writing `position` seeks.

```qml
import Quickshell.Services.Mpris
readonly property MprisPlayer player: Mpris.players.values[0] ?? null
// player?.trackTitle, player?.trackArtist, player?.trackArtUrl
// player.togglePlaying(); player.next(); player.previous()
```
VM: no player running at inspection time (`playerctl` not installed; not needed).

---------------------------------------------------------------------------

## 4. UPower (battery, power profiles)  `import Quickshell.Services.UPower`

**UPower** (singleton): `displayDevice: UPowerDevice (ro)` (aggregate battery, best for a bar), `devices: Model`, `onBattery: bool`.
**UPowerDevice**: `type: UPowerDeviceType`, `isLaptopBattery`, `isPresent`, `ready`, `powerSupply`, `percentage: double` (**0..100**; verify scale in practice, some versions use 0..1: check once and normalize), `state: UPowerDeviceState` (`Unknown, Charging, Discharging, Empty, FullyCharged, PendingCharge, PendingDischarge` per UPower spec; helper `UPowerDeviceState.toString(s)`), `energy`, `energyCapacity`, `changeRate` (W), `timeToEmpty`, `timeToFull` (seconds), `healthPercentage`, `healthSupported`, `iconName`, `nativePath`, `model`.
**PowerProfiles** (singleton): `profile: PowerProfile` (rw; `PowerProfile.PowerSaver|Balanced|Performance`), `hasPerformanceProfile`, `degradationReason`, `holds`.

VM: BAT0 + ADP0 exist (capacity 91, Charging); `upowerd` running; power profile daemon is `omarchy-power-profiles-daemon` (a power-profiles-daemon fork, `powerprofilesctl` present).

```qml
import Quickshell.Services.UPower
readonly property var bat: UPower.displayDevice
Text { text: bat.isPresent ? Math.round(bat.percentage) + "% " + UPowerDeviceState.toString(bat.state) : "AC" }
// PowerProfiles.profile = PowerProfile.Performance
```

---------------------------------------------------------------------------

## 5. System tray  `import Quickshell.Services.SystemTray`

**SystemTray** (singleton): `items: Model of SystemTrayItem`.
**SystemTrayItem**: `id, title, status` (`Status.Passive|Active|NeedsAttention`), `category`, `icon: string` (an image URL: use `Image { source: item.icon }`; may be `image://icon/...`), `tooltipTitle, tooltipDescription, hasMenu, onlyMenu, menu: DBusMenuHandle`; methods `activate()`, `secondaryActivate()`, `scroll(int delta, bool horizontal)`, `display(QObject parentWindow, int relativeX, int relativeY)` (opens the native menu).
For a custom menu use `QsMenuOpener { menu: item.menu }` (`import Quickshell`, see core types) and iterate `children` (`QsMenuEntry`: `text, icon, enabled, isSeparator, hasChildren, triggered()`).

```qml
Repeater { model: SystemTray.items
  delegate: MouseArea { required property SystemTrayItem modelData
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: m => m.button === Qt.LeftButton ? modelData.activate()
                : m.button === Qt.MiddleButton ? modelData.secondaryActivate()
                : modelData.hasMenu && modelData.display(QsWindow.window, mouseX, height)
    Image { anchors.fill: parent; source: modelData.icon } } }
```
Quickshell registers the StatusNotifierWatcher itself when SystemTray is used: another watcher (waybar etc.) would conflict. None running in the VM.

---------------------------------------------------------------------------

## 6. Networking  `import Quickshell.Networking` (NetworkManager backend only)

**Networking** (singleton): `devices: Model of NetworkDevice`, `backend` (`NetworkBackendType.None|NetworkManager`), `wifiEnabled: bool` (rw), `wifiHardwareEnabled` (ro), `connectivity` (`NetworkConnectivity.Unknown|None|Portal|Limited|Full`), `canCheckConnectivity`, `connectivityCheckEnabled`, method `checkConnectivity()`.
**NetworkDevice**: `type` (`DeviceType.None|Wifi|Wired`), `name`, `address`, `connected`, `state` (`ConnectionState`), `networks: Model`, `autoconnect`, `nmManaged`, method `disconnect()`.
**WifiDevice** (extends NetworkDevice): `scannerEnabled: bool` (set true to scan), `mode`. **WiredDevice**: `network`, `linkSpeed`, `hasLink`.
**Network**: `name`, `connected`, `known`, `state`, `stateChanging`, `device`, `nmSettings`; `connect()`, `disconnect()`, `forget()`, `connectWithSettings(NMSettings)`; signal `connectionFailed(ConnectionFailReason)`.
**WifiNetwork** (extends Network): `signalStrength: double` (0..1), `security: WifiSecurityType`, `connectWithPsk(string psk)`.

```qml
import Quickshell.Networking
// Wi-Fi devices only:
Repeater { model: Networking.devices
  delegate: Item { required property var modelData
    visible: modelData.type === DeviceType.Wifi
    Component.onCompleted: if (visible) modelData.scannerEnabled = true
    // modelData.networks -> WifiNetwork: name, signalStrength, connected, connectWithPsk("...") } }
```
VM has only `enp0s5` (ethernet, connected) so Wi-Fi UI cannot be exercised there; NetworkManager 1.58 is the active backend. Fallback CLI: `nmcli`.

---------------------------------------------------------------------------

## 7. Bluetooth  `import Quickshell.Bluetooth`

**Bluetooth** (singleton): `defaultAdapter: BluetoothAdapter (ro)`, `adapters`, `devices` (Models).
**BluetoothAdapter**: `name, enabled (rw), state, discoverable, discoverableTimeout, discovering (rw: start/stop scan), pairable, pairableTimeout, devices, adapterId, dbusPath`.
**BluetoothDevice**: `address, name (rw alias), deviceName, icon, state, connected (rw), paired, bonded, pairing, trusted (rw), blocked, wakeAllowed, batteryAvailable, battery (0..1), adapter, dbusPath`; methods `connect() disconnect() pair() cancelPair() forget()`.
VM: package `bluez` installed but `bluetooth.service` is **inactive** and `/sys/class/bluetooth` is empty (no controller in the VM): `Bluetooth.defaultAdapter` will be null. Guard with `?.`.

---------------------------------------------------------------------------

## 8. Wayland  `import Quickshell.Wayland`  (exports the `_`-prefixed submodules)

**ToplevelManager** (singleton): `toplevels: Model of Toplevel`, `activeToplevel: Toplevel (ro)`.
**Toplevel** (foreign-toplevel): `appId, title, parent, activated, screens`, rw `maximized, minimized, fullscreen`; methods `activate(), close(), fullscreenOn(screen), setRectangle(window, rect), unsetRectangle()`; signal `closed()`.

**ScreencopyView** (an Item): `captureSource: QObject` (`null`, a `ShellScreen`, or a `Toplevel`), `live: bool` (default false = one still), `paintCursor: bool`, `hasContent: bool (ro)`, `sourceSize: size (ro)`, `constraintSize: size` (non-zero caps implicit size, keeps aspect), method `captureFrame()` (no-op when `live`), signal `stopped()`.
- Capture a single window: `ScreencopyView { captureSource: someToplevel; live: true }`. Toplevel capture needs the `hyprland-toplevel-export-v1` protocol (Hyprland supports it; the portal `xdg-desktop-portal-hyprland` is running, a separate thing). Screen capture needs `wlr-screencopy` or `ext-image-copy-capture`.
- Get the Wayland Toplevel from a Hyprland window: `HyprlandToplevel.wayland` (see section 9). Match by `HyprlandToplevel.address`.
- Check `hasContent` before showing; `stopped` means the stream ended and may not restart. Use `live:false` + `captureFrame()` for cheap thumbnails (workspace overview).
```qml
ScreencopyView { width: 320; height: 200
  captureSource: ToplevelManager.activeToplevel; live: true
  visible: hasContent }
```

**WlrLayershell** (attached to windows; `PanelWindow` from core uses it automatically; set via attached props) : `layer` (`WlrLayer.Background|Bottom|Top|Overlay`), `namespace: string`, `keyboardFocus` (`WlrKeyboardFocus.None|Exclusive|OnDemand`), `exclusiveZone: int`, `exclusionMode`, `anchors`, `margins`, `aboveWindows`, `focusable`, `cursorShape`. Typical: `PanelWindow { WlrLayershell.layer: WlrLayer.Overlay; WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive; WlrLayershell.namespace: "vibe-launcher"; exclusionMode: ExclusionMode.Ignore }`. (Namespaces matter for Hyprland `layer_rule`s such as blur.)
**IdleInhibitor**: `enabled: bool`, `window: QObject` (the window whose surface inhibits idle; must be visible). `IdleInhibitor { window: panel; enabled: true }`.
**IdleMonitor**: `enabled`, `timeout: double` (seconds), `respectInhibitors`, `isIdle (ro)`. Needs `ext-idle-notify` (Hyprland has it).
**ShortcutInhibitor**: `enabled, window, active (ro)`; signal `cancelled()` (grabs the compositor's shortcuts while a window is focused).
**BackgroundEffect**: `blurRegion` (attached, ext-background-effect blur).
**WlSessionLock** (+ **WlSessionLockSurface**): `locked: bool` (set true to lock), `secure: bool (ro)` (true when compositor confirmed all screens are covered), `surface: Component` (instantiated per screen), `unlock()`. Surface has `contentItem, screen, color, width, height, visible`. Pair with `Quickshell.Services.Pam` `PamContext` (`config`, `user`, `active`, `start()`, `respond(str)`, `abort()`, signals `completed(PamResult)`, `error(PamError)`, `pamMessage()`; `responseRequired`, `message`). Pattern in `/usr/share/omarchy/shell/plugins/lock/Service.qml`. Per CLAUDE.md keep this OUT of the live-edit loop.

---------------------------------------------------------------------------

## 9. Hyprland  `import Quickshell.Hyprland`

**Hyprland** (singleton):
- `usingLua: bool (ro)` (true on 0.55+ Lua configs; Quickshell then sends Lua dispatch strings)
- `focusedMonitor`, `focusedWorkspace`, `activeToplevel` (ro)
- `monitors`, `workspaces`, `toplevels` (Models)
- `dispatch(string request)`: e.g. `Hyprland.dispatch("hl.dsp.focus({ workspace = 2 })")`
- `monitorFor(ShellScreen) -> HyprlandMonitor`
- `refreshMonitors()`, `refreshWorkspaces()`, `refreshToplevels()` (data is event-driven; refresh when you read `lastIpcObject`)
- signal `rawEvent(HyprlandEvent event)`; event has `name`, `data`, `parse(int argumentCount) -> string[]` (splits the comma payload). Use: `Connections { target: Hyprland; function onRawEvent(e) { if (e.name === "activewindowv2") ... } }`
- `requestSocketPath`, `eventSocketPath`
**HyprlandMonitor**: `id, name, description, x, y, width, height, scale, activeWorkspace, focused, lastIpcObject`.
**HyprlandWorkspace**: `id, name, address, active, focused, urgent, hasFullscreen, monitor, toplevels (Model), lastIpcObject`; `activate()`.
**HyprlandToplevel**: `address, title, activated, urgent, workspace, monitor, wayland (-> Wayland Toplevel, usable as ScreencopyView.captureSource), handle, lastIpcObject` (class, pid, floating, at/size, etc. in the map).
**GlobalShortcut**: `appid: string`, `name: string`, `description`, `pressed: bool (ro)`; signals `pressed()`, `released()`. Hyprland side must bind it with the global dispatcher, ID is `appid:name`. In 0.57 Lua that should be `hl.bind("SUPER + X", hl.dsp.global("vibeos:wheel"))` (name `hl.dsp.global` is listed? check `research/hyprland-0.57.2-lua-api.md` and `dev/hypr verify`; not confirmed here). Release events enable hold-to-show UIs without a submap.
**HyprlandFocusGrab**: `windows: list<window>`, `active: bool`, signal `cleared()` (click-away dismissal for popups).
**HyprlandWindow** (attached on windows): `opacity`, `visibleMask`.

```qml
import Quickshell.Hyprland
Repeater { model: Hyprland.workspaces
  delegate: Text { required property HyprlandWorkspace modelData
    text: modelData.name; color: modelData.focused ? "white" : "gray"
    MouseArea { anchors.fill: parent; onClicked: modelData.activate() } } }
GlobalShortcut { appid: "vibeos"; name: "wheel"; onPressed: wheel.open(); onReleased: wheel.close() }
```

Also available: `Quickshell.WindowManager` (compositor-agnostic: `WindowManager.windowsets` with `activate()`, `active`, `name`, `urgent`, `screenProjection(screen)`), useful for keeping the shell compositor-agnostic (works if the compositor supports the workspace protocol; unverified on Hyprland 0.57.2). `Quickshell.I3` for Sway.

---------------------------------------------------------------------------

## 10. IO  `import Quickshell.Io`

**Process**: `command: list<string>` (the type table prints QString; it is a list: `["sh","-c","..."]`), `running: bool` (set true to start; set false to SIGTERM), `workingDirectory`, `environment: map`, `clearEnvironment`, `stdinEnabled`, `stdout: DataStreamParser`, `stderr: DataStreamParser`, `processId (ro)`; signals `started()`, `exited(int exitCode, ExitStatus)`; methods `exec(command | ProcessContext)`, `signal(int)`, `write(string)` (needs `stdinEnabled`), `startDetached()` (fire-and-forget, survives Quickshell).
- Parsers: **StdioCollector** (`text`, `data`, `waitForEnd`, signal `streamFinished()`; one-shot output), **SplitParser** (`splitMarker`, signal `read(string)`; line streaming, default "\n").
```qml
Process { id: p; command: ["sh","-c","nmcli -t g"]; running: true
  stdout: StdioCollector { onStreamFinished: console.log(text) } }
Process { command: ["journalctl","-f"]; running: true
  stdout: SplitParser { onRead: line => console.log(line) } }
```
**FileView**: `path`, `text()`/`data()` (functions! call as `view.text()`, reactive when `loaded`/`textChanged`), `preload`, `blockLoading`, `blockAllReads`, `watchChanges`, `atomicWrites`, `blockWrites`, `printErrors`, `adapter` (`JsonAdapter` for typed JSON binding with `JsonObject` children, `writeAdapter()`), `loaded` (signal and ro property, `loaded()`), methods `reload()`, `setText(str)`, `setData(bytes)`, `waitForJob()`, signals `loaded, loadFailed(error), saved, saveFailed(error), adapterUpdated`. Use `watchChanges: true; onFileChanged: reload()` for live files (e.g. `/sys/class/power_supply/BAT0/capacity`; note sysfs does not emit inotify, poll those with a Timer + `reload()`).
**Socket**: `path`, `connected: bool` (set true to connect), `write(string)`, `flush()`, `parser` (a DataStreamParser such as SplitParser; signal `error`). **SocketServer**: `active`, `path`, `handler: Component` (a Socket per connection). This is how the bus daemon in `bus/` can be reached.
**IpcHandler**: `target: string`, `enabled`; define typed `function name(arg: string): string {}` in it (see CLAUDE.md IPC rules).

## 11. Widgets  `import Quickshell.Widgets`
- **IconImage**: `source` (string; use `Quickshell.iconPath("firefox", true)` for theme icons), `implicitSize`, `asynchronous`, `mipmap`, `status`, `backer: Image`.
- **ClippingRectangle**: Rectangle-like that clips children to rounded corners: `color`, `radius`, `topLeftRadius`..., `border { color; width; pixelAligned }`, `contentInsideBorder`, `antialiasing`, default children clipped.
- **WrapperRectangle**: Rectangle sized to its single `child` plus `margin`, `topMargin..`, `extraMargin`, `resizeChild`, `contentInsideBorder`. Also `WrapperItem`, `WrapperMouseArea`, `ClippingWrapperRectangle`.
```qml
WrapperRectangle { color: "#222"; radius: 8; margin: 8; Text { text: "hi" } }
ClippingRectangle { radius: 12; width: 64; height: 64; IconImage { anchors.fill: parent; source: Quickshell.iconPath("firefox") } }
```

## 12. Polkit / Greetd / Pam
- **PolkitAgent** (`import Quickshell.Services.Polkit`): `path` (object path, optional), `isRegistered`, `isActive`, `flow: AuthFlow`, signal `authenticationRequestStarted()`. **AuthFlow**: `message, iconName, actionId, cookie, identities, selectedIdentity, isResponseRequired, inputPrompt, responseVisible, supplementaryMessage, supplementaryIsError, isCompleted, isSuccessful, isCancelled, failed`; methods `submit(string)`, `cancelAuthenticationRequest()`; signals `authenticationSucceeded/Failed/RequestCancelled`. Only one polkit agent per session can register: Omarchy's shell includes one (`plugins/polkit`).
- **Greetd** (singleton, `import Quickshell.Services.Greetd`): login-greeter use only (`available, state, user, createSession(user), respond(str), cancelSession(), launch(cmd[, env[, quit]])`; signals `authMessage, authFailure, readyToLaunch, launched, error`). Not relevant to a logged-in desktop.
- **PamContext**: see lock above.

---------------------------------------------------------------------------

# VM FACTS (observed read-only, 2026-12-20, `ssh ahriman@10.211.55.9`)

## Conflicts and what is (not) running
- **Nothing currently owns `org.freedesktop.Notifications`** (`GetNameOwner` -> NameHasNoOwner). No mako, swaync, dunst, waybar, hypridle, hyprlock, swayosd, walker/elephant (packages not even installed).
- **But Omarchy 4.6.1 ships its own Quickshell shell** at `/usr/share/omarchy/shell` (plugins: bar, notifications, lock, polkit, osd, menu, dock, panels, ...). It is started by `hl.exec_cmd("omarchy-launch-shell")` in `/usr/share/omarchy/default/hypr/autostart.lua` (also `apps.lua` mentions `omarchy-shell`). It was NOT running when inspected (only our `qs -p /home/ahriman/vibeOS/shell`, pid 16723), because the session was started with our config. **At next login (if the user Hyprland config sources Omarchy's defaults) Omarchy's shell will start and register `org.freedesktop.Notifications`, the SNI watcher, the polkit agent, and the session-lock handler, colliding with a vibeOS NotificationServer/SystemTray/PolkitAgent/WlSessionLock.** vibeOS's `compositor/hyprland.lua` must not source Omarchy's `default/hypr/autostart.lua`, or must drop that line; then own all of them in vibeOS. To test now no stop is needed. If Omarchy's shell is later running: `omarchy-shell`/IPC `qs -c <its instance>`, `pkill -f omarchy-launch-shell` (not done here).
- Omarchy helper scripts call into that shell and will not work without it: `omarchy-notification-send/dismiss`, `omarchy-system-lock` (-> `omarchy-shell lock lock`), `omarchy-toggle-notification-silencing`, `omarchy-restart-shell`, `omarchy-menu`. Use plain tools instead (below).
- Running: Hyprland 0.57.2, xdg-desktop-portal-hyprland + portal + portal-gtk, pipewire, wireplumber, pipewire-pulse, NetworkManager, upowerd, polkitd, gnome-keyring, fcitx5, omarchy daemons (`omarchy-system-sleep-monitor` holds a sleep inhibitor "Lock screen before suspend" and runs `omarchy-system-sleep-lock`, which expects Omarchy's shell lock; `omarchy-sleep-lock.service`), owed (wallpaper), superwhisper, chrome (prewarmed).
- Not running: `bluetooth.service` (inactive, no BT controller), iwd, systemd-networkd, no polkit auth agent visible, no mpris players.

## Hardware / stack
- Network: NetworkManager only (active). One device `enp0s5` ethernet. `nmcli` present. No iwd.
- Backlight: `/sys/class/backlight` is empty (no brightness in the VM). `brightnessctl` installed (use for real hardware).
- Battery: `/sys/class/power_supply/BAT0` (capacity 91, Charging) and `ADP0` exist (emulated), so UPower battery UI is testable.
- Power profiles: `omarchy-power-profiles-daemon`; `powerprofilesctl`, omarchy-powerprofiles-* scripts.
- Audio: PipeWire 1.6.12, sink 55 vol 0.40 default, source 56. `wpctl` present.
- Bluetooth: bluez 5.88 + `bluetoothctl` present but service inactive.

## Lock screen / power commands
- No `hyprlock`, no `hypridle`. Omarchy locks via its Quickshell shell: `omarchy-system-lock` = `omarchy-shell lock lock` (+ `hyprctl switchxkblayout all 0`, locks 1Password, kills screensaver). PAM service file `/etc/pam.d/omarchy-lock-password` (created by `omarchy-apply-lock`, uses `pam_unix`, `pam_faillock`) is already available for a vibeOS `PamContext { config: "omarchy-lock-password" }`; check it exists on the VM before relying on it (the Omarchy lock Service checks `/etc/pam.d/omarchy-lock-password`).
- Session-lock state from the compositor: `omarchy-hyprland-session-locked` (exit 0 locked, 1 unlocked, 2 unknown; parses `hyprctl -j monitors` `solitaryBlockedBy` contains "LOCK").
- Power menu commands (`/usr/share/omarchy/bin/omarchy-system`, which also shows an OSD/notification): logout `uwsm stop`; reboot `systemctl reboot --no-wall`; firmware `systemctl reboot --firmware-setup --no-wall`; shutdown `systemctl poweroff --no-wall`. Suspend: `systemctl suspend` (the sleep inhibitor above delays it up to ~12 s waiting for Omarchy's lock; with the Omarchy shell absent that wait may time out, so decide whether to keep `omarchy-system-sleep-monitor`).
- Idle toggle state file `~/.local/state/omarchy/indicators/stay-awake`.

## Input simulation in Wayland
- Present: **`wtype`** (0.4-2). Also `brightnessctl`. Absent: ydotool, wlrctl, dotool, playerctl.
- Hyprland 0.57 Lua stubs (`/usr/share/hypr/stubs/hl.meta.lua`): `hl.get_cursor_pos()` -> `HL.Vec2|nil`, `hl.get_monitor_at_cursor()`, and a dispatcher namespace **`hl.dsp.cursor`** with `move(...)` and `move_to_corner(...)` (stub arguments are untyped `...`). Argument shape NOT verified (running it would move the real cursor; not done). Likely `hyprctl dispatch 'hl.dsp.cursor.move({ x = 100, y = 100 })'` (or `{ x=, y=, relative=? }`); probe with `dev/hypr probe` in the Docker Hyprland box first. Other options: `hl.dsp.window.move/resize`, `hl.dsp.focus`, `hl.dsp.event`, `hl.dsp.exec_cmd`. Hyprland also has the wp_pointer_warp protocol symbols (clients can warp), and config keys `cursor.warp_on_change_workspace`, `cursor.no_warps`, `cursor.inactive_timeout`.
- No generic click injection without ydotool/uinput; `wtype` covers key/text only. `prlctl send-key-event` (from the Mac) covers real key events.

## Practical notes
- Quickshell here runs with reloads enabled in our own instance. Omarchy disables its own reloading and crash handler (comments in `omarchy-launch-shell`): keep in mind if mimicking.
- Omarchy launch also scrubs `MALLOC_CONF` for children and sets jemalloc env for qs (not needed for dev).
- Type table caveat: `Process.command` is listed as QString in qmltypes but is a `list<string>` property in QML.
- Things in this document from memory/docs rather than qmltypes (verify when used): `UPowerDeviceState` member names and `percentage` scale, MprisPlayer `positionChanged()` polling pattern, `hl.dsp.global` bind syntax for `GlobalShortcut`, `QsMenuOpener` details, `Quickshell.iconPath`, WindowManager on Hyprland.
