import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import QtQuick
import qs
import qs.notify
import qs.vibe

// The Control Center: network and Bluetooth, Do Not Disturb, the vibe agent,
// volume, what's playing, battery and power mode. Opens from the menu bar's
// sliders icon (or Super+C) under the bar on the right; click outside or
// Escape closes it. Tiles for hardware that isn't there show as unavailable.
LazyLoader {
  active: ControlState.open

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.namespace: "vibeos-control"
    color: "transparent"

    MouseArea { anchors.fill: parent; onClicked: ControlState.open = false }

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) || null
    readonly property var wired: Networking.devices.values.find(d => d.type === DeviceType.Wired && d.connected) || null
    readonly property var wifiNet: wifi ? wifi.networks.values.find(n => n.connected) || null : null
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btConnected: bt ? bt.devices.values.filter(d => d.connected) : []
    readonly property var battery: UPower.displayDevice

    Rectangle {
      id: panel
      anchors { top: parent.top; right: parent.right; margins: Theme.panelInset }
      width: Theme.controlWidth
      height: col.implicitHeight + 24
      radius: 20
      color: Qt.alpha(Theme.base, Theme.panelAlpha)
      border { color: Qt.alpha(Theme.text, 0.12); width: 1 }
      focus: true
      Keys.onEscapePressed: ControlState.open = false
      MouseArea { anchors.fill: parent }
      transform: Translate { id: drop; y: -12 }
      opacity: 0
      Component.onCompleted: appear.start()
      ParallelAnimation {
        id: appear
        NumberAnimation { target: drop; property: "y"; to: 0; duration: 200; easing.type: Easing.OutCubic }
        NumberAnimation { target: panel; property: "opacity"; to: 1; duration: 160 }
      }

      Column {
        id: col
        x: 12; y: 12; width: parent.width - 24
        spacing: 10

        // Connectivity on the left, two toggles on the right.
        Row {
          width: parent.width
          spacing: 10
          readonly property real half: (width - spacing) / 2
          Rectangle {
            width: parent.half; height: 114; radius: 16
            color: Qt.alpha(Theme.text, 0.07)
            Column {
              anchors { fill: parent; margins: 4 }
              spacing: 2
              Tile {
                width: parent.width; color: "transparent"
                glyph: win.wifi ? "" : ""
                title: win.wifi ? "Wi-Fi" : "Network"
                status: win.wifi ? (!Networking.wifiEnabled ? "Off" : win.wifiNet ? win.wifiNet.name : "Not connected")
                                 : win.wired ? "Wired" : "Not connected"
                on: win.wifi ? Networking.wifiEnabled : !!win.wired
                available: !!win.wifi || !!win.wired
                onToggled: if (win.wifi) Networking.wifiEnabled = !Networking.wifiEnabled
              }
              Tile {
                width: parent.width; color: "transparent"
                glyph: ""; brand: true
                title: "Bluetooth"
                status: !win.bt ? "No adapter" : !win.bt.enabled ? "Off"
                        : win.btConnected.length ? win.btConnected.map(d => d.name).join(", ") : "On"
                on: !!win.bt && win.bt.enabled
                available: !!win.bt
                onToggled: win.bt.enabled = !win.bt.enabled
              }
            }
          }
          Column {
            width: parent.half
            spacing: 10
            Tile {
              width: parent.width
              glyph: ""
              title: "Focus"
              status: Notifications.dnd ? "Do Not Disturb" : "Off"
              on: Notifications.dnd
              onToggled: Notifications.dnd = !Notifications.dnd
            }
            Tile {
              width: parent.width
              glyph: "✦"
              title: "Ask vibe"
              status: AgentState.running ? AgentState.status : "Edit desktop"
              on: AgentState.running
              onToggled: { ControlState.open = false; AgentState.open = true; }
            }
          }
        }

        // Sound.
        Rectangle {
          width: parent.width; height: sound.implicitHeight + 24; radius: 16
          color: Qt.alpha(Theme.text, 0.07)
          Column {
            id: sound
            x: 12; y: 12; width: parent.width - 24
            spacing: 8
            Text {
              text: "Sound"
              color: Theme.text
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.DemiBold }
            }
            Slider {
              width: parent.width
              value: Audio.muted ? 0 : Audio.volume
              glyph: Audio.glyph
              opacity: Audio.ready ? 1 : 0.4
              onMoved: v => Audio.setVolume(v)
              onGlyphClicked: Audio.toggleMute()
            }
          }
        }

        // Now playing.
        Rectangle {
          visible: !!Media.player
          width: parent.width; height: 76; radius: 16
          color: Qt.alpha(Theme.text, 0.07)
          readonly property var p: Media.player
          ClippingRectangle {
            id: art
            x: 12; anchors.verticalCenter: parent.verticalCenter
            width: 52; height: 52; radius: 10
            color: Qt.alpha(Theme.text, 0.12)
            Image { anchors.fill: parent; source: parent.parent.p ? parent.parent.p.trackArtUrl : ""; fillMode: Image.PreserveAspectCrop }
            Glyph { anchors.centerIn: parent; visible: !(parent.parent.p && parent.parent.p.trackArtUrl); glyph: ""; color: Theme.subtext }
          }
          Column {
            anchors { left: art.right; leftMargin: 10; right: controls.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            Text {
              width: parent.width; elide: Text.ElideRight
              text: parent.parent.p ? parent.parent.p.trackTitle || parent.parent.p.identity : ""
              color: Theme.text
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.DemiBold }
            }
            Text {
              width: parent.width; elide: Text.ElideRight
              text: parent.parent.p ? parent.parent.p.trackArtist || parent.parent.p.identity : ""
              color: Theme.subtext
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
            }
          }
          Row {
            id: controls
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 2
            Repeater {
              model: [["", "previous"], [Media.player && Media.player.isPlaying ? "" : "", "togglePlaying"], ["", "next"]]
              Rectangle {
                required property var modelData
                width: 30; height: 30; radius: 15
                color: mh.hovered ? Qt.alpha(Theme.text, 0.14) : "transparent"
                Glyph { anchors.centerIn: parent; glyph: modelData[0]; size: 13 }
                HoverHandler { id: mh }
                TapHandler { onTapped: if (Media.player) Media.player[modelData[1]]() }
              }
            }
          }
        }

        // Battery and power mode.
        Rectangle {
          visible: !!win.battery && win.battery.isPresent
          width: parent.width; height: 84; radius: 16
          color: Qt.alpha(Theme.text, 0.07)
          Text {
            x: 12; y: 12
            text: win.battery ? `Battery  ${Math.round(win.battery.percentage <= 1 ? win.battery.percentage * 100 : win.battery.percentage)}%` : ""
            color: Theme.text
            font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.DemiBold }
          }
          Text {
            anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 }
            text: win.battery ? UPowerDeviceState.toString(win.battery.state) : ""
            color: Theme.subtext
            font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
          }
          Row {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 }
            spacing: 6
            Repeater {
              model: [["", "Saver", PowerProfile.PowerSaver], ["", "Balanced", PowerProfile.Balanced], ["", "Performance", PowerProfile.Performance]]
              Rectangle {
                required property var modelData
                readonly property bool sel: PowerProfiles.profile === modelData[2]
                readonly property int count: PowerProfiles.hasPerformanceProfile ? 3 : 2
                width: (parent.width - 6 * (count - 1)) / count; height: 30; radius: 10
                visible: modelData[2] !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile
                color: sel ? Qt.alpha(Theme.text, 0.22) : ph.hovered ? Qt.alpha(Theme.text, 0.14) : Qt.alpha(Theme.text, 0.07)
                border { color: sel ? Qt.alpha(Theme.text, 0.25) : "transparent"; width: 1 }
                Row {
                  anchors.centerIn: parent
                  spacing: 5
                  Glyph { glyph: modelData[0]; size: 11; color: Theme.text; anchors.verticalCenter: parent.verticalCenter }
                  Text {
                    text: modelData[1]
                    color: Theme.text
                    font { family: Theme.uiFont; pixelSize: Theme.fontSize - 3; weight: Font.Medium }
                  }
                }
                HoverHandler { id: ph }
                TapHandler { onTapped: PowerProfiles.profile = modelData[2] }
              }
            }
          }
        }
      }
    }
  }
}
