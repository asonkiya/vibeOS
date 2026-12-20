import Quickshell
import QtQuick
import qs

Text {
  SystemClock { id: clock; precision: SystemClock.Seconds }
  text: Qt.formatDateTime(clock.date, "ddd d MMM  HH:mm:ss")
  color: Theme.text
  font { family: Theme.font; pixelSize: Theme.fontSize }
}
