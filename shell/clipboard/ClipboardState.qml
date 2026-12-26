pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs

// Clipboard history (text): every new clip, newest first, Theme.clipMax kept.
// In memory only (kept across reloads, not written to disk: clips can be
// passwords). pick() puts one back on the clipboard and pastes it into the
// window that had focus.
Singleton {
  id: root
  property alias open: persist.open
  readonly property var items: { try { return JSON.parse(persist.json); } catch (e) { return []; } }
  PersistentProperties {
    id: persist
    reloadableId: "clipboard"
    property bool open: false
    property string json: "[]"
  }

  function add(text) {
    if (!text.trim()) return;
    persist.json = JSON.stringify([text, ...items.filter(t => t !== text)].slice(0, Theme.clipMax));
  }
  function clear(): void { persist.json = "[]"; }
  function pick(text) {
    open = false;
    const target = ToplevelManager.activeToplevel;
    // Terminals paste with Ctrl+Shift+V; everything else with Ctrl+V.
    const term = target && /foot|kitty|alacritty|ghostty|wezterm|terminal/i.test(target.appId);
    // Marked first (no `copy` bodge starts on it), by a shell script: Python's start-up would slow the paste.
    Quickshell.execDetached(["sh", "-c", `sh "$2" "$1"; printf %s "$1" | wl-copy && sleep 0.15 && wtype -M ctrl ${term ? "-M shift " : ""}-k v -m ctrl${term ? " -m shift" : ""}`, "_", text, Quickshell.shellDir + "/../plumb/mark-copy.sh"]);
  }

  // Each change arrives as one line, its own newlines sent as \x1f.
  Process {
    running: true
    command: ["wl-paste", "--type", "text", "--watch", "sh", "-c", "tr '\\n' '\\037'; echo"]
    stdout: SplitParser { onRead: line => root.add(line.replace(/\x1f/g, "\n")) }
  }

  IpcHandler {
    target: "clipboard"
    function toggle(): void { root.open = !root.open; }
    function clear(): void { root.clear(); }
    function count(): int { return root.items.length; }
    function list(): string { return JSON.stringify(root.items.slice(0, 5)); }
  }
}
