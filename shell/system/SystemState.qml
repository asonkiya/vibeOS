pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The ✦ menu, power actions behind a confirmation, About and the shortcut
// sheet. Power commands are the session's own (uwsm, systemd).
Singleton {
  id: root
  property bool menuOpen: false
  property bool aboutOpen: false
  property bool shortcutsOpen: false
  property bool settingsOpen: false
  property string confirming: ""        // "restart" | "shutdown" | "logout" while asking

  readonly property var actions: ({
    sleep:    { title: "Sleep",     cmd: ["systemctl", "suspend"] },
    restart:  { title: "Restart",   cmd: ["systemctl", "reboot", "--no-wall"],
                ask: "Are you sure you want to restart your computer now?" },
    shutdown: { title: "Shut Down", cmd: ["systemctl", "poweroff", "--no-wall"],
                ask: "Are you sure you want to shut down your computer now?" },
    logout:   { title: "Log Out",   cmd: ["uwsm", "stop"],
                ask: "Are you sure you want to quit all applications and log out now?" },
  })

  function request(name: string): void {
    menuOpen = false;
    if (actions[name].ask) confirming = name; else run(name);
  }
  function run(name: string): void { confirming = ""; Quickshell.execDetached(actions[name].cmd); }

  IpcHandler {
    target: "system"
    function menu(): void { root.menuOpen = !root.menuOpen; }
    function about(): void { root.aboutOpen = !root.aboutOpen; }
    function shortcuts(): void { root.shortcutsOpen = !root.shortcutsOpen; }
    function settings(): void { root.settingsOpen = !root.settingsOpen; }
    // Shows the confirmation only; nothing runs without a click on it.
    function ask(name: string): void { if (root.actions[name] && root.actions[name].ask) root.confirming = name; }
    function cancel(): void { root.confirming = ""; root.menuOpen = false; root.aboutOpen = false; root.shortcutsOpen = false; root.settingsOpen = false; }
    function state(): string {
      return JSON.stringify({ menu: root.menuOpen, about: root.aboutOpen, shortcuts: root.shortcutsOpen, confirming: root.confirming });
    }
  }
}
