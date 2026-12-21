pragma Singleton
import Quickshell
import QtQuick

// The desktop entry for a window's app id. Quickshell's heuristic lookup, then
// the id's last dotted part (md.obsidian.Obsidian -> obsidian), which catches
// apps whose window class isn't their desktop file's name.
Singleton {
  function entry(appId: string): var {
    if (!appId) return null;
    return DesktopEntries.heuristicLookup(appId)
        || DesktopEntries.byId(appId.split(".").pop().toLowerCase());
  }
}
