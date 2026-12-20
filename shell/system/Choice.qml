import QtQuick
import qs

// A segmented control: options [[label, value], ...], the current one filled.
Row {
  id: c
  property var options: []
  property var value
  signal picked(var value)
  spacing: 4
  Repeater {
    model: c.options
    Rectangle {
      required property var modelData
      readonly property bool sel: JSON.stringify(c.value) === JSON.stringify(modelData[1])
      width: label.implicitWidth + 18; height: 24; radius: 7
      color: sel ? Qt.alpha(Theme.text, 0.22) : h.hovered ? Qt.alpha(Theme.text, 0.12) : Qt.alpha(Theme.text, 0.06)
      border { color: sel ? Qt.alpha(Theme.text, 0.25) : "transparent"; width: 1 }
      Text {
        id: label
        anchors.centerIn: parent
        text: modelData[0]
        color: Theme.text
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: sel ? Font.DemiBold : Font.Normal }
      }
      HoverHandler { id: h }
      TapHandler { onTapped: c.picked(modelData[1]) }
    }
  }
}
