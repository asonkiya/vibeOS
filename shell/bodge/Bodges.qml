import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import qs.vibe

// The Bodges window (Super+B): the saved bodges and macros on the left, the one
// chosen as a graph of steps in the middle (the trigger first, then each step
// wired to the next), the chosen step on the right, what the last run gave at
// each step underneath, and a line to tell vibe what to change. Keyboard
// first: h j k l move between steps, a adds one after, w wires, d deletes,
// Return edits, r runs, t tries it (a dry run), u undoes. The mouse drags steps, and drags a wire from
// a step's right-hand dot onto another step. Every change saves at once
// (BodgeState); the work itself is plumb/pipe.py's.
LazyLoader {
  active: BodgeState.open

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.namespace: "vibeos-bodges"
    color: Qt.rgba(0, 0, 0, 0.2)
    MouseArea { anchors.fill: parent; onClicked: BodgeState.open = false }

    readonly property int nw: 160
    readonly property int nh: 54
    property point off: Qt.point(0, 0)  // where the graph's own coordinates sit on the canvas
    readonly property var cur: BodgeState.cur
    readonly property var ids: Object.keys(BodgeState.g.nodes)
    readonly property var sources: ids.filter(i => !BodgeState.g.wires.some(w => w[1] === i))
    readonly property var shown: BodgeState.shown   // the run the strip shows: the last, or one chosen with [ and ]
    readonly property var steps: { const m = {}; for (const s of (shown && shown.steps ? shown.steps : [])) if (BodgeState.fits(s)) m[s.id] = s; return m; }
    readonly property var node: BodgeState.g.nodes[BodgeState.sel] || null
    readonly property color faint: Qt.alpha(Theme.text, 0.62)

    function fit(): void {
      const ns = Object.values(BodgeState.g.nodes);
      off = ns.length ? Qt.point(214 - Math.min(...ns.map(n => n.x)), 78 - Math.min(...ns.map(n => n.y))) : Qt.point(214, 78);
      reveal(BodgeState.sel);
    }
    readonly property string fitKey: BodgeState.name + ":" + ids.length
    onFitKeyChanged: fit()
    Component.onCompleted: { fit(); keys.forceActiveFocus(); }
    // Where a step (or "@", the trigger) is drawn.
    function at(id: string): point {
      if (id === "@") {
        const ys = sources.map(i => BodgeState.g.nodes[i].y), xs = ids.map(i => BodgeState.g.nodes[i].x);
        return Qt.point((xs.length ? Math.min(...xs) : 0) - 190 + off.x, (ys.length ? Math.min(...ys) : 0) + off.y);
      }
      const n = BodgeState.g.nodes[id];
      return n ? Qt.point(n.x + off.x, n.y + off.y) : Qt.point(0, 0);
    }
    // A graph can be bigger than the canvas: the step chosen is brought into view
    // (and the background drags, and the wheel scrolls).
    // A window just made has no size until the compositor gives it one (the
    // step chosen as it opens, from a notification, comes before that): wait.
    property string revealLater: ""
    function reveal(id: string): void {
      if (!id || (id !== "@" && !BodgeState.g.nodes[id])) return;
      const p = at(id), w = canvasBox.width, h = canvasBox.height;
      if (w < nw + 48 || h < nh + 144) { revealLater = id; return; }
      revealLater = "";
      const dx = p.x + nw > w - 24 ? w - 24 - nw - p.x : p.x < 24 ? 24 - p.x : 0;
      const dy = p.y + nh > h - 84 ? h - 84 - nh - p.y : p.y < 60 ? 60 - p.y : 0;
      if (dx || dy) off = Qt.point(off.x + dx, off.y + dy);
    }
    Connections {
      target: BodgeState
      function onSelChanged() { win.reveal(BodgeState.sel); }
      function onWireToChanged() { win.reveal(BodgeState.wireTo); }
    }
    // The nearest step in a direction, as vim's h j k l would have it.
    function go(dx: int, dy: int): void {
      const here = at(BodgeState.sel), all = ["@"].concat(ids).filter(i => i !== BodgeState.sel);
      let best = "", score = 1e9;
      for (const i of all) {
        const p = at(i), ax = (p.x - here.x) * dx + (p.y - here.y) * dy, off2 = Math.abs((p.x - here.x) * dy) + Math.abs((p.y - here.y) * dx);
        if (ax <= 4) continue;
        const s = ax + off2 * 2.2;
        if (s < score) { score = s; best = i; }
      }
      if (best) { if (BodgeState.mode === "wire") BodgeState.wireTo = best; else BodgeState.sel = best; }
    }
    function edit(): void { if (BodgeState.sel === "@") titleField.grab(true); else stageField.grab(false); }
    function triggerText(b): string { return BodgeState.triggerText(b); }
    // Where a wire arrives: the middle of the step's left side, or, when the step
    // has named inputs, a place of its own down that side.
    function arrives(w): point {
      const p = at(w[1]), ins = BodgeState.g.wires.filter(x => x[1] === w[1]);
      if (ins.length < 2 || !ins.some(x => x[2])) return Qt.point(p.x, p.y + nh / 2);
      return Qt.point(p.x, p.y + nh * (ins.findIndex(x => x[0] === w[0]) + 1) / (ins.length + 1));
    }

    component Label: Text { color: Theme.text; font { family: Theme.uiFont; pixelSize: Theme.fontSize } }
    component Small: Text { color: Qt.alpha(Theme.text, 0.62); font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 } }
    component Head: Text { color: Qt.alpha(Theme.text, 0.62); font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1; weight: Font.DemiBold } }
    component Key: Rectangle {
      property string k
      width: Math.max(17, kt.implicitWidth + 10); height: 17; radius: 5; color: Qt.alpha(Theme.text, 0.13)
      Text { id: kt; anchors.centerIn: parent; text: parent.k; color: Theme.text; font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2; weight: Font.DemiBold } }
    }
    // What the check on save found: a sentence each, after a dot of its level
    // (a problem in urgent, worth knowing faint; the words stay plain).
    component Findings: Column {
      id: fds
      property string at
      readonly property var fs: BodgeState.findingsOf(at)
      visible: fs.length > 0
      width: parent ? parent.width : 200; spacing: 4
      Repeater {
        model: fds.fs
        Item {
          required property var modelData
          width: fds.width; height: ft.implicitHeight
          Rectangle { y: 5; width: 6; height: 6; radius: 3; color: parent.modelData.level === "problem" ? Theme.urgent : Qt.alpha(Theme.text, 0.45) }
          Small { id: ft; x: 13; width: parent.width - 13; wrapMode: Text.Wrap; color: Theme.text; textFormat: Text.StyledText
                  text: { const t = parent.modelData.say || "", h = t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/`([^`]+)`/g, "<font face=\"" + Theme.font + "\">$1</font>");
                          return (parent.modelData.level === "problem" ? "Problem: " : "Worth knowing: ") + h + (/[.:!?]$/.test(t) ? "" : "."); } }
        }
      }
    }
    component Btn: Rectangle {
      id: btn
      property string label
      property string k: ""
      property bool primary: false
      signal clicked()
      width: br.implicitWidth + 20; height: 24; radius: 7
      color: primary ? Theme.accent : bh.hovered ? Qt.alpha(Theme.text, 0.16) : Qt.alpha(Theme.text, 0.1)
      Row {
        id: br; anchors.centerIn: parent; spacing: 6
        Text { text: btn.label; color: btn.primary ? Theme.onAccent : Theme.text; font { family: Theme.uiFont; pixelSize: Theme.fontSize; weight: Font.DemiBold } }
        Text { visible: btn.k !== ""; text: btn.k; color: btn.primary ? Theme.onAccent : Qt.alpha(Theme.text, 0.62); font { family: Theme.uiFont; pixelSize: Theme.fontSize - 1 } }
      }
      HoverHandler { id: bh }
      TapHandler { onTapped: btn.clicked() }
    }
    // A labelled line of text that saves on Return.
    component Field: Column {
      id: fld
      property string label
      property string value
      property string hint: ""
      property bool mono: false
      signal commit(string text)
      signal done()
      function grab(all): void { input.forceActiveFocus(); if (all) input.selectAll(); else input.cursorPosition = input.length; }
      onDone: input.text = Qt.binding(() => fld.value)   // typing broke the binding
      width: parent ? parent.width : 200; spacing: 4
      Head { text: fld.label }
      Rectangle {
        width: parent.width; height: Math.max(26, input.contentHeight + 10); radius: 8
        color: Theme.crust; border { width: 1; color: input.activeFocus ? Theme.accent : Qt.alpha(Theme.text, 0.14) }
        TextEdit {
          id: input
          anchors { fill: parent; leftMargin: 9; rightMargin: 9; topMargin: 5 }
          text: fld.value
          wrapMode: TextEdit.Wrap
          color: Theme.text; selectionColor: Theme.accent
          font { family: fld.mono ? Theme.font : Theme.uiFont; pixelSize: Theme.fontSize }
          Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { text = fld.value; fld.done(); e.accepted = true; }
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { fld.commit(text); fld.done(); e.accepted = true; }
          }
          Small { visible: !parent.text && !parent.activeFocus; text: fld.hint }
        }
      }
    }

    Rectangle {
      id: panel
      anchors.centerIn: parent
      width: Math.min(1240, parent.width - 80); height: Math.min(740, parent.height - 80)
      radius: 14
      color: Theme.base
      border { color: Qt.alpha(Theme.text, 0.14); width: 1 }
      clip: true
      MouseArea { anchors.fill: parent; onPressed: keys.forceActiveFocus() }

      // --- every key, when no text field has them ---
      Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
          const k = e.text, S = BodgeState, shift = e.modifiers & Qt.ShiftModifier;
          e.accepted = true;
          if (e.key === Qt.Key_Escape) { if (BodgeState.mode) BodgeState.mode = ""; else S.open = false; }
          else if (BodgeState.mode === "wire") {
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || k === "w") { if (BodgeState.wireTo && BodgeState.wireTo !== "@") S.wire(S.sel, BodgeState.wireTo); BodgeState.mode = ""; }
            else if (k === "h" || e.key === Qt.Key_Left) win.go(-1, 0); else if (k === "l" || e.key === Qt.Key_Right) win.go(1, 0);
            else if (k === "k" || e.key === Qt.Key_Up) win.go(0, -1); else if (k === "j" || e.key === Qt.Key_Down) win.go(0, 1);
          }
          else if (k === "h" || e.key === Qt.Key_Left) win.go(-1, 0); else if (k === "l" || e.key === Qt.Key_Right) win.go(1, 0);
          else if (k === "k" || e.key === Qt.Key_Up) win.go(0, -1); else if (k === "j" || e.key === Qt.Key_Down) win.go(0, 1);
          else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
            const n = S.list.length, i = S.list.findIndex(b => b.name === S.name);
            if (n) S.show(S.list[(i + (e.key === Qt.Key_Tab ? 1 : n - 1)) % n].name);
          }
          else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || k === "i") win.edit();
          else if (k === "a" && S.name) { BodgeState.mode = "add"; }
          else if (k === "w" && win.node) { BodgeState.wireTo = ""; BodgeState.mode = "wire"; }
          else if (k === "m" && win.node && ins.count) ins.itemAt(0).grab();
          else if ((k === "d" || k === "x") && win.node) S.removeNode(S.sel);
          else if (k === "r" && S.name) S.run(S.name, false);
          else if (k === "t" && S.name) S.run(S.name, false, "window", true);
          else if (k === "u") S.undoLast();
          else if (k === "n") S.create();
          else if (k === "K" && win.cur && !win.cur.kept) S.keepIt(S.name);
          else if (k === "D" && S.name) S.remove(S.name);
          else if (k === " ") tell.forceActiveFocus();
          else if (k === "[") S.stepRun(1);
          else if (k === "]") S.stepRun(-1);
          else e.accepted = false;
        }
      }

      // --- the list ---
      Rectangle {
        id: side
        width: 204; height: parent.height
        color: Theme.mantle
        Column {
          anchors { fill: parent; margins: 8 }
          spacing: 1
          Label { text: "Bodges"; leftPadding: 10; topPadding: 6; bottomPadding: 6; font { pixelSize: Theme.fontSize + 2; weight: Font.Bold } }
          Repeater {
            model: [false, true]
            Column {
              required property bool modelData
              width: parent.width; spacing: 1
              Head { visible: modelData && BodgeState.list.some(b => b.macro); text: "Macros"; leftPadding: 10; topPadding: 10; bottomPadding: 4 }
              Repeater {
                model: BodgeState.list.filter(b => !!b.macro === modelData)
                Rectangle {
                  required property var modelData
                  readonly property bool on: modelData.name === BodgeState.name
                  width: parent.width; height: 27; radius: 8
                  color: on ? Qt.alpha(Theme.accent, 0.2) : ih.hovered ? Qt.alpha(Theme.text, 0.07) : "transparent"
                  Label {
                    id: lbl
                    x: 10; anchors.verticalCenter: parent.verticalCenter; width: parent.width - tag.width - 26; elide: Text.ElideRight
                    text: modelData.title; font.weight: parent.on ? Font.DemiBold : Font.Normal
                  }
                  Small {
                    id: tag; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    width: Math.min(implicitWidth, parent.width - 30 - Math.min(lbl.implicitWidth, parent.width * 0.6)); elide: Text.ElideRight   // the name keeps its room
                    readonly property bool mend: (modelData.findings || []).some(f => f.level === "problem")
                    text: modelData.broken ? "broken" : !modelData.kept ? "not kept" : modelData.failing ? "failing" : mend ? "check it" : win.triggerText(modelData)
                    color: modelData.broken || !modelData.kept || modelData.failing || mend ? Theme.accent : win.faint
                  }
                  HoverHandler { id: ih }
                  TapHandler { onTapped: { BodgeState.show(modelData.name); keys.forceActiveFocus(); } }
                }
              }
            }
          }
        }
        Column {
          anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
          spacing: 7
          Row { spacing: 8; Key { k: "n" } Small { text: "New bodge" } }
          Row { spacing: 8; Key { k: "Super Shift M" } Small { text: "Record a macro" } }
          Row { spacing: 8; Key { k: "Tab" } Small { text: "Next in the list" } }
        }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Qt.alpha(Theme.text, 0.1) }
      }

      // --- the step chosen ---
      Rectangle {
        id: insp
        anchors.right: parent.right
        width: 264; height: parent.height
        color: Theme.mantle
        Rectangle { width: 1; height: parent.height; color: Qt.alpha(Theme.text, 0.1) }
        Column {
          visible: !!win.cur && BodgeState.sel === "@"
          anchors { fill: parent; margins: 14 }
          spacing: 12
          Column { width: parent.width; spacing: 2
            Label { text: "When it runs"; font { pixelSize: Theme.fontSize + 2; weight: Font.DemiBold } }
            Small { width: parent.width; wrapMode: Text.Wrap; text: "Always by its name, from Spotlight or `vibe run`. A key or a kind of thing makes it quicker to reach." } }
          Findings { at: "@" }
          Field { id: titleField; label: "Name"; value: win.cur ? win.cur.title : ""; onDone: keys.forceActiveFocus(); onCommit: t => BodgeState.setMeta("title", t) }
          Field { label: "Key"; hint: "SUPER + F6"; value: win.cur ? win.cur.key : ""; onDone: keys.forceActiveFocus(); onCommit: t => BodgeState.setMeta("key", t) }
          Field { label: "Offer it for"; hint: "url, file, text, any..."; value: win.cur ? win.cur.on : ""; onDone: keys.forceActiveFocus(); onCommit: t => BodgeState.setMeta("on", t) }
          Small { width: parent.width; wrapMode: Text.Wrap; text: "Offered for a kind of thing, it shows among that thing's actions (Super E, Spotlight) and starts with it as its input." }
          Field { label: "By itself"; hint: "every 30m, at 9:00 weekdays..."; value: win.cur ? win.cur.when : ""; onDone: keys.forceActiveFocus(); onCommit: t => BodgeState.setMeta("when", t) }
          Small { visible: !!win.cur && !!win.cur.when; width: parent.width; wrapMode: Text.Wrap; topPadding: -6
                  text: BodgeState.triggerNote(win.cur)
                  color: BodgeState.triggerState(win.cur).bad ? Theme.urgent : Theme.text }
          Small { width: parent.width; wrapMode: Text.Wrap; text: "Also: file ~/Downloads/*.pdf (one appears), app obsidian (it opens), copy (something new is copied), verb later (after Save for later). An Only if step narrows it." }
          Column { width: parent.width; spacing: 4
            Head { text: "As text" }
            Small { width: parent.width; wrapMode: Text.Wrap; font.family: win.cur && win.cur.pipe ? Theme.font : Theme.uiFont
                    text: win.cur ? (win.cur.pipe || "It branches or joins, so it has no one-line form.") : "" } }
          Small { text: "vibe run " + BodgeState.name; font.family: Theme.font }
        }
        Column {
          visible: !!win.node
          anchors { fill: parent; margins: 14 }
          spacing: 12
          Column { width: parent.width; spacing: 2
            Label { text: win.node ? win.node.title : ""; font { pixelSize: Theme.fontSize + 2; weight: Font.DemiBold } }
            Small { width: parent.width; wrapMode: Text.Wrap
                    text: { const c = win.node && BodgeState.catalog.find(c => c.title === win.node.title); return c ? c.hint : win.node && /^do /.test(win.node.stage) ? "An action of something open" : ""; } } }
          Findings { at: win.node ? BodgeState.sel : "" }
          Field { id: stageField; label: "Step"; mono: true; value: win.node ? win.node.stage : ""; onDone: keys.forceActiveFocus(); onCommit: t => BodgeState.setStage(BodgeState.sel, t) }
          Column { width: parent.width; spacing: 4
            Head { text: "Comes in from" }
            Small { visible: !BodgeState.g.wires.some(w => w[1] === BodgeState.sel); text: "What the bodge starts with" }
            Repeater {
              id: ins
              onItemAdded: (i, item) => item.done.connect(() => keys.forceActiveFocus())
              model: BodgeState.g.wires.filter(w => w[1] === BodgeState.sel)
              Row {
                id: asRow                     // the box below reaches its row by id: a delegate's own members aren't in scope by bare name
                required property var modelData
                required property int index
                signal done()
                function grab(): void { nm.forceActiveFocus(); nm.selectAll(); }
                spacing: 6
                Label { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 84); elide: Text.ElideRight; text: (BodgeState.g.nodes[modelData[0]] || {}).title || "" }
                Small { anchors.verticalCenter: parent.verticalCenter; text: "as" }
                Rectangle {
                  width: 82; height: 22; radius: 6
                  color: Theme.crust; border { width: 1; color: nm.activeFocus ? Theme.accent : Qt.alpha(Theme.text, 0.14) }
                  TextInput {
                    id: nm
                    anchors { fill: parent; leftMargin: 7; rightMargin: 7 }
                    verticalAlignment: TextInput.AlignVCenter; clip: true
                    text: modelData[2] || ""
                    color: Theme.text; selectionColor: Theme.accent
                    font { family: Theme.font; pixelSize: Theme.fontSize - 1 }
                    Small { anchors.verticalCenter: parent.verticalCenter; visible: !parent.text && !parent.activeFocus; text: "the input" }
                    Keys.onPressed: e => {
                      if (e.key !== Qt.Key_Escape && e.key !== Qt.Key_Return && e.key !== Qt.Key_Enter && e.key !== Qt.Key_Tab) return;
                      e.accepted = true;              // first: Tab must not also reach the window (next bodge)
                      const next = e.key === Qt.Key_Tab ? ins.itemAt(asRow.index + 1) : null;
                      if (e.key === Qt.Key_Escape) text = asRow.modelData[2] || "";
                      else BodgeState.nameWire(asRow.modelData[0], asRow.modelData[1], text);
                      if (next) next.grab(); else asRow.done();
                    }
                  }
                }
                Small { anchors.verticalCenter: parent.verticalCenter; text: "remove"; color: Theme.link; TapHandler { onTapped: BodgeState.wire(modelData[0], modelData[1]) } }
              }
            }
            Small { visible: ins.count > 0; width: parent.width; wrapMode: Text.Wrap
                    text: "Give one a name (m) and the step has it as {name}, apart from its input." } }
          Column { width: parent.width; spacing: 4
            Head { text: "Goes out to" }
            Small { visible: !BodgeState.g.wires.some(w => w[0] === BodgeState.sel); text: "Nothing: an end of the bodge" }
            Repeater {
              model: BodgeState.g.wires.filter(w => w[0] === BodgeState.sel)
              Row { required property var modelData; spacing: 8
                Label { text: (BodgeState.g.nodes[modelData[1]] || {}).title || "" }
                Small { text: "remove"; color: Theme.link; TapHandler { onTapped: BodgeState.wire(modelData[0], modelData[1]) } } }
            } }
          Column {
            readonly property var st: win.steps[BodgeState.sel] || null
            visible: !!st
            width: parent.width; spacing: 4
            Head { text: win.shown && win.shown.dry ? "In the dry run" : BodgeState.shownIndex > 0 ? "That run" : "Last time" }
            Small { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 9; elide: Text.ElideRight
                    color: parent.st && parent.st.state === "failed" ? Theme.urgent : Theme.text
                    text: !parent.st ? "" : parent.st.state === "failed" ? parent.st.error : parent.st.state === "skipped" ? "Not reached"
                          : parent.st.state === "would" ? "Not done: it " + (parent.st.would || "would act") + "." + (parent.st.note ? " " + parent.st.note[0].toUpperCase() + parent.st.note.slice(1) + "." : "")
                          : parent.st.state === "unmet" ? "It didn't apply, so what follows was left out"
                          : (parent.st.out !== undefined ? parent.st.out : "From a chat app: not kept (" + parent.st.size + ")") } }
        }
      }

      // --- the graph ---
      Item {
        id: mid
        anchors { left: side.right; right: insp.left; top: parent.top; bottom: parent.bottom }
        Rectangle {
          id: canvasBox
          anchors { left: parent.left; right: parent.right; top: parent.top; bottom: runs.top }
          onWidthChanged: if (win.revealLater) win.reveal(win.revealLater)
          onHeightChanged: if (win.revealLater) win.reveal(win.revealLater)
          color: Theme.crust
          clip: true
          Canvas {
            id: wires
            anchors.fill: parent
            property var deps: [BodgeState.g, BodgeState.sel, BodgeState.mode, BodgeState.wireTo, win.off, pull.to, pull.from, Theme.day]
            onDepsChanged: requestPaint()
            onPaint: {
              const c = getContext("2d");
              c.reset();
              // A grid of dots.
              c.fillStyle = Qt.alpha(Theme.text, 0.09);
              for (let x = 9; x < width; x += 18) for (let y = 9; y < height; y += 18) c.fillRect(x, y, 1, 1);
              const line = (a, b, col, dash) => {
                c.beginPath(); c.strokeStyle = col; c.lineWidth = 1.5; c.setLineDash(dash ? [5, 4] : []);
                const bend = Math.max(28, Math.abs(b.x - a.x) / 2);
                c.moveTo(a.x, a.y); c.bezierCurveTo(a.x + bend, a.y, b.x - bend, b.y, b.x, b.y); c.stroke();
              };
              const out = i => { const p = win.at(i); return Qt.point(p.x + win.nw, p.y + win.nh / 2); };
              const into = i => { const p = win.at(i); return Qt.point(p.x, p.y + win.nh / 2); };
              for (const i of win.sources) line(out("@"), into(i), Qt.alpha(Theme.accent, 0.55), false);
              c.font = "500 10px '" + Theme.uiFont + "'"; c.textAlign = "right";
              for (const w of BodgeState.g.wires) {
                const b = win.arrives(w), lit = w[0] === BodgeState.sel || w[1] === BodgeState.sel;
                line(out(w[0]), b, lit ? Theme.accent : Qt.alpha(Theme.text, 0.5), false);
                if (w[2]) { c.fillStyle = lit ? Theme.accent : Qt.alpha(Theme.text, 0.75); c.fillText(w[2], b.x - 9, b.y - 5); }
              }
              if (BodgeState.mode === "wire" && BodgeState.wireTo && BodgeState.wireTo !== "@") line(out(BodgeState.sel), into(BodgeState.wireTo), Theme.accent, true);
              if (pull.from) line(out(pull.from), pull.to, Theme.accent, true);
            }
          }
          QtObject { id: pull; property string from: ""; property point to: Qt.point(0, 0) }
          MouseArea {
            anchors.fill: parent
            property point last
            onPressed: m => { last = Qt.point(m.x, m.y); keys.forceActiveFocus(); }
            onPositionChanged: m => { win.off = Qt.point(win.off.x + m.x - last.x, win.off.y + m.y - last.y); last = Qt.point(m.x, m.y); }
            onWheel: w => win.off = Qt.point(win.off.x + (w.modifiers & Qt.ShiftModifier ? w.angleDelta.y : w.angleDelta.x) / 2, win.off.y + (w.modifiers & Qt.ShiftModifier ? 0 : w.angleDelta.y) / 2)
          }

          Row {
            x: 24; y: 18; spacing: 10
            Label { text: win.cur ? win.cur.title : "No bodges yet"; font { pixelSize: Theme.fontSize + 4; weight: Font.DemiBold } }
            Small { anchors.baseline: parent.children[0].baseline
                    text: !win.cur ? "Press n for a new one, or ask vibe for one" : win.cur.broken ? win.cur.broken : BodgeState.busy ? (BodgeState.busyDry ? "trying it" : "running") : win.cur.macro ? "a recorded macro" : "" }
          }
          Row {
            anchors { right: parent.right; rightMargin: 16 }
            y: 16; spacing: 6
            visible: !!win.cur
            Btn { label: "Run"; k: "r"; primary: true; onClicked: BodgeState.run(BodgeState.name, false) }
            Btn { label: "Dry run"; k: "t"; onClicked: BodgeState.run(BodgeState.name, false, "window", true) }
            Btn { label: "Add a step"; k: "a"; onClicked: { BodgeState.mode = "add"; } }
            Btn { label: "Delete"; k: "D"; onClicked: BodgeState.remove(BodgeState.name) }
          }

          // Not the owner's yet.
          Rectangle {
            visible: !!win.cur && !win.cur.kept && !win.cur.broken
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 40 }
            width: nk.implicitWidth + 24; height: 34; radius: 10
            color: Theme.surface; border { width: 1; color: Theme.accent }
            Row {
              id: nk; anchors.centerIn: parent; spacing: 10
              Label { anchors.verticalCenter: parent.verticalCenter; text: "vibe wrote or changed this. It has no key and is offered nowhere until you keep it." }
              Btn { label: "Keep"; k: "K"; primary: true; onClicked: BodgeState.keepIt(BodgeState.name) }
              Btn { visible: !!win.cur && win.cur.previous; label: "Undo the change"; onClicked: BodgeState.revert(BodgeState.name) }
            }
          }

          // The trigger, then the steps.
          Rectangle {
            visible: !!win.cur
            x: win.at("@").x; y: win.at("@").y; width: win.nw; height: win.nh; radius: 10
            color: Theme.surface
            border { width: BodgeState.sel === "@" || BodgeState.wireTo === "@" ? 2 : 1; color: BodgeState.sel === "@" ? Theme.accent : Qt.alpha(Theme.accent, 0.6) }
            Column { x: 11; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 22; spacing: 1
              Label { text: "Starts"; color: Theme.accent; font.weight: Font.DemiBold }
              Small { width: parent.width; elide: Text.ElideRight; text: win.triggerText(win.cur) } }
            // Whether it is listening, when it runs by itself.
            Rectangle {
              readonly property var t: win.cur ? BodgeState.trigOf(win.cur.name) : null
              visible: !!win.cur && !!win.cur.when
              x: parent.width - 14; y: 8; width: 6; height: 6; radius: 3
              color: !win.cur || !win.cur.kept || !BodgeState.trigAlive || (t && t.state !== "listening") ? Qt.alpha(Theme.text, 0.35) : Theme.accent   // the note says why in words
            }
            Rectangle {
              readonly property string lv: BodgeState.worst("@")
              visible: lv !== ""
              x: parent.width - (win.cur && win.cur.when ? 28 : 14); y: 8; width: 6; height: 6; radius: 3   // apart from the listening dot
              color: lv === "problem" ? Theme.urgent : Qt.alpha(Theme.text, 0.45)
            }
            TapHandler { onTapped: { BodgeState.sel = "@"; keys.forceActiveFocus(); } }
          }
          Repeater {
            model: win.ids
            Rectangle {
              id: nd
              required property string modelData
              readonly property var n: BodgeState.g.nodes[modelData] || ({})
              readonly property var st: win.steps[modelData] || null
              readonly property bool on: BodgeState.sel === modelData
              x: win.at(modelData).x; y: win.at(modelData).y; width: win.nw; height: win.nh; radius: 10
              color: Theme.surface
              border { width: on || BodgeState.wireTo === modelData ? 2 : 1
                       color: on ? Theme.accent : BodgeState.wireTo === modelData ? Theme.link : st && st.state === "failed" ? Qt.alpha(Theme.urgent, 0.6)
                            : st && st.state === "would" ? Qt.alpha(Theme.link, 0.6) : Qt.alpha(Theme.text, 0.18) }
              Column { x: 11; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 30; spacing: 1
                Label { width: parent.width; elide: Text.ElideRight; text: nd.n.title || ""; font.weight: Font.DemiBold }
                Small { width: parent.width; elide: Text.ElideRight; text: nd.n.sub || (nd.n.title && nd.n.stage !== nd.n.title.toLowerCase() ? nd.n.stage : "") } }
              // What the check on save found here (the inspector says it in words).
              Rectangle {
                readonly property string lv: BodgeState.worst(nd.modelData)
                visible: lv !== ""
                x: parent.width - 14; y: 8; width: 6; height: 6; radius: 3
                color: lv === "problem" ? Theme.urgent : Qt.alpha(Theme.text, 0.45)
              }
              MouseArea {
                anchors.fill: parent
                drag.target: parent; drag.threshold: 4
                onPressed: { BodgeState.sel = nd.modelData; keys.forceActiveFocus(); }
                onDoubleClicked: win.edit()
                onPositionChanged: if (drag.active) BodgeState.move(nd.modelData, nd.x - win.off.x, nd.y - win.off.y)
                onReleased: if (drag.active) BodgeState.commit()
              }
              // Drag from the dot to wire this step to another.
              Rectangle {
                x: parent.width - 5; y: parent.height / 2 - 5; width: 10; height: 10; radius: 5
                color: Theme.crust; border { width: 1.5; color: ph.hovered || nd.on ? Theme.accent : Qt.alpha(Theme.text, 0.6) }
                HoverHandler { id: ph; cursorShape: Qt.CrossCursor }
                MouseArea {
                  anchors { fill: parent; margins: -5 }
                  preventStealing: true
                  onPressed: m => { pull.from = nd.modelData; pull.to = mapToItem(canvasBox, m.x, m.y); }
                  onPositionChanged: m => pull.to = mapToItem(canvasBox, m.x, m.y)
                  onReleased: m => {
                    const p = mapToItem(canvasBox, m.x, m.y);
                    const hit = win.ids.find(i => { const q = win.at(i); return p.x >= q.x && p.x <= q.x + win.nw && p.y >= q.y && p.y <= q.y + win.nh; });
                    if (hit) BodgeState.wire(pull.from, hit);
                    pull.from = "";
                  }
                }
              }
              Repeater {
                model: BodgeState.g.wires.filter(w => w[1] === nd.modelData && w[2]).length ? BodgeState.g.wires.filter(w => w[1] === nd.modelData) : []
                Rectangle { required property var modelData
                            x: -4; y: win.arrives(modelData).y - nd.y - 4; width: 8; height: 8; radius: 4; color: Theme.crust; border { width: 1.5; color: Qt.alpha(Theme.text, 0.6) } }
              }
              Rectangle { visible: (BodgeState.g.wires.some(w => w[1] === nd.modelData) && !BodgeState.g.wires.some(w => w[1] === nd.modelData && w[2])) || win.sources.includes(nd.modelData)
                          x: -4; y: parent.height / 2 - 4; width: 8; height: 8; radius: 4; color: Theme.crust; border { width: 1.5; color: Qt.alpha(Theme.text, 0.6) } }
            }
          }
          Small {
            visible: !!win.cur && !win.ids.length
            x: 214; y: 96
            text: "No steps yet. Press a to add the first."
          }

          Row {
            anchors { left: parent.left; leftMargin: 24; bottom: parent.bottom; bottomMargin: 12 }
            spacing: 14
            Small { visible: BodgeState.mode === "wire"; color: Theme.accent; text: "Wire to: move with h j k l, Return to join or part, Escape to leave" }
            Repeater {
              model: BodgeState.mode === "wire" || !win.cur ? [] : [["h j k l", "move"], ["a", "add after"], ["w", "wire"], ["d", "delete"], ["Return", "edit"], ["t", "dry run"], ["u", "undo"], ["Space", "tell vibe"]]
              Row { required property var modelData; spacing: 5; Key { k: modelData[0] } Small { text: modelData[1] } }
            }
          }

          // Adding a step: the kinds there are, and what the open apps can do.
          Rectangle {
            id: palette
            visible: BodgeState.mode === "add"
            onVisibleChanged: if (visible) { find.text = ""; pick = 0; find.forceActiveFocus(); }
            anchors.centerIn: parent
            width: 420; height: 46 + Math.min(found.length, 9) * 30 + 10; radius: 12
            color: Theme.base; border { width: 1; color: Theme.accent }
            property int pick: 0
            readonly property var all: BodgeState.catalog.concat(BodgeState.actions.map(a => ({ stage: a.stage, title: a.title, hint: a.hint + (a.kind ? " (" + a.kind + ")" : "") })))
            readonly property var found: { const q = find.text.toLowerCase(); return all.filter(c => !q || (c.title + " " + c.hint + " " + c.stage).toLowerCase().includes(q)); }
            function take(i: int): void {
              const c = found[i];
              BodgeState.mode = "";
              if (!c) { keys.forceActiveFocus(); return; }
              BodgeState.add(c.stage);
              if (/ $|~\/$/.test(c.stage)) stageField.grab(false); else keys.forceActiveFocus();
            }
            MouseArea { anchors.fill: parent }
            TextInput {
              id: find
              x: 14; y: 12; width: parent.width - 28; height: 24
              color: Theme.text; selectionColor: Theme.accent
              font { family: Theme.uiFont; pixelSize: Theme.fontSize + 2 }
              onTextChanged: palette.pick = 0
              Small { visible: !parent.text; text: win.node ? "Add after " + win.node.title : "Add a step"; font.pixelSize: Theme.fontSize + 2 }
              Keys.onPressed: e => {
                const n = Math.min(palette.found.length, 9);
                if (e.key === Qt.Key_Escape) { BodgeState.mode = ""; keys.forceActiveFocus(); }
                else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) palette.pick = (palette.pick + 1) % Math.max(n, 1);
                else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) palette.pick = (palette.pick - 1 + n) % Math.max(n, 1);
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) palette.take(palette.pick);
                else return;
                e.accepted = true;
              }
            }
            Column {
              x: 6; y: 44; width: parent.width - 12
              Repeater {
                model: palette.found.slice(0, 9)
                Rectangle {
                  required property var modelData
                  required property int index
                  width: parent.width; height: 30; radius: 8
                  color: index === palette.pick ? Qt.alpha(Theme.accent, 0.2) : "transparent"
                  Label { x: 10; anchors.verticalCenter: parent.verticalCenter; text: modelData.title }
                  Small { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: modelData.hint }
                  TapHandler { onTapped: palette.take(index) }
                }
              }
            }
          }
        }

        // --- what a run gave: the last, or an older one ([ and ]) ---
        Rectangle {
          id: runs
          readonly property var r: win.shown
          readonly property string outcome: BodgeState.outcomeOf(r)
          readonly property bool stale: BodgeState.shownStale
          // As tall as the longest run in the ticks, so [ and ] don't make the graph jump.
          readonly property int tallest: Math.max(rows.count, ...BodgeState.runs.slice(0, 22).map(x => (x.steps || []).length))
          anchors { left: parent.left; right: parent.right; bottom: tellBox.top }
          height: 34 + Math.max(1, Math.min(tallest, 6)) * 21 + 6
          color: Theme.mantle
          Rectangle { width: parent.width; height: 1; color: Qt.alpha(Theme.text, 0.1) }
          Label {
            id: runHead; x: 14; y: 9
            readonly property string which: BodgeState.shownIndex > 0 ? " " + (BodgeState.shownIndex + 1) + " of " + BodgeState.runs.length : ""
            text: BodgeState.error && !BodgeState.busy ? "Not done" : runs.r && runs.r.dry ? "Dry run" + which : which ? "Run" + which : "Last run"
            font.weight: Font.DemiBold
          }
          Small {
            anchors { left: runHead.right; leftMargin: 10; right: parent.right; rightMargin: history.visible ? history.width + 30 : 14; baseline: runHead.baseline }
            elide: Text.ElideRight; maximumLineCount: 1
            color: BodgeState.error ? Theme.urgent : runs.outcome === "failed" || runs.outcome === "refused" ? Theme.text : win.faint
            text: BodgeState.busy ? (BodgeState.busyDry ? "trying it..." : "running...") : BodgeState.error ? BodgeState.error.trim().split("\n").pop()   // a crash's last line says what
                  : !runs.r ? "It hasn't run since the desktop started"
                  : (runs.stale ? "Before the bodge was changed: " : "") + BodgeState.runText(runs.r)
          }
          // A mark for each run kept, oldest on the left; the one shown is underlined.
          Row {
            id: history
            anchors { right: parent.right; rightMargin: 14 }
            y: 9; height: 17; spacing: 14
            visible: BodgeState.runs.length > 1
            Row {
              anchors.verticalCenter: parent.verticalCenter
              spacing: 2
              Repeater {
                model: BodgeState.runs.slice(0, 22).reverse()
                Item {
                  required property var modelData
                  readonly property string o: BodgeState.outcomeOf(modelData)
                  readonly property bool on: !!win.shown && modelData.id === win.shown.id   // modelData is a copy
                  width: 4; height: 15
                  Rectangle {   // a dry run is only an outline: nothing was done
                    readonly property color c: parent.o === "failed" || parent.o === "refused" ? Theme.urgent : parent.o === "unmet" ? Qt.alpha(Theme.text, 0.25) : Qt.alpha(Theme.text, 0.55)
                    width: 4; height: 10; radius: 1.5
                    color: parent.modelData.dry ? "transparent" : c
                    border { width: parent.modelData.dry ? 1 : 0; color: c }
                    opacity: parent.on || th.hovered ? 1 : 0.8
                  }
                  Rectangle { visible: parent.on; y: 13; width: 4; height: 2; radius: 1; color: Theme.accent }
                  HoverHandler { id: th }
                  TapHandler { onTapped: { BodgeState.runAt = BodgeState.runs.findIndex(r => r.id === modelData.id) > 0 ? modelData.id : ""; keys.forceActiveFocus(); } }
                }
              }
            }
            Row { anchors.verticalCenter: parent.verticalCenter; spacing: 5; Key { k: "[" } Small { text: "older" } }
            Row { anchors.verticalCenter: parent.verticalCenter; spacing: 5; Key { k: "]" } Small { text: "newer" } }
          }
          Column {
            y: 32; width: parent.width
            Repeater {
              id: rows
              model: runs.r && runs.r.steps ? runs.r.steps.slice(0, 6) : []
              Rectangle {
                required property var modelData
                readonly property var n: BodgeState.fits(modelData) ? BodgeState.g.nodes[modelData.id] || null : null   // a run of an older body keeps its own titles
                width: parent.width; height: 21
                color: n && modelData.id === BodgeState.sel ? Qt.alpha(Theme.accent, 0.13) : "transparent"
                Label { x: 14; width: 150; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter
                        text: parent.n ? parent.n.title || "" : (modelData.title || modelData.id) + (runs.stale && BodgeState.g.nodes[modelData.id] ? "" : " (gone)")
                        color: parent.n ? Theme.text : win.faint
                        font.weight: parent.n && modelData.id === BodgeState.sel ? Font.DemiBold : Font.Normal }
                Small { x: 174; width: 100; anchors.verticalCenter: parent.verticalCenter
                        color: modelData.state === "failed" ? Theme.urgent : modelData.state === "would" ? Theme.link : Theme.subtext
                        text: modelData.state === "ok" ? modelData.size || "" : modelData.state === "unmet" ? "didn't apply" : modelData.state }
                Small { x: 284; width: parent.width - 284 - 70; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter
                        color: modelData.state === "would" ? Theme.link : Qt.alpha(Theme.text, 0.62)
                        text: (modelData.state === "failed" ? modelData.error || "" : modelData.state === "would" ? (modelData.would || "").replace(/^would /, "")   // the column before says "would"
                               : modelData.out !== undefined ? modelData.out : modelData.state === "ok" ? "not kept" : "").replace(/\s+/g, " ") }
                Small { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: modelData.ms !== undefined && modelData.state !== "would" ? (modelData.ms / 1000).toFixed(1) + " s" : "" }
                TapHandler { onTapped: if (parent.n) BodgeState.sel = modelData.id }
              }
            }
          }
        }

        // --- tell vibe ---
        Rectangle {
          id: tellBox
          anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
          height: 42
          color: Theme.base
          Rectangle { width: parent.width; height: 1; color: Qt.alpha(Theme.text, 0.1) }
          Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "✦"; color: Theme.accent; font.pixelSize: Theme.fontSize + 1 }
          TextInput {
            id: tell
            anchors { fill: parent; leftMargin: 36; rightMargin: 14 }
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text; selectionColor: Theme.accent
            font { family: Theme.uiFont; pixelSize: Theme.fontSize + 1 }
            Small { anchors.verticalCenter: parent.verticalCenter; visible: !parent.text; font.pixelSize: Theme.fontSize + 1
                    text: win.cur ? "Tell vibe what to change, or what new bodge to make" : "Tell vibe what bodge to make: \"when I copy a link, add it to today's notes\"" }
            Keys.onPressed: e => {
              if (e.key === Qt.Key_Escape) { keys.forceActiveFocus(); e.accepted = true; }
              else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && text.trim()) {
                const about = win.cur ? `About the bodge "${win.cur.title}" (its name is ${BodgeState.name}; \`bin/vibe bodge\` lists them, plumb/pipe.py says how they are written): ` : "Make a bodge (plumb/pipe.py says how they are written): ";
                AgentState.ask(about + text.trim());
                text = ""; BodgeState.open = false; AgentState.open = true;
                e.accepted = true;
              }
            }
          }
        }
      }
    }
  }
}
