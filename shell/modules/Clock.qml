import Quickshell
import QtQuick
import qs

Text {
  SystemClock { id: clock; precision: SystemClock.Minutes }
  text: Qt.formatDateTime(clock.date, "ddd d MMM  HH:mm")
  color: Theme.text
  font { family: Theme.font; pixelSize: Theme.fontSize }
}
