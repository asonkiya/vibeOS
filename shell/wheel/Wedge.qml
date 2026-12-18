import QtQuick
import QtQuick.Shapes

// One annular wedge between r0..r1, centred on angle `a` (degrees, 0 = 12
// o'clock, clockwise). Draws in its parent's coordinates around (cx, cy).
Item {
  id: w
  required property var item
  required property real cx
  required property real cy
  required property real r0
  required property real r1
  required property real a
  required property real span
  property bool lit: false
  property bool quiet: false

  readonly property real rm: (r0 + r1) / 2
  readonly property real rad: (a - 90) * Math.PI / 180
  readonly property real px: cx + rm * Math.cos(rad)
  readonly property real py: cy + rm * Math.sin(rad)
  // Room for text: the arc when the wedge points up/down, the ring's thickness sideways.
  readonly property real textW: Math.min(260, Math.max(90, 0.9 * (Math.abs(Math.cos(rad)) * (rm * span * Math.PI / 180 - WheelTheme.wedgeGap)
                                                            + Math.abs(Math.sin(rad)) * (r1 - r0))))
  anchors.fill: parent

  function halfAt(r) { return span / 2 - (WheelTheme.wedgeGap / 2) / r * 180 / Math.PI; }

  Shape {
    anchors.fill: parent
    ShapePath {
      fillColor: Qt.rgba(WheelTheme.ink.r, WheelTheme.ink.g, WheelTheme.ink.b,
                         w.quiet ? WheelTheme.quietFillAlpha : WheelTheme.fillAlpha)
      strokeColor: w.lit ? WheelTheme.accent : "transparent"
      strokeWidth: w.lit ? WheelTheme.litEdge : 0
      PathAngleArc { centerX: w.cx; centerY: w.cy; radiusX: w.r1; radiusY: w.r1
                     startAngle: w.a - 90 - w.halfAt(w.r1); sweepAngle: 2 * w.halfAt(w.r1) }
      PathAngleArc { centerX: w.cx; centerY: w.cy; radiusX: w.r0; radiusY: w.r0; moveToStart: false
                     startAngle: w.a - 90 + w.halfAt(w.r0); sweepAngle: -2 * w.halfAt(w.r0) }
    }
    ShapePath {   // white lift while lit
      fillColor: w.lit ? Qt.rgba(1, 1, 1, WheelTheme.litLift) : "transparent"
      strokeColor: "transparent"
      PathAngleArc { centerX: w.cx; centerY: w.cy; radiusX: w.r1; radiusY: w.r1
                     startAngle: w.a - 90 - w.halfAt(w.r1); sweepAngle: 2 * w.halfAt(w.r1) }
      PathAngleArc { centerX: w.cx; centerY: w.cy; radiusX: w.r0; radiusY: w.r0; moveToStart: false
                     startAngle: w.a - 90 + w.halfAt(w.r0); sweepAngle: -2 * w.halfAt(w.r0) }
    }
  }

  // Key letter over a two-line label. Groups (sublayers) get an amber letter.
  Text {
    id: key
    width: w.textW; x: w.px - width / 2; y: w.py - (w.quiet ? height / 2 : height - 2)
    horizontalAlignment: Text.AlignHCenter
    text: w.item.key
    color: w.lit || w.item.group ? WheelTheme.accent
         : Qt.rgba(1, 1, 1, w.quiet ? WheelTheme.quietKeyAlpha : WheelTheme.keyAlpha)
    font { family: WheelTheme.font; bold: true
           pixelSize: w.quiet ? WheelTheme.quietKeyPt / WheelTheme.quietScale : WheelTheme.keyPt }
  }
  Text {
    visible: !w.quiet
    width: w.textW; x: w.px - width / 2; y: w.py + 2
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
    text: w.item.label.length > WheelTheme.labelMaxChars
          ? w.item.label.slice(0, WheelTheme.labelMaxChars) + "…" : w.item.label
    color: Qt.rgba(1, 1, 1, w.lit ? WheelTheme.litLabelAlpha : WheelTheme.labelAlpha)
    font { family: WheelTheme.font; pixelSize: WheelTheme.labelPt }
  }
}
