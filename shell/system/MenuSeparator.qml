import QtQuick
import qs

Item {
  width: parent ? parent.width : 200
  height: 9
  Rectangle { anchors { left: parent.left; right: parent.right; margins: 10; verticalCenter: parent.verticalCenter }
              height: 1; color: Qt.alpha(Theme.text, 0.12) }
}
