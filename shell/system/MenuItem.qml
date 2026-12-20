import QtQuick
import qs

// One row of a dropdown menu: label, optional shortcut on the right; the
// highlight follows the pointer like a macOS menu.
Rectangle {
  id: item
  property string label
  property string shortcut
  signal triggered()
  width: parent ? parent.width : 200
  height: 24
  radius: 5
  color: h.hovered ? Theme.accent : "transparent"
  HoverHandler { id: h }
  TapHandler { onTapped: item.triggered() }
  Text {
    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
    text: item.label
    color: h.hovered ? Theme.base : Theme.text
    font { family: Theme.uiFont; pixelSize: Theme.fontSize }
  }
  Text {
    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
    text: item.shortcut
    color: h.hovered ? Theme.base : Theme.subtext
    font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
  }
}
