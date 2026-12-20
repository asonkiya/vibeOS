import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import QtQuick
import qs

// One notification: app icon (or the image it sent), app and time, summary,
// body, actions. Click runs its default action; the × dismisses it.
Rectangle {
  id: card
  required property var n
  property bool compact: false          // in a group in the Center: no app row
  readonly property bool hovered: hover.hovered
  readonly property var actions: n.actions.filter(a => a.identifier !== "default")
  implicitHeight: col.implicitHeight + 24
  radius: 16
  color: Qt.alpha(Theme.surface, 0.78)
  border { color: n.urgency === NotificationUrgency.Critical ? Qt.alpha(Theme.urgent, 0.7) : Qt.alpha(Theme.text, 0.12); width: 1 }
  HoverHandler { id: hover }
  TapHandler { onTapped: Notifications.activate(card.n) }

  Item {
    id: art
    x: 12; y: 12; width: 36; height: 36
    IconImage {
      id: appIcon
      anchors.fill: parent
      visible: !img.visible && status === Image.Ready
      source: card.n.appIcon ? (card.n.appIcon.startsWith("/") || card.n.appIcon.includes("://")
                                ? card.n.appIcon : Quickshell.iconPath(card.n.appIcon, true)) : ""
    }
    ClippingRectangle {
      id: img
      anchors.fill: parent
      radius: 8
      visible: card.n.image !== ""
      color: "transparent"
      Image { anchors.fill: parent; source: card.n.image; fillMode: Image.PreserveAspectCrop }
    }
    Rectangle {
      anchors.fill: parent
      visible: !img.visible && !appIcon.visible
      radius: 9
      color: Theme.overlay
      Text {
        anchors.centerIn: parent
        text: (card.n.appName || "?")[0].toUpperCase()
        color: Theme.text
        font { family: Theme.uiFont; pixelSize: 17; bold: true }
      }
    }
  }

  Column {
    id: col
    anchors { left: art.right; leftMargin: 10; right: parent.right; rightMargin: 14; top: parent.top; topMargin: 12 }
    spacing: 2
    Item {
      width: parent.width; height: appRow.implicitHeight
      visible: !card.compact
      Text {
        id: appRow
        text: card.n.appName || "Notification"
        color: Theme.subtext
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2; weight: Font.Medium }
      }
      Text {
        anchors.right: parent.right
        visible: !card.hovered
        text: Notifications.ago(card.n)
        color: Theme.subtext
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
      }
    }
    Text {
      width: parent.width
      text: card.n.summary
      elide: Text.ElideRight
      color: Theme.text
      font { family: Theme.uiFont; pixelSize: Theme.fontSize; weight: Font.DemiBold }
    }
    Text {
      width: parent.width
      visible: text !== ""
      text: card.n.body
      textFormat: Text.StyledText
      wrapMode: Text.Wrap
      maximumLineCount: card.hovered ? 8 : 3
      elide: Text.ElideRight
      color: Qt.alpha(Theme.text, 0.85)
      linkColor: Theme.accent
      font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
      onLinkActivated: link => Qt.openUrlExternally(link)
    }
    Row {
      visible: card.actions.length > 0
      topPadding: 6
      spacing: 6
      Repeater {
        model: card.actions.slice(0, 3)
        Rectangle {
          required property var modelData
          width: label.implicitWidth + 20; height: 26; radius: 8
          color: tap.hovered ? Qt.alpha(Theme.text, 0.18) : Qt.alpha(Theme.text, 0.10)
          Text {
            id: label
            anchors.centerIn: parent
            text: modelData.text
            color: Theme.text
            font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2; weight: Font.Medium }
          }
          HoverHandler { id: tap }
          TapHandler { onTapped: { modelData.invoke(); Notifications.dismiss(card.n); } }
        }
      }
    }
  }

  // Close, shown on hover, on the top-left corner like macOS.
  Rectangle {
    visible: card.hovered
    x: -6; y: -6; width: 20; height: 20; radius: 10
    color: Theme.overlay
    border { color: Qt.alpha(Theme.text, 0.2); width: 1 }
    Text { anchors.centerIn: parent; text: "×"; color: Theme.text; font { family: Theme.uiFont; pixelSize: 14 } }
    TapHandler { onTapped: Notifications.dismiss(card.n) }
  }
}
