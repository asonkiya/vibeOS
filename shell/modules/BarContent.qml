import QtQuick
import QtQuick.Layouts

// What the bar shows, independent of where it is placed.
RowLayout {
  spacing: 16
  Workspaces { Layout.alignment: Qt.AlignVCenter }
  Item { Layout.fillWidth: true; Layout.preferredWidth: 24 }
  Clock { Layout.alignment: Qt.AlignVCenter }
}
