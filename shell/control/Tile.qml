import QtQuick
import qs

// A Control Center toggle: a round icon (filled when on) with a title and a
// line of status. Clicking calls `toggled`.
Rectangle {
  id: t
  property string glyph
  property bool brand: false
  property string title
  property string status
  property bool on: false
  property bool available: true
  signal toggled()
  implicitHeight: 52
  radius: 14
  color: hov.hovered && available ? Qt.alpha(Theme.text, 0.16) : Qt.alpha(Theme.text, 0.10)
  opacity: available ? 1 : 0.5
  HoverHandler { id: hov }
  TapHandler { enabled: t.available; onTapped: t.toggled() }

  Rectangle {
    id: dot
    x: 10; anchors.verticalCenter: parent.verticalCenter
    width: 32; height: 32; radius: 16
    color: t.on ? Theme.accent : Qt.alpha(Theme.text, 0.14)
    Glyph { anchors.centerIn: parent; glyph: t.glyph; brand: t.brand; size: 14; color: t.on ? Theme.base : Theme.text }
  }
  Column {
    anchors { left: dot.right; leftMargin: 9; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
    Text {
      width: parent.width; elide: Text.ElideRight
      text: t.title; color: Theme.text
      font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.DemiBold }
    }
    Text {
      width: parent.width; elide: Text.ElideRight
      visible: text !== ""
      text: t.status; color: Theme.subtext
      font { family: Theme.uiFont; pixelSize: Theme.fontSize - 3 }
    }
  }
}
