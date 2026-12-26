import QtQuick
import qs
import qs.bodge

// The current thread: what was asked, what the agent touched and said, and
// what each run committed. Newest at the bottom, kept scrolled there.
ListView {
  id: list
  model: rows
  // The feed as rows: what the agent did on the desktop (`act`, its outcome from
  // `act-end`) is a quiet record; past three in one request the rest fold into
  // one line until it is clicked.
  property var opened: ({})                 // ask.at -> true: that request's acts shown in full
  readonly property var rows: {
    const f = AgentState.feed, ends = {}, out = [];
    let lastAsk = null;
    for (const e of f) { if (e.t === "act-end") ends[e.id] = e; else if (e.t === "ask") lastAsk = e.at; }
    let ask = null, n = 0, more = null;
    for (const e of f) {
      if (e.t === "act-end") continue;
      if (e.t === "ask") { ask = e.at; n = 0; more = null; }
      if (e.t !== "act") { out.push(e); continue; }
      n++;
      if (n <= 3 || list.opened[ask]) out.push(Object.assign({}, e, { end: ends[e.id] || null, current: ask === lastAsk }));
      else {
        if (!more) { more = { t: "acts-more", ask: ask, n: 0, failed: 0 }; out.push(more); }
        more.n++;
        if (ends[e.id] && !ends[e.id].ok) more.failed++;    // a failure folded away is still said
      }
    }
    return out;
  }
  spacing: 6
  boundsBehavior: Flickable.StopAtBounds
  onCountChanged: Qt.callLater(toEnd)
  onContentHeightChanged: Qt.callLater(toEnd)   // a card that grew after it was added
  // Opening a fold grows the list where it was clicked: stay there, not at the end.
  property bool hold: false
  function toEnd(): void { if (!hold) positionViewAtEnd(); }
  Timer { id: unhold; interval: 400; onTriggered: list.hold = false }
  Component.onCompleted: positionViewAtEnd()

  // Empty thread: say what this is for, and offer a few requests to try.
  Column {
    visible: list.count === 0
    anchors.centerIn: parent
    width: parent.width - 40
    spacing: 8
    Text {
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      text: "Ask for any change to this desktop. It shows up as soon as the file is saved, and every change can be undone."
      color: Theme.subtext
      lineHeight: 1.25
      font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
    }
    Item { width: 1; height: 4 }
    Repeater {
      model: ["Put a CPU and memory meter in the menu bar", "Make the dock icons smaller and turn off magnification",
              "Add a weather widget to the Notification Center", "Give windows rounder corners and a softer shadow"]
      Rectangle {
        required property string modelData
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width, ask.implicitWidth + 24); height: 28; radius: 14
        color: sh.hovered ? Qt.alpha(Theme.accent, 0.22) : Qt.alpha(Theme.text, 0.07)
        border { color: Qt.alpha(Theme.text, 0.1); width: 1 }
        Text {
          id: ask
          anchors.centerIn: parent
          width: Math.min(implicitWidth, parent.parent.width - 24)
          elide: Text.ElideRight
          text: modelData
          color: Theme.text
          font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
        }
        HoverHandler { id: sh }
        TapHandler { onTapped: AgentState.draft = modelData }
      }
    }
  }

  delegate: Loader {
    required property var modelData
    width: ListView.view.width
    sourceComponent: ({ ask: askRow, tool: toolRow, act: actRow, "acts-more": moreRow, say: sayRow, done: doneRow, error: errorRow, undo: undoRow, bodge: bodgeRow })[modelData.t] || null
    property var e: modelData
  }

  footer: Item {
    width: list.width
    height: visible ? 28 : 0
    visible: AgentState.running && AgentState.alive
    Row {
      anchors.verticalCenter: parent.verticalCenter
      spacing: 5
      Repeater {
        model: 3
        Rectangle {
          required property int index
          width: 6; height: 6; radius: 3
          color: Theme.accent
          SequentialAnimation on opacity {
            loops: Animation.Infinite; running: AgentState.running
            PauseAnimation { duration: index * 150 }
            NumberAnimation { from: 0.2; to: 1; duration: 300 }
            NumberAnimation { from: 1; to: 0.2; duration: 300 }
            PauseAnimation { duration: (2 - index) * 150 }
          }
        }
      }
    }
  }

  component Small: Text {
    wrapMode: Text.Wrap
    color: Theme.subtext
    font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
  }

  Component {
    id: askRow
    Item {
      implicitHeight: bubble.height + 8
      Rectangle {
        id: bubble
        anchors { right: parent.right; top: parent.top; topMargin: 8 }
        width: Math.min(askText.implicitWidth + 24, parent.width * 0.85)
        height: askText.implicitHeight + 16
        radius: Theme.radius
        color: Qt.alpha(Theme.accent, 0.14)
        Text {
          id: askText
          x: 12; y: 8; width: parent.width - 24
          text: (e.pick ? "⌖ " + e.pick + "\n" : "") + e.text; wrapMode: Text.Wrap
          color: Theme.text
          font { family: Theme.uiFont; pixelSize: Theme.fontSize }
        }
      }
    }
  }
  Component {
    id: toolRow
    Row {
      spacing: 8
      Text {
        width: 52
        text: e.verb
        color: e.verb === "edit" ? Theme.accent : Theme.overlay
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 3; bold: e.verb === "edit" }
      }
      Small { width: parent.width - 60; text: e.what; elide: Text.ElideMiddle; wrapMode: Text.NoWrap }
    }
  }
  // One thing the agent did on the desktop (vibe, hyprctl, qs): quieter than an
  // edit, with a mark for how it ended.
  Component {
    id: actRow
    Row {
      spacing: 8
      Text {
        width: 52
        text: e.cmd
        color: Theme.subtext; opacity: 0.6          // a record: legible, but under the edits' accent
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 3 }
      }
      Small { width: parent.width - 60 - mark.width - 8; text: e.what || ""; elide: Text.ElideMiddle; wrapMode: Text.NoWrap; opacity: 0.85 }
      Small {
        id: mark
        wrapMode: Text.NoWrap
        text: e.end ? (e.end.ok ? "✓" : "✗" + (e.end.code !== null && e.end.code !== undefined ? " " + e.end.code : ""))
                    : e.current && AgentState.running && AgentState.alive ? "…" : ""
        color: e.end && !e.end.ok ? Theme.urgent : Theme.subtext
        opacity: e.end && !e.end.ok ? 1 : 0.7
      }
    }
  }
  Component {
    id: moreRow
    Small {
      leftPadding: 60
      textFormat: Text.StyledText          // only the "N failed" words in urgent
      text: "+ " + e.n + " more on the desktop" + (e.failed ? `, <font color="${Theme.urgent}">${e.failed} failed</font>` : "")
      color: mh.hovered ? Theme.accent : Theme.subtext
      HoverHandler { id: mh; cursorShape: Qt.PointingHandCursor }
      TapHandler { onTapped: { list.hold = true; unhold.restart(); list.opened = Object.assign({}, list.opened, { [e.ask]: true }); } }
    }
  }
  Component {
    id: sayRow
    Text {
      text: e.text; wrapMode: Text.Wrap
      color: Theme.text
      font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
    }
  }
  Component {
    id: doneRow
    Column {
      spacing: 6
      Text {
        width: parent.width
        visible: e.text !== ""
        text: e.text; wrapMode: Text.Wrap
        color: Theme.text
        font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
      }
      Row {
        spacing: 8
        Small {
          anchors.verticalCenter: parent.verticalCenter
          text: e.commit ? `✓ ${e.commit} · ${e.files.map(f => f.split("/").pop()).join(", ")}`
                         : (e.ok ? "✓ nothing to commit" : "✗ the run failed")
          color: e.ok ? Theme.subtext : Theme.urgent
          wrapMode: Text.NoWrap
        }
        HudButton {
          visible: !!e.commit
          enabled: !(AgentState.changes.find(c => c.short === e.commit) || {}).reverted
          label: enabled ? "Undo" : "Undone"
          onClicked: AgentState.undo(e.commit)
        }
      }
    }
  }
  Component {
    id: errorRow
    Text {
      text: "✗ " + e.text; wrapMode: Text.Wrap
      color: Theme.urgent
      font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2 }
    }
  }
  // A bodge the agent made or changed in this thread: what it is, and the owner's
  // yes or no to it (plumb/pipe.py: nothing of the agent's has a key, a verb or a
  // time of its own until it is kept). One card a bodge: earlier saves fold away.
  Component {
    id: bodgeRow
    Item {
      id: row
      readonly property bool latest: {
        const f = AgentState.feed;
        for (let i = f.length - 1; i >= 0; i--) if (f[i].t === "bodge" && f[i].name === e.name) return f[i].at === e.at;
        return false;
      }
      readonly property var b: BodgeState.list.find(x => x.name === e.name) || null
      readonly property var ids: b ? Object.keys(b.graph.nodes) : []
      visible: latest
      implicitHeight: latest ? card.height + 4 : 0
      Component.onCompleted: if (latest) BodgeState.refresh()
      Rectangle {
        id: card
        width: parent.width; height: col.implicitHeight + 22; radius: 10
        color: Theme.surface; border { width: 1; color: Qt.alpha(Theme.text, 0.14) }
        Column {
          id: col
          x: 11; y: 11; width: parent.width - 22; spacing: 9
          Row {
            spacing: 8
            Text { id: name; text: row.b ? row.b.title : e.name; color: Theme.text; font { family: Theme.uiFont; pixelSize: Theme.fontSize + 1; weight: Font.DemiBold } }
            Text { anchors.baseline: name.baseline; color: Theme.subtext; font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
                   text: !row.b ? "a bodge, thrown away" : row.b.broken ? "a bodge that doesn't hold together" : "a bodge of " + row.ids.length + (row.ids.length === 1 ? " step" : " steps") }
          }
          // The steps, drawn small.
          Item {
            id: mini
            visible: row.ids.length > 0
            readonly property var ns: row.b ? row.b.graph.nodes : ({})
            readonly property real x0: Math.min(...row.ids.map(i => ns[i].x))
            readonly property real y0: Math.min(...row.ids.map(i => ns[i].y))
            readonly property real spanX: Math.max(...row.ids.map(i => ns[i].x)) - x0
            readonly property real spanY: Math.max(...row.ids.map(i => ns[i].y)) - y0
            readonly property real fx: Math.min(0.56, (width + 6) / (spanX + 190))
            readonly property real fy: Math.min(0.36, spanY ? 120 / spanY : 1)
            readonly property real bw: Math.max(36, Math.min(96, fx * 190 - 6))
            function at(i): point { return Qt.point((ns[i].x - x0) * fx, (ns[i].y - y0) * fy); }
            width: parent.width; height: spanY * fy + 26
            Canvas {
              anchors.fill: parent
              property var deps: [row.b, Theme.day, width]
              onDepsChanged: requestPaint()
              onPaint: {
                const c = getContext("2d");
                c.reset(); c.strokeStyle = Qt.alpha(Theme.text, 0.5); c.lineWidth = 1.2;
                for (const w of (row.b ? row.b.graph.wires : [])) {
                  const a = mini.at(w[0]), b = mini.at(w[1]), bend = Math.max(8, (b.x - a.x - mini.bw) / 2);
                  c.beginPath(); c.moveTo(a.x + mini.bw, a.y + 13); c.bezierCurveTo(a.x + mini.bw + bend, a.y + 13, b.x - bend, b.y + 13, b.x, b.y + 13); c.stroke();
                }
              }
            }
            Repeater {
              model: row.ids
              Rectangle {
                required property string modelData
                x: mini.at(modelData).x; y: mini.at(modelData).y; width: mini.bw; height: 26; radius: 7
                color: Theme.base; border { width: 1; color: Qt.alpha(Theme.text, 0.18) }
                Text { anchors.centerIn: parent; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                       text: mini.ns[modelData].title || ""; color: Theme.text; font { family: Theme.uiFont; pixelSize: Theme.fontSize - (mini.bw < 80 ? 3 : 2); weight: Font.Medium } }
              }
            }
          }
          Text {
            visible: !!row.b && !row.b.broken
            width: parent.width; wrapMode: Text.Wrap
            color: Theme.subtext; font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
            text: !row.b ? "" : "Starts " + BodgeState.triggerText(row.b) + ". "
                  + (row.b.kept ? "Kept." : "Until you keep it, it runs only when asked to by name.")
                  + (!row.b.last ? "" : row.b.last.dry ? BodgeState.dryText(row.b.last)   // a dry run is not proof it works
                     : !row.b.last.ok ? " Its last run stopped: " + row.b.last.error + "."
                     : row.b.last.steps.every(s => s.state !== "ok") ? " Its last run didn't apply to what was in front." : " Its last run went through.")
          }
          Row {
            id: probs
            readonly property int n: row.b ? (row.b.findings || []).filter(f => f.level === "problem").length : 0
            visible: n > 0 && !!row.b && !row.b.broken
            spacing: 7
            Rectangle { y: 5; width: 6; height: 6; radius: 3; color: Theme.urgent }
            Text { width: row.width - 13; wrapMode: Text.Wrap; color: Theme.subtext; font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 }
                   text: "The check on save found " + (probs.n === 1 ? "a problem" : probs.n + " problems") + ": open the graph to see." }
          }
          Row {
            visible: !!row.b
            spacing: 6
            HudButton { visible: !!row.b && !row.b.kept && !row.b.broken; label: "Keep"; on: true; onClicked: BodgeState.keepIt(e.name) }
            HudButton { visible: !!row.b && !row.b.broken; label: BodgeState.busy ? "Running" : "Run"; enabled: !BodgeState.busy
                        onClicked: { if (BodgeState.hands(e.name)) AgentState.open = false; BodgeState.run(e.name, false, "card"); } }
            HudButton { label: "Open the graph"; onClicked: { BodgeState.show(e.name); AgentState.open = false; } }
            HudButton { visible: !!row.b && (!row.b.kept || !!row.b.previous); label: row.b && row.b.previous ? "Undo the change" : "Throw away"; onClicked: row.b && row.b.previous ? BodgeState.revert(e.name) : BodgeState.remove(e.name) }
          }
        }
      }
    }
  }
  Component {
    id: undoRow
    Small { text: `↶ undid ${e.sha}  ${e.subject}`; color: Theme.subtext }
  }
}
