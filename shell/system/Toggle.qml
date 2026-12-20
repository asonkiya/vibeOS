import QtQuick
import qs

// A macOS-style switch.
Rectangle {
  id: t
  property bool on: false
  signal toggled()
  implicitWidth: 32; implicitHeight: 18
  radius: height / 2
  color: on ? Theme.accent : Qt.alpha(Theme.text, 0.18)
  Behavior on color { ColorAnimation { duration: 120 } }
  Rectangle {
    width: parent.height - 4; height: width; radius: width / 2
    y: 2; x: t.on ? parent.width - width - 2 : 2
    color: "white"
    Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
  }
  TapHandler { onTapped: t.toggled() }
}
