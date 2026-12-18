import QtQuick
import qs
import qs.bus

// What the focused surface is (e.g. a chapter in the browser) and its
// actions as buttons. Hidden when nothing is focused.
Row {
  readonly property var s: Bus.focused
  visible: s !== null
  spacing: 8

  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    width: kindText.implicitWidth + 12; height: 18; radius: 9
    color: Theme.overlay
    Text {
      id: kindText; anchors.centerIn: parent
      text: s ? Kinds.title(s.kind) : ""
      color: Theme.text
      font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
    }
  }
  Text {
    anchors.verticalCenter: parent.verticalCenter
    width: Math.min(implicitWidth, 260); elide: Text.ElideRight
    text: s && s.record ? s.record.title : (s ? s.surface : "")
    color: Theme.text
    font { family: Theme.font; pixelSize: Theme.fontSize }
  }
  Repeater {
    model: s ? s.actions : []
    Rectangle {
      required property string modelData
      anchors.verticalCenter: parent.verticalCenter
      width: t.implicitWidth + 12; height: 20; radius: 6
      color: ma.containsMouse ? Theme.overlay : Theme.surface
      Text {
        id: t; anchors.centerIn: parent
        text: modelData; color: Theme.subtext
        font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
      }
      MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: Bus.invoke(s.id, modelData) }
    }
  }
}
