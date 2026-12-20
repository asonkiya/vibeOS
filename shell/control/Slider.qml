import QtQuick
import qs

// A macOS-style slider: a rounded track that fills from the left, with the
// icon inside it. Dragging or clicking sets `value` (0..1) live.
Rectangle {
  id: s
  property real value: 0
  property string glyph
  signal moved(real value)
  signal glyphClicked()
  implicitHeight: 28
  radius: height / 2
  color: Qt.alpha(Theme.text, 0.12)
  clip: true

  Rectangle {
    width: Math.max(s.height, s.width * s.value)
    height: parent.height
    radius: s.radius
    color: Qt.alpha(Theme.text, 0.92)
  }
  Glyph {
    x: 9; anchors.verticalCenter: parent.verticalCenter
    glyph: s.glyph
    size: Theme.fontSize - 1
    color: Theme.base
    TapHandler { onTapped: s.glyphClicked() }
  }
  MouseArea {
    anchors { fill: parent; leftMargin: 28 }
    function set(x) { s.moved(Math.max(0, Math.min(1, (x + 28) / s.width))); }
    onPressed: m => set(m.x)
    onPositionChanged: m => { if (pressed) set(m.x); }
  }
}
