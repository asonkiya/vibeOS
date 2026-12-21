pragma Singleton
import Quickshell
import QtQuick
import qs

// Every number the wheel is drawn from, after karabiner-config's hud/Theme.swift.
// Geometry is a fraction of R, the outer radius; times are milliseconds.
Singleton {
  // Geometry
  readonly property real size: 0.70          // R as a fraction of min(half-width, half-height)
  readonly property real hub: 0.20           // hub radius / R
  readonly property real ring1: 0.36         // single ring: inner edge / R
  readonly property real ring2Inner: 0.28    // two rings: inner ring spans ring2Inner..ring2Split
  readonly property real ring2Split: 0.64
  readonly property real ringGap: 8          // px between the two rings
  readonly property real wedgeGap: 4         // px between neighbouring wedges

  // Colour
  readonly property color ink: Qt.rgba(0.11, 0.11, 0.13, 1)
  readonly property real fillAlpha: 0.84
  readonly property color accent: Theme.accent      // the palette's oak
  readonly property real vignetteCenter: 0.40
  readonly property real vignetteAtR: 0.28
  readonly property real vignetteEnd: 2.1

  // Type
  readonly property string font: Theme.uiFont
  readonly property int keyPt: 24
  readonly property int keyPtWithIcon: 22
  readonly property real keyAlpha: 0.90
  readonly property int labelPt: 13
  readonly property real labelAlpha: 0.62
  readonly property int labelMaxChars: 30
  readonly property int hubTitlePt: 20
  readonly property int hubModePt: 12

  // Icons (app icons from desktop files, or freedesktop icon names)
  readonly property int appIconPt: 54
  readonly property real iconLift: 38       // icon centre this far above the wedge's middle

  // Lit wedge (the command that just fired)
  readonly property real litLift: 0.14
  readonly property real litEdge: 2
  readonly property real litLabelAlpha: 0.88
  readonly property int litMs: 100

  // Appear
  readonly property int holdMs: 400          // nothing shows if a key comes sooner
  readonly property int yieldMs: 50          // keyboard let go per window-focus move (WheelState)
  readonly property int appearMs: 120
  readonly property real appearScale: 0.96

  // Quiet state (after the first command, while the layer key is held)
  readonly property real quietScale: 0.60
  readonly property real quietFillAlpha: 0.70
  readonly property real quietKeyAlpha: 0.78
  readonly property int quietKeyPt: 18          // after the scale-down
  readonly property int quietMs: 140
  readonly property int quietFadeMs: 90
}
