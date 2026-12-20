pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick

// The media player to show and control: one that's playing, else the first.
Singleton {
  id: root
  readonly property var players: Mpris.players.values
  readonly property var player: players.find(p => p.isPlaying) || players[0] || null

  IpcHandler {
    target: "media"
    function toggle(): void { if (root.player && root.player.canTogglePlaying) root.player.togglePlaying(); }
    function next(): void { if (root.player && root.player.canGoNext) root.player.next(); }
    function previous(): void { if (root.player && root.player.canGoPrevious) root.player.previous(); }
    function state(): string {
      const p = root.player;
      return JSON.stringify(p ? { identity: p.identity, title: p.trackTitle, artist: p.trackArtist, playing: p.isPlaying } : null);
    }
  }
}
