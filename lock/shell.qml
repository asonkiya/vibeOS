import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick
import QtQuick.Effects

// The vibeOS lock screen. A separate Quickshell config on purpose: CLAUDE.md
// keeps the lock out of the live-edit loop, so the shell's reloads (and its
// bugs) can't touch it, and it never reloads itself. Started by
// compositor/lock.sh; exits once unlocked.
// Env: VIBEOS_LOCK_PAM (PAM service, default omarchy-lock-password) and
// VIBEOS_LOCK_PAM_DIR (a directory of PAM configs, for testing).
ShellRoot {
  id: root
  settings.watchFiles: false

  readonly property string wallpaper: "/usr/share/omarchy/themes/catppuccin/backgrounds/2-waves.webp"
  readonly property string user: Quickshell.env("USER") || ""
  property string buffer: ""
  property string error: ""
  property bool checking: false

  function submit() {
    if (checking || buffer === "") return;
    error = ""; checking = true;
    pam.start();
  }

  PamContext {
    id: pam
    config: Quickshell.env("VIBEOS_LOCK_PAM") || "omarchy-lock-password"
    configDirectory: Quickshell.env("VIBEOS_LOCK_PAM_DIR") || "/etc/pam.d"
    user: root.user
    onPamMessage: if (responseRequired) respond(root.buffer)
    onCompleted: result => {
      root.checking = false;
      if (result === PamResult.Success) { lock.locked = false; return; }
      root.buffer = "";
      root.error = result === PamResult.MaxTries ? "Too many attempts. Try again in a couple of minutes." : "Incorrect password";
      shake.restart();
    }
    onError: e => { root.checking = false; root.buffer = ""; root.error = "Couldn't check the password"; }
  }

  WlSessionLock {
    id: lock
    locked: true
    onLockedChanged: if (!locked) Qt.quit()

    WlSessionLockSurface {
      color: "#1e1e2e"

      Image {
        id: wall
        anchors.fill: parent
        source: "file://" + root.wallpaper
        fillMode: Image.PreserveAspectCrop
        visible: false
      }
      MultiEffect {
        anchors.fill: parent
        source: wall
        blurEnabled: true; blur: 1.0; blurMax: 64
        brightness: -0.25
      }

      SystemClock { id: clock; precision: SystemClock.Minutes }
      Column {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: parent.height * 0.12 }
        spacing: 0
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: Qt.formatDate(clock.date, "dddd d MMMM")
          color: "#cdd6f4"
          font { family: "Adwaita Sans"; pixelSize: 20; weight: Font.DemiBold }
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: Qt.formatTime(clock.date, "HH:mm")
          color: "#cdd6f4"
          font { family: "Adwaita Sans"; pixelSize: 96; weight: Font.Bold }
        }
      }

      Column {
        id: login
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: parent.height * 0.14 }
        spacing: 10
        transform: Translate { id: nudge }
        SequentialAnimation {
          id: shake
          NumberAnimation { target: nudge; property: "x"; to: -12; duration: 50 }
          NumberAnimation { target: nudge; property: "x"; to: 12; duration: 70 }
          NumberAnimation { target: nudge; property: "x"; to: -8; duration: 60 }
          NumberAnimation { target: nudge; property: "x"; to: 0; duration: 50 }
        }

        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          width: 64; height: 64; radius: 32
          color: Qt.rgba(0.80, 0.84, 0.96, 0.18)
          border { color: Qt.rgba(1, 1, 1, 0.25); width: 1 }
          Text {
            anchors.centerIn: parent
            text: root.user.slice(0, 1).toUpperCase()
            color: "#cdd6f4"
            font { family: "Adwaita Sans"; pixelSize: 28; weight: Font.DemiBold }
          }
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.user
          color: "#cdd6f4"
          font { family: "Adwaita Sans"; pixelSize: 14; weight: Font.DemiBold }
        }
        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          width: 200; height: 30; radius: 15
          color: Qt.rgba(1, 1, 1, 0.14)
          border { color: field.activeFocus ? Qt.rgba(1, 1, 1, 0.35) : "transparent"; width: 1 }
          TextInput {
            id: field
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            verticalAlignment: TextInput.AlignVCenter
            echoMode: TextInput.Password
            passwordCharacter: "●"
            color: "#cdd6f4"
            focus: true
            readOnly: root.checking
            text: root.buffer
            onTextChanged: root.buffer = text
            font { family: "Adwaita Sans"; pixelSize: 13 }
            Keys.onReturnPressed: root.submit()
            Keys.onEnterPressed: root.submit()
            Keys.onEscapePressed: root.buffer = ""
            Text {
              anchors.verticalCenter: parent.verticalCenter
              visible: !parent.text
              text: root.checking ? "Checking…" : "Enter Password"
              color: Qt.rgba(0.80, 0.84, 0.96, 0.6)
              font: parent.font
            }
          }
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.error
          color: "#f38ba8"
          visible: text !== ""
          font { family: "Adwaita Sans"; pixelSize: 12 }
        }
      }
    }
  }
}
