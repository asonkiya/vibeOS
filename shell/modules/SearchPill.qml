import QtQuick
import qs
import qs.launcher

// The bar's search field. Opens the launcher on top of itself.
Rectangle {
  implicitWidth: Theme.searchWidth
  implicitHeight: Theme.searchHeight
  radius: Theme.radius
  color: Theme.surface

  Text {
    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
    text: "Search"
    color: Theme.subtext
    font { family: Theme.font; pixelSize: Theme.fontSize }
  }
  Text {
    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
    visible: parent.width > 260
    text: "Super Space"
    color: Theme.overlay
    font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
  }
  MouseArea { anchors.fill: parent; onClicked: LauncherState.show("") }
}
