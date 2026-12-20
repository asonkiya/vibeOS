import QtQuick
import qs

// A month calendar: today marked, arrows to page months.
Column {
  id: cal
  property date shown: new Date()
  readonly property date today: new Date()
  readonly property int year: shown.getFullYear()
  readonly property int month: shown.getMonth()
  // Monday-first grid of 42 days covering the month.
  readonly property var days: {
    const first = new Date(year, month, 1);
    const lead = (first.getDay() + 6) % 7;
    return Array.from({ length: 42 }, (_, i) => new Date(year, month, 1 - lead + i));
  }
  function same(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }
  spacing: 8

  Item {
    width: parent.width; height: 24
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: Qt.formatDate(cal.shown, "MMMM yyyy")
      color: Theme.text
      font { family: Theme.uiFont; pixelSize: Theme.fontSize + 1; weight: Font.DemiBold }
    }
    Row {
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      spacing: 2
      Repeater {
        model: [["‹", -1], ["•", 0], ["›", 1]]
        Rectangle {
          required property var modelData
          width: 24; height: 22; radius: 6
          color: h.hovered ? Qt.alpha(Theme.text, 0.12) : "transparent"
          Text { anchors.centerIn: parent; text: modelData[0]; color: Theme.subtext; font { family: Theme.uiFont; pixelSize: 16 } }
          HoverHandler { id: h }
          TapHandler {
            onTapped: cal.shown = modelData[1] === 0 ? new Date()
                                : new Date(cal.year, cal.month + modelData[1], 1)
          }
        }
      }
    }
  }
  Grid {
    columns: 7
    width: parent.width
    readonly property real cell: width / 7
    Repeater {
      model: ["M", "T", "W", "T", "F", "S", "S"]
      Text {
        required property string modelData
        width: parent.cell; height: 20
        horizontalAlignment: Text.AlignHCenter
        text: modelData
        color: Theme.subtext
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 3; weight: Font.Medium }
      }
    }
    Repeater {
      model: cal.days
      Item {
        required property var modelData
        width: parent.cell; height: 28
        readonly property bool isToday: cal.same(modelData, cal.today)
        Rectangle {
          anchors.centerIn: parent
          width: 26; height: 26; radius: 13
          visible: parent.isToday
          color: Theme.urgent
        }
        Text {
          anchors.centerIn: parent
          text: modelData.getDate()
          color: parent.isToday ? Theme.base : modelData.getMonth() === cal.month ? Theme.text : Qt.alpha(Theme.text, 0.38)
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: parent.isToday ? Font.Bold : Font.Normal }
        }
      }
    }
  }
}
