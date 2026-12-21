import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes
import "rings.js" as Rings

// The wheel HUD. It takes the keyboard while open: an item's key runs it,
// releasing the held modifier (or Escape) closes. See WheelState for the flow.
LazyLoader {
  active: WheelState.state !== "hidden"

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    // Let go for a moment while WheelState moves window focus: under a layer
    // holding the keyboard, Hyprland 0.57 moves focus once and then sticks.
    WlrLayershell.keyboardFocus: WheelState.yielding ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "vibeos-wheel"
    color: "transparent"

    readonly property bool quiet: WheelState.state === "quiet"
    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real rOuter: Math.min(cx, cy) * WheelTheme.size
    readonly property var rings: Rings.rings(WheelState.items)
    readonly property var bands: rings.length === 1
      ? [[rOuter * WheelTheme.ring1, rOuter]]
      : [[rOuter * WheelTheme.ring2Inner, rOuter * WheelTheme.ring2Split],
         [rOuter * WheelTheme.ring2Split + WheelTheme.ringGap, rOuter]]

    // Karabiner key_code names for what Qt reports.
    function codeOf(e) {
      if (e.key >= Qt.Key_A && e.key <= Qt.Key_Z) return String.fromCharCode(e.key).toLowerCase();
      if (e.key >= Qt.Key_0 && e.key <= Qt.Key_9) return String.fromCharCode(e.key);
      return ({ [Qt.Key_Space]: "spacebar", [Qt.Key_Return]: "return_or_enter", [Qt.Key_Slash]: "slash",
                [Qt.Key_Minus]: "hyphen", [Qt.Key_Equal]: "equal_sign", [Qt.Key_Semicolon]: "semicolon",
                [Qt.Key_Comma]: "comma", [Qt.Key_Period]: "period", [Qt.Key_BracketLeft]: "open_bracket",
                [Qt.Key_BracketRight]: "close_bracket", [Qt.Key_Apostrophe]: "quote", [Qt.Key_Backslash]: "backslash",
                [Qt.Key_QuoteLeft]: "grave_accent_and_tilde", [Qt.Key_Tab]: "tab" })[e.key] || "";
    }
    readonly property var modifierKeys: [Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Meta, Qt.Key_Alt,
                                         Qt.Key_Control, Qt.Key_Shift, Qt.Key_Hyper_L, Qt.Key_Hyper_R]

    // Modifier keys seen going down while the wheel has focus. Event modifier
    // flags alone miss a held key on some input paths (virtual keyboards).
    property var heldMods: []

    Item {
      anchors.fill: parent
      focus: true
      Keys.onPressed: e => {
        if (win.modifierKeys.includes(e.key)) {
          if (!win.heldMods.includes(e.key)) win.heldMods = [...win.heldMods, e.key];
        } else if (e.key === Qt.Key_Escape) {
          WheelState.close();
        } else {
          const held = win.heldMods.length > 0 || (e.modifiers & ~Qt.KeypadModifier) !== 0;
          WheelState.press(win.codeOf(e), held);
        }
        e.accepted = true;
      }
      Keys.onReleased: e => {
        if (e.isAutoRepeat) return;
        if (!win.modifierKeys.includes(e.key)) { WheelState.keyUp(win.codeOf(e)); return; }
        win.heldMods = win.heldMods.filter(k => k !== e.key);
        WheelState.release();
      }
    }

    // Everything visible scales about the wheel centre: appear, step back to quiet.
    Item {
      id: stage
      anchors.fill: parent
      transformOrigin: Item.Center
      visible: WheelState.state !== "pending"
      opacity: 0
      scale: win.quiet ? WheelTheme.quietScale : 1
      Behavior on scale { NumberAnimation { duration: WheelTheme.quietMs; easing.type: Easing.OutCubic } }
      states: State { when: stage.visible; PropertyChanges { stage.opacity: 1 } }
      transitions: Transition { NumberAnimation { property: "opacity"; duration: WheelTheme.appearMs } }

      // Vignette: radial darkening centred on the wheel, gone by vignetteEnd × R.
      Shape {
        id: vignette
        anchors.fill: parent
        opacity: win.quiet ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: WheelTheme.quietFadeMs } }
        readonly property real vr: win.rOuter * WheelTheme.vignetteEnd
        ShapePath {
          strokeColor: "transparent"
          fillGradient: RadialGradient {
            centerX: win.cx; centerY: win.cy; centerRadius: vignette.vr
            focalX: win.cx; focalY: win.cy
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, WheelTheme.vignetteCenter) }
            GradientStop { position: 1 / WheelTheme.vignetteEnd; color: Qt.rgba(0, 0, 0, WheelTheme.vignetteAtR) }
            GradientStop { position: 1; color: "transparent" }
          }
          PathAngleArc { centerX: win.cx; centerY: win.cy; radiusX: vignette.vr; radiusY: vignette.vr
                         startAngle: 0; sweepAngle: 360 }
        }
      }

      Repeater {
        model: win.rings.length
        Item {
          id: ring
          required property int index
          readonly property var ringItems: win.rings[index]
          anchors.fill: parent
          Repeater {
            model: ring.ringItems
            Wedge {
              required property var modelData
              required property int index
              item: modelData
              cx: win.cx; cy: win.cy
              r0: win.bands[ring.index][0]; r1: win.bands[ring.index][1]
              span: 360 / ring.ringItems.length
              a: index * span
              lit: WheelState.litCode === modelData.code
              quiet: win.quiet
            }
          }
        }
      }

      // Hub: layer title over the mode.
      Rectangle {
        opacity: win.quiet ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: WheelTheme.quietFadeMs } }
        readonly property real r: win.rOuter * WheelTheme.hub
        x: win.cx - r; y: win.cy - r; width: 2 * r; height: 2 * r; radius: r
        color: Qt.rgba(WheelTheme.ink.r, WheelTheme.ink.g, WheelTheme.ink.b, WheelTheme.fillAlpha)
        Column {
          anchors.centerIn: parent
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: WheelState.menu.title; color: Qt.rgba(1, 1, 1, 0.9)
            font { family: WheelTheme.font; pixelSize: WheelTheme.hubTitlePt; bold: true }
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: WheelState.mode.charAt(0).toUpperCase() + WheelState.mode.slice(1)
            color: WheelTheme.accent
            font { family: WheelTheme.font; pixelSize: WheelTheme.hubModePt }
          }
        }
      }
    }
  }
}
