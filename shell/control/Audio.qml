pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick

// The default output's volume and mute, from PipeWire. `changed` fires on
// any change (keys, apps, the slider) so the OSD can show it.
Singleton {
  id: root
  readonly property PwNode sink: Pipewire.defaultAudioSink
  readonly property bool ready: !!(sink && sink.audio)
  readonly property real volume: ready ? sink.audio.volume : 0
  readonly property bool muted: ready ? sink.audio.muted : false
  signal changed()
  onVolumeChanged: if (ready) changed()
  onMutedChanged: if (ready) changed()

  function setVolume(v: real): void { if (ready) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(1, v)); } }
  function toggleMute(): void { if (ready) sink.audio.muted = !sink.audio.muted; }
  // A Font Awesome glyph for the current level.
  readonly property string glyph: muted || volume === 0 ? "" : volume < 0.34 ? "" : volume < 0.67 ? "" : ""

  PwObjectTracker { objects: [root.sink] }

  IpcHandler {
    target: "audio"
    function state(): string { return JSON.stringify({ ready: root.ready, volume: root.volume, muted: root.muted }); }
    function set(v: real): void { root.setVolume(v); }
  }
}
