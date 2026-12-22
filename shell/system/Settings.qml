import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs
import qs.control

// System Settings: the preferences in ~/.config/vibeos/settings.json (Config), with a sidebar of
// sections like macOS. Every change saves at once and shows live.
LazyLoader {
  active: SystemState.settingsOpen

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.namespace: "vibeos-settings"
    color: Qt.rgba(0, 0, 0, 0.2)
    MouseArea { anchors.fill: parent; onClicked: SystemState.settingsOpen = false }

    property alias section: persistSection.section
    PersistentProperties { id: persistSection; reloadableId: "settingsSection"; property string section: "Wallpaper" }
    readonly property var sections: [["Wallpaper", ""], ["Dock", ""], ["Desktop", ""], ["Lock Screen", ""]]

    property var wallpapers: []
    Process {
      running: true
      command: ["sh", "-c", "ls -1 /usr/share/omarchy/themes/*/backgrounds/*.jpg /usr/share/omarchy/themes/*/backgrounds/*.png /usr/share/omarchy/themes/*/backgrounds/*.webp \"$HOME\"/Pictures/Wallpapers/* 2>/dev/null"]
      stdout: StdioCollector { onStreamFinished: win.wallpapers = text.split("\n").filter(l => l) }
    }

    component Label: Text {
      color: Theme.text
      font { family: Theme.uiFont; pixelSize: Theme.fontSize }
    }
    component Row2: Item {
      property string label
      property string hint
      default property alias control: slot.data
      width: parent ? parent.width : 400; height: Math.max(36, slot.childrenRect.height + 12)
      Column {
        anchors.verticalCenter: parent.verticalCenter
        Label { text: parent.parent.label }
        Text {
          visible: text !== ""
          text: parent.parent.hint
          color: Theme.subtext
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
        }
      }
      Item { id: slot; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
             width: childrenRect.width; height: childrenRect.height }
      Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(Theme.text, 0.07) }
    }

    Rectangle {
      id: panel
      anchors.centerIn: parent
      width: 760; height: 520
      radius: 14
      color: Qt.alpha(Theme.base, 0.95)
      border { color: Qt.alpha(Theme.text, 0.14); width: 1 }
      focus: true
      Keys.onEscapePressed: SystemState.settingsOpen = false
      MouseArea { anchors.fill: parent }

      // Sidebar.
      Rectangle {
        id: side
        width: 190; height: parent.height
        radius: parent.radius
        color: Qt.alpha(Theme.surface, 0.5)
        // Traffic lights: red closes (Escape does too).
        Row {
          x: 16; y: 14
          spacing: 7
          Repeater {
            model: ["#ff5f57", Qt.alpha(Theme.text, 0.2), Qt.alpha(Theme.text, 0.2)]
            Rectangle {
              required property var modelData
              required property int index
              width: 12; height: 12; radius: 6
              color: modelData
              Text { anchors.centerIn: parent; visible: index === 0 && ch.hovered; text: "×"; color: "#4d0000"
                     font { pixelSize: 11; bold: true } }
              HoverHandler { id: ch }
              TapHandler { onTapped: if (index === 0) SystemState.settingsOpen = false }
            }
          }
        }
        Column {
          x: 10; y: 38; width: parent.width - 20
          spacing: 2
          Text {
            leftPadding: 8; bottomPadding: 10
            text: "System Settings"
            color: Theme.text
            font { family: Theme.uiFont; pixelSize: Theme.fontSize + 2; weight: Font.Bold }
          }
          Repeater {
            model: win.sections
            Rectangle {
              required property var modelData
              width: parent.width; height: 28; radius: 6
              color: win.section === modelData[0] ? Qt.alpha(Theme.accent, 0.35) : sh.hovered ? Qt.alpha(Theme.text, 0.08) : "transparent"
              Row {
                x: 10; anchors.verticalCenter: parent.verticalCenter
                spacing: 9
                Glyph { glyph: modelData[1]; size: Theme.fontSize - 1; width: 16; horizontalAlignment: Text.AlignHCenter }
                Label { text: modelData[0] }
              }
              HoverHandler { id: sh }
              TapHandler { onTapped: win.section = modelData[0] }
            }
          }
        }
      }

      // The section.
      Flickable {
        anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom; margins: 22 }
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
          id: content
          width: parent.width
          spacing: 6
          Text {
            bottomPadding: 8
            text: win.section
            color: Theme.text
            font { family: Theme.uiFont; pixelSize: Theme.fontSize + 6; weight: Font.Bold }
          }

          // Wallpaper.
          Grid {
            visible: win.section === "Wallpaper"
            columns: 4; spacing: 10
            Repeater {
              model: win.wallpapers
              Rectangle {
                required property string modelData
                readonly property bool cur: Config.wallpaper === modelData
                width: 116; height: 74; radius: 8
                color: Theme.surface
                border { color: cur ? Theme.accent : wh.hovered ? Qt.alpha(Theme.text, 0.4) : "transparent"; width: cur ? 2 : 1 }
                Image {
                  anchors { fill: parent; margins: 3 }
                  source: "file://" + modelData
                  sourceSize: Qt.size(232, 148)
                  fillMode: Image.PreserveAspectCrop
                  asynchronous: true
                }
                HoverHandler { id: wh }
                TapHandler { onTapped: Config.set("wallpaper", modelData) }
              }
            }
          }

          // Dock.
          Column {
            visible: win.section === "Dock"
            width: parent.width
            Row2 { label: "Show the dock"; Toggle { on: Config.dock; onToggled: Config.set("dock", !Config.dock) } }
            Row2 { label: "Hide the dock until the pointer reaches the bottom edge"; opacity: Config.dock ? 1 : 0.4
                   Toggle { on: Config.dockHide; onToggled: Config.set("dockHide", !Config.dockHide) } }
            Row2 {
              label: "Size"; hint: `${Config.dockIcon} px icons`
              Slider { width: 220; value: (Config.dockIcon - 28) / 36; glyph: ""
                       onMoved: v => Config.set("dockIcon", Math.round(28 + v * 36)) }
            }
            Row2 {
              label: "Magnification"
              Toggle { on: Config.dockMagnify > 1; onToggled: Config.set("dockMagnify", Config.dockMagnify > 1 ? 1 : 1.5) }
            }
            Row2 {
              label: "Magnification amount"; hint: `${Math.round(Config.dockMagnify * 100)}%`
              opacity: Config.dockMagnify > 1 ? 1 : 0.4
              Slider { width: 220; value: (Config.dockMagnify - 1.1) / 0.9; glyph: ""
                       onMoved: v => Config.set("dockMagnify", Math.round((1.1 + v * 0.9) * 100) / 100) }
            }
          }

          // Desktop.
          Column {
            visible: win.section === "Desktop"
            width: parent.width
            Row2 {
              label: "Look"; hint: "Mac: menu bar and Spotlight. Vibe: workspace pills and a search bar."
              Choice { options: [["Mac", "mac"], ["Vibe", "vibe"]]; value: Config.look; onPicked: v => Config.set("look", v) }
            }
            Row2 {
              label: "Appearance"; hint: "Automatic follows the time of day. Day or Night stays put."
              Choice { options: [["Automatic", "auto"], ["Day", "day"], ["Night", "night"]]; value: Config.appearance; onPicked: v => Config.set("appearance", v) }
            }
            Row2 { label: "Vim keys in text fields"; hint: "Escape in a field enters Normal mode: ciw, dd, u, . and the rest. i goes back to typing."
                   Toggle { on: Config.vim; onToggled: Config.set("vim", !Config.vim) } }
            Row2 { label: "jk leaves Insert mode too"; opacity: Config.vim ? 1 : 0.4
                   Toggle { on: Config.vimJk; onToggled: Config.set("vimJk", !Config.vimJk) } }
            Row2 { label: "Vim keys in native apps"; hint: "Escape in Files and other native windows: hjkl move, dd yy p cut, copy and paste. Text boxes get full Neovim."; opacity: Config.vim ? 1 : 0.4
                   Toggle { on: Config.vimNative; onToggled: Config.set("vimNative", !Config.vimNative) } }
            Row2 { label: "Vim keys on pages"; hint: "Escape outside a field: j k d u scroll, f puts a letter on every link and button."; opacity: Config.vim ? 1 : 0.4
                   Toggle { on: Config.vimPage; onToggled: Config.set("vimPage", !Config.vimPage) } }
            Repeater {
              model: [["Top left", "topLeft"], ["Top right", "topRight"], ["Bottom left", "bottomLeft"], ["Bottom right", "bottomRight"]]
              Row2 {
                required property var modelData
                label: `Hot corner: ${modelData[0].toLowerCase()}`
                Choice {
                  options: [["Nothing", ""], ["Mission Control", "overview"], ["Notifications", "center"]]
                  value: Config.hotCorners[modelData[1]] || ""
                  onPicked: v => { const h = Object.assign({}, Config.hotCorners); h[modelData[1]] = v; Config.set("hotCorners", h); }
                }
              }
            }
          }

          // Lock screen.
          Column {
            visible: win.section === "Lock Screen"
            width: parent.width
            Row2 {
              label: "Lock after inactivity"
              Choice {
                options: [["Never", 0], ["5 min", 5], ["10 min", 10], ["15 min", 15], ["30 min", 30]]
                value: Config.idleLockMinutes
                onPicked: v => Config.set("idleLockMinutes", v)
              }
            }
            Row2 {
              label: "Lock now"; hint: "Super Ctrl Q"
              Rectangle {
                width: 84; height: 24; radius: 7
                color: lh.hovered ? Qt.alpha(Theme.text, 0.18) : Qt.alpha(Theme.text, 0.10)
                Label { anchors.centerIn: parent; text: "Lock Screen"; font.pixelSize: Theme.fontSize - 1 }
                HoverHandler { id: lh }
                TapHandler { onTapped: { SystemState.settingsOpen = false; Quickshell.execDetached([Quickshell.shellDir + "/../compositor/lock.sh"]); } }
              }
            }
          }
        }
      }
    }
  }
}
