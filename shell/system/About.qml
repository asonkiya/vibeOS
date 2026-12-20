import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs

// About This vibeOS: the build and the machine it runs on.
LazyLoader {
  active: SystemState.aboutOpen

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.namespace: "vibeos-about"
    color: "transparent"
    MouseArea { anchors.fill: parent; onClicked: SystemState.aboutOpen = false }

    property var info: ({})
    Process {
      running: true
      command: ["sh", "-c", `cd "${Quickshell.shellDir}/.." 2>/dev/null
        echo "build=$(git log -1 --format='%h · %cd' --date=format:'%d %b %Y' 2>/dev/null)"
        echo "hyprland=$(Hyprland --version 2>/dev/null | head -1 | awk '{print $2}')"
        echo "quickshell=$(qs --version 2>/dev/null | awk '{print $2}')"
        echo "kernel=$(uname -r)"
        echo "cpu=$(nproc) cores, $(uname -m)"
        echo "memory=$(awk '/MemTotal/{printf "%.0f GB", $2/1048576}' /proc/meminfo)"
        echo "host=$(cat /etc/hostname 2>/dev/null)"`]
      stdout: StdioCollector {
        onStreamFinished: {
          const o = {};
          for (const l of text.split("\n")) { const i = l.indexOf("="); if (i > 0) o[l.slice(0, i)] = l.slice(i + 1); }
          win.info = o;
        }
      }
    }

    Rectangle {
      anchors.centerIn: parent
      width: 300; height: col.implicitHeight + 40
      radius: 14
      color: Qt.alpha(Theme.base, 0.92)
      border { color: Qt.alpha(Theme.text, 0.14); width: 1 }
      focus: true
      Keys.onEscapePressed: SystemState.aboutOpen = false
      MouseArea { anchors.fill: parent }
      Column {
        id: col
        x: 20; y: 24; width: parent.width - 40
        spacing: 4
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: "✦"
          color: Theme.accent
          font { family: Theme.uiFont; pixelSize: 54 }
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: "vibeOS"
          color: Theme.text
          font { family: Theme.uiFont; pixelSize: 22; weight: Font.Bold }
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: win.info.build ? `Build ${win.info.build}` : ""
          color: Theme.subtext
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
        }
        Item { width: 1; height: 12 }
        Repeater {
          model: [["Name", "host"], ["Chip", "cpu"], ["Memory", "memory"], ["Kernel", "kernel"],
                  ["Hyprland", "hyprland"], ["Quickshell", "quickshell"]]
          Item {
            required property var modelData
            width: col.width; height: 18
            Text {
              anchors.right: parent.horizontalCenter; anchors.rightMargin: 6
              text: modelData[0]
              color: Theme.text
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.DemiBold }
            }
            Text {
              anchors.left: parent.horizontalCenter; anchors.leftMargin: 6
              text: win.info[modelData[1]] || "…"
              color: Theme.subtext
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
            }
          }
        }
      }
    }
  }
}
