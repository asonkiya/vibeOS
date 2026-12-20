import QtQuick
import qs
import qs.compositor

Row {
  spacing: 6

  Repeater {
    model: Compositor.workspaces

    Rectangle {
      required property var modelData
      implicitWidth: modelData.focused ? 30 : 22
      implicitHeight: 20
      radius: Theme.radius
      color: modelData.urgent ? Theme.urgent
           : modelData.focused ? Theme.workspaceActive : Theme.surface
      Behavior on implicitWidth { NumberAnimation { duration: 120 } }

      Text {
        anchors.centerIn: parent
        text: parent.modelData.name
        color: parent.modelData.focused ? Theme.base : Theme.subtext
        font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: parent.modelData.focused }
      }

      MouseArea {
        anchors.fill: parent
        onClicked: Compositor.focusWorkspace(parent.modelData.name)
      }
    }
  }
}
